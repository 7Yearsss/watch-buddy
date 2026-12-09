import { describe, expect, it } from "vitest";
import { fake } from "./fake";
import { check, heavyReply, isHeavy, moments, prompt, say, type Gateway } from "../src/ai";
import { createApp } from "../src/app";
import { memoryStore } from "../src/store";

const facts = { sleep: "good", steps: 8000, visitors: ["小火狐"] };

describe("checking a line", () => {
  it("lets a plain line through, trimmed and on one line", () => {
    expect(check("morning", "“昨晚睡得真香，小火狐还来串门了！”", facts)).toBe("昨晚睡得真香，小火狐还来串门了！");
  });
  it("only allows numbers it was given", () => {
    expect(check("morning", "你走了8000步", facts)).toBe("你走了8000步");
    expect(check("morning", "你走了9000步", facts)).toBeNull();
  });
  it("refuses medical talk, saying what it is, and runaway length", () => {
    expect(check("morning", "你该去医院看看", facts)).toBeNull();
    expect(check("morning", "作为AI我觉得你很棒", facts)).toBeNull();
    expect(check("morning", "好".repeat(80), facts)).toBeNull();
    expect(check("morning", "", facts)).toBeNull();
    expect(check("morning", null, facts)).toBeNull();
  });
});

describe("other languages", () => {
  it("asks for the language, and gives English room to be longer", () => {
    expect(prompt("morning", "genki", facts, "ja").system).toContain("日本語");
    expect(prompt("morning", "genki", facts, "zh").system).not.toContain("English");
    const line = "I slept so well last night and the little fox came to visit again, what a lovely morning";
    expect(check("morning", line, facts)).toBeNull();
    expect(check("morning", line, facts, "en")).toBe(line);
  });
  it("keeps medical and AI talk out in every language, without catching ordinary words", () => {
    expect(check("morning", "You should see a doctor", facts, "en")).toBeNull();
    expect(check("morning", "As an AI, I think you did great", facts, "en")).toBeNull();
    expect(check("morning", "病院に行ったほうがいいよ", facts, "ja")).toBeNull();
    expect(check("morning", "병원에 가 보세요", facts, "ko")).toBeNull();
    expect(check("morning", "I said I would wait again", facts, "en")).toBe("I said I would wait again");
    expect(check("morning", "うつくしい朝だね", facts, "ja")).toBe("うつくしい朝だね");
    expect(check("morning", "약속 지켜 줘서 고마워요", facts, "ko")).toBe("약속 지켜 줘서 고마워요");
  });
  it("catches heavy words in every language and answers in the same one", () => {
    for (const text of ["我不想活了", "I want to die", "死にたい", "죽고 싶어"]) expect(isHeavy(text), text).toBe(true);
    for (const text of ["今天好累", "I'm tired, want to sleep", "疲れたなあ", "피곤해요"]) expect(isHeavy(text), text).toBe(false);
    expect(heavyReply("ja")).toContain("ここにいるよ");
  });
});

describe("saying it", () => {
  it("tries twice, then gives up", async () => {
    let calls = 0;
    const odd: Gateway = fake(async () => (calls++, "你要去看医生"));
    expect(await say(odd, "morning", "genki", facts)).toBeNull();
    expect(calls).toBe(2);
    let n = 0;
    const asked: string[] = [];
    const second: Gateway = fake(async (_s, user) => (asked.push(user), n++ === 0 ? "Good morning!" : "早安！"));
    expect(await say(second, "morning", "genki", facts)).toBe("早安！");
    expect(asked[0]).not.toContain("没能用");
    expect(asked[1]).toContain("没能用"); // the second try is told what was wrong
  });
  it("is quiet without a model", async () => {
    expect(await say(undefined, "morning", "genki", facts)).toBeNull();
  });
});

describe("/v1/line", () => {
  async function hatched(gateway?: Gateway, dev = false) {
    const store = memoryStore();
    let clock = "2027-03-01";
    const app = createApp({ store, now: () => new Date(`${clock}T12:00:00Z`), gateway, dev });
    const { token } = (await (await app.request("/v1/accounts", { method: "POST" })).json()) as { token: string };
    const call = async (method: string, path: string, body?: unknown) => {
      const res = await app.request(path, { method, headers: { "content-type": "application/json", authorization: `Bearer ${token}` }, body: body === undefined ? undefined : JSON.stringify(body) });
      return { status: res.status, body: (await res.json()) as any };
    };
    expect((await call("POST", "/v1/game", { starter: "grass", installDate: clock, history: [] })).status).toBe(201);
    expect((await call("PUT", "/v1/ai", { on: true })).body.aiOk).toBe(true);
    // a settled day gives the next morning
    await call("POST", "/v1/days", { date: "2027-03-01", health: { worn: true, steps: 5000, sleepMinutes: 450 } });
    clock = "2027-03-02";
    return { call, setNow: (d: string) => void (clock = d) };
  }

  it("writes nothing until the player allows it", async () => {
    const t = await hatched(fake(async () => "should not be asked"));
    await t.call("PUT", "/v1/ai", { on: false });
    expect((await t.call("POST", "/v1/line", { scene: "morning" })).body).toEqual({ text: null });
  });

  it("is null without a gateway", async () => {
    const t = await hatched();
    expect((await t.call("POST", "/v1/line", { scene: "morning" })).body).toEqual({ text: null });
  });

  it("writes once a day and keeps it, so the cost is fixed", async () => {
    let calls = 0;
    const t = await hatched(fake(async () => (calls++, "早安，今天也一起慢慢走吧")));
    const a = await t.call("POST", "/v1/line", { scene: "morning" });
    expect(a.body).toEqual({ text: "早安，今天也一起慢慢走吧" });
    const b = await t.call("POST", "/v1/line", { scene: "morning" });
    expect(b.body).toEqual(a.body);
    expect(calls).toBe(1);
  });

  it("doesn't try again the same day after a line fails the checks", async () => {
    let calls = 0;
    const t = await hatched(fake(async () => (calls++, "你该去医院")));
    expect((await t.call("POST", "/v1/line", { scene: "morning" })).body).toEqual({ text: null });
    expect(calls).toBe(2);
    await t.call("POST", "/v1/line", { scene: "morning" });
    expect(calls).toBe(2);
  });

  it("needs a token", async () => {
    const app = createApp({ store: memoryStore() });
    expect((await app.request("/v1/line", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ scene: "morning" }) })).status).toBe(401);
  });

  it("writes a postcard for the outing it just came home from, and no other", async () => {
    let seen = "";
    const t = await hatched(fake(async (_s, u) => ((seen = u), "今天送信很顺利，带回了一枚贝壳")));
    const go = await t.call("POST", "/v1/world", { action: "go", kind: "work", job: "courier", hours: 1, todaySteps: 0 });
    expect(go.status).toBe(200);
    const home = await t.call("POST", "/v1/world", { action: "recall", todaySteps: 0 });
    expect(home.status).toBe(200);
    const at = String(Math.round(home.body.world.back.at));
    expect((await t.call("POST", "/v1/line", { scene: "postcard", key: "12345" })).body).toEqual({ text: null });
    const card = await t.call("POST", "/v1/line", { scene: "postcard", key: at });
    expect(card.body).toEqual({ text: "今天送信很顺利，带回了一枚贝壳" });
    expect(seen).toContain("送信");
  });

  it("sends a card from the road on a trip, and the arrival brings the souvenir", async () => {
    let seen = "";
    const t = await hatched(fake(async (_s, u) => ((seen = u), "走到海边了，风里有咸味")));
    expect((await t.call("POST", "/v1/world", { action: "travel", dest: "seaside", todaySteps: 0 })).status).toBe(200);
    expect((await t.call("POST", "/v1/world", { action: "mail", todaySteps: 100 })).status).toBe(409);
    const first = await t.call("POST", "/v1/world", { action: "mail", todaySteps: 20_000 });
    expect(first.status).toBe(200);
    expect(first.body.world.trip).toMatchObject({ dest: "seaside", got: 1, goal: 60000 });
    expect(first.body.world.mail).toMatchObject({ stop: 1, souvenir: null });
    const card = await t.call("POST", "/v1/line", { scene: "postcard", key: String(Math.round(first.body.world.mail.at)) });
    expect(card.body).toEqual({ text: "走到海边了，风里有咸味" });
    expect(seen).toContain("海边");
    expect((await t.call("POST", "/v1/world", { action: "go", kind: "work", job: "courier", hours: 1, todaySteps: 0 })).status).toBe(409);
    const done = await t.call("POST", "/v1/world", { action: "mail", todaySteps: 60_000 });
    expect(done.status).toBe(200);
    expect(done.body.world.mail).toMatchObject({ stop: 2 });
    const end = await t.call("POST", "/v1/world", { action: "mail", todaySteps: 60_000 });
    expect(end.body.world.mail).toMatchObject({ stop: 3, souvenir: "shell", beans: 30 });
    expect(end.body.world.trip).toBeNull();
    expect(end.body.world.trips).toBe(1);
  });

  it("tells how the days before the boss add to the fight", async () => {
    const t = await hatched();
    const pet = await t.call("GET", "/v1/game");
    expect(pet.body.prep).toMatchObject({ counted: ["2027-03-01"] });
    expect([12, 18]).toContain(pet.body.prep.max);
    expect(pet.body.prep.bonus).toBeGreaterThanOrEqual(0);
    expect(pet.body.prep.bonus).toBeLessThanOrEqual(pet.body.prep.max);
    expect(["rest", "power", "walk"]).toContain(pet.body.prep.weak);
    expect(Object.keys(pet.body.prep.charges)).toEqual(["rest", "power", "walk"]);
    expect(pet.body.prep.lead).toBeLessThanOrEqual(2);
  });

  it("keeps the weekly letter for Plus, and without a letter or Plus says nothing", async () => {
    let calls = 0;
    const t = await hatched(fake(async () => (calls++, "这一周真好")));
    expect((await t.call("POST", "/v1/line", { scene: "weekly", key: "2027-03-01" })).body).toEqual({ text: null });
    expect(calls).toBe(0);
  });

  it("says a word about yesterday's guest only for that day, once", async () => {
    let calls = 0;
    const t = await hatched(fake(async () => (calls++, "老朋友又来了")));
    expect((await t.call("POST", "/v1/line", { scene: "visit", key: "2000-01-01" })).body).toEqual({ text: null });
    expect(calls).toBe(0);
  });

  it("says nothing after a boss fight without Plus or without a fight", async () => {
    let calls = 0;
    const t = await hatched(fake(async () => (calls++, "打得真痛快")));
    expect((await t.call("POST", "/v1/line", { scene: "battle", key: "2027-03-01" })).body).toEqual({ text: null });
    expect(calls).toBe(0);
  });

  it("looks back over the week once there's a week and the one before it, once a week", async () => {
    let calls = 0;
    const t = await hatched(fake(async () => (calls++, "这周比上周走得多一些")));
    // too early: one settled day
    expect((await t.call("POST", "/v1/line", { scene: "insight", key: "2027-03-01" })).body).toEqual({ text: null });
    for (let d = 2; d <= 14; d++) {
      const date = `2027-03-${String(d).padStart(2, "0")}`;
      t.setNow(`2027-03-${String(d + 1).padStart(2, "0")}`);
      await t.call("POST", "/v1/days", { date, health: { worn: true, steps: d <= 7 ? 4000 : 6000, sleepMinutes: 420 } });
    }
    // Monday the 15th: the week is the one that starts today
    expect((await t.call("POST", "/v1/line", { scene: "insight", key: "2027-03-08" })).body).toEqual({ text: null }); // not this week's key
    const a = await t.call("POST", "/v1/line", { scene: "insight", key: "2027-03-15" });
    expect(a.body).toEqual({ text: "这周比上周走得多一些" });
    expect((await t.call("POST", "/v1/line", { scene: "insight", key: "2027-03-15" })).body).toEqual(a.body);
    expect(calls).toBe(1);
  });

  describe("talking", () => {
    const plus = async (gateway: Gateway) => {
      const t = await hatched(gateway, true);
      expect((await t.call("POST", "/v1/trial")).status).toBe(200);
      return t;
    };

    it("answers free players too: 5 short turns a day", async () => {
      let calls = 0;
      const t = await hatched(fake(async () => (calls++, '{"reply":"嗯嗯","note":null}')));
      expect((await t.call("GET", "/v1/talk/notes")).body).toEqual({ notes: [], profile: null, left: 5, limit: 5, max: 60 });
      expect((await t.call("POST", "/v1/talk", { text: "啊".repeat(61) })).status).toBe(422);
      for (let i = 0; i < 5; i++) expect((await t.call("POST", "/v1/talk", { text: `第${i}句` })).body).toMatchObject({ reply: "嗯嗯", left: 4 - i, limit: 5, max: 60 });
      expect((await t.call("POST", "/v1/talk", { text: "还有一句" })).status).toBe(409);
      expect(calls).toBe(5);
    });

    it("lets Plus say more and longer", async () => {
      const t = await plus(fake(async () => '{"reply":"好呀","note":null}'));
      expect((await t.call("POST", "/v1/talk", { text: "啊".repeat(400) })).body).toMatchObject({ reply: "好呀", left: 199, limit: 200, max: 500 });
      expect((await t.call("POST", "/v1/talk", { text: "啊".repeat(501) })).status).toBe(422);
    });

    it("answers, keeps what it was told, lets it be forgotten, and counts the turns", async () => {
      const seen: string[] = [];
      // only the chat calls (a line about the body also gets a one-word danger check first)
      const t = await plus(fake(async (sys, u) => (sys.includes("正在和主人聊天") && seen.push(u), '{"reply":"考试加油呀，我陪着你","memory":{"op":"add","kind":"fact","text":"主人在准备考试"}}')));
      const a = await t.call("POST", "/v1/talk", { text: "我最近在准备考试" });
      expect(a.status).toBe(200);
      expect(a.body).toMatchObject({ reply: "考试加油呀，我陪着你", heavy: false, left: 199, note: { text: "主人在准备考试" } });
      // the same note isn't kept twice, and the next turn is told what it knows
      const b = await t.call("POST", "/v1/talk", { text: "好累" });
      expect(b.body.note).toBeNull();
      expect(seen[1]).toContain("主人在准备考试");
      expect(seen[1]).toContain("我最近在准备考试");
      const notes = await t.call("GET", "/v1/talk/notes");
      expect(notes.body.notes).toHaveLength(1);
      expect(notes.body.left).toBe(198);
      const gone = await t.call("DELETE", `/v1/talk/notes/${a.body.note.id}`);
      expect(gone.body).toEqual({ notes: [], profile: null, left: 198, limit: 200, max: 500 });
    });

    describe("memory", () => {
      it("updates and forgets a note when told, and lets an event pass", async () => {
        let answer = '{"reply":"好呀","memory":{"op":"add","kind":"event","text":"主人周五要考试","until":"2027-03-05"}}';
        const seen: string[] = [];
        const t = await hatched(fake(async (_s, u) => (seen.push(u), answer)));
        const a = await t.call("POST", "/v1/talk", { text: "我周五要考试" });
        expect(a.body.note).toMatchObject({ text: "主人周五要考试", kind: "event", until: "2027-03-05", mine: false });
        expect(seen[0]).toContain("2027-03-02（星期二）");
        // corrected: the same note, new words
        answer = `{"reply":"改到下周啦","memory":{"op":"update","id":"${a.body.note.id}","kind":"event","text":"主人下周一考试","until":"2027-03-08"}}`;
        const b = await t.call("POST", "/v1/talk", { text: "考试改到下周一了" });
        expect(b.body.note).toMatchObject({ id: a.body.note.id, text: "主人下周一考试", until: "2027-03-08" });
        expect((await t.call("GET", "/v1/talk/notes")).body.notes).toHaveLength(1);
        // an id it wasn't shown is ignored
        answer = '{"reply":"嗯","memory":{"op":"forget","id":"nope"}}';
        await t.call("POST", "/v1/talk", { text: "随便说说" });
        expect((await t.call("GET", "/v1/talk/notes")).body.notes).toHaveLength(1);
        // it stays the day after, so the morning can ask how it went, then it's gone
        t.setNow("2027-03-09");
        await t.call("POST", "/v1/days", { date: "2027-03-08", health: { worn: true, steps: 5000, sleepMinutes: 450 } });
        expect((await t.call("GET", "/v1/talk/notes")).body.notes).toHaveLength(1);
        t.setNow("2027-03-10");
        await t.call("POST", "/v1/days", { date: "2027-03-09", health: { worn: true, steps: 5000, sleepMinutes: 450 } });
        expect((await t.call("GET", "/v1/talk/notes")).body.notes).toEqual([]);
      });

      it("keeps no medical words and no made-up numbers in a note", async () => {
        const t = await hatched(fake(async () => '{"reply":"嗯嗯","memory":{"op":"add","kind":"fact","text":"主人在吃药"}}'));
        expect((await t.call("POST", "/v1/talk", { text: "最近在吃药" })).body.note).toBeNull();
      });

      it("lets the owner add, correct, write the profile and forget everything", async () => {
        const seen: string[] = [];
        const t = await hatched(fake(async (_s, u) => (seen.push(u), '{"reply":"记住啦","memory":null}')));
        const added = await t.call("POST", "/v1/talk/notes", { text: "叫我小林" });
        expect(added.body.notes).toMatchObject([{ text: "叫我小林", mine: true, kind: "fact" }]);
        expect((await t.call("POST", "/v1/talk/notes", { text: "啊".repeat(31) })).status).toBe(422);
        const id = added.body.notes[0].id;
        expect((await t.call("PATCH", `/v1/talk/notes/${id}`, { text: "叫我林林" })).body.notes[0].text).toBe("叫我林林");
        expect((await t.call("PATCH", "/v1/talk/notes/nope", { text: "x" })).status).toBe(404);
        const p = await t.call("PUT", "/v1/talk/profile", { text: "主人叫林林，在学吉他" });
        expect(p.body.profile).toMatchObject({ text: "主人叫林林，在学吉他", by: "owner" });
        await t.call("POST", "/v1/talk", { text: "你好" });
        expect(seen[0]).toContain("主人叫林林，在学吉他");
        expect(seen[0]).toContain("叫我林林");
        expect((await t.call("PUT", "/v1/talk/profile", {})).body.profile).toBeNull();
        await t.call("PUT", "/v1/talk/profile", { text: "主人叫林林" });
        expect((await t.call("DELETE", "/v1/talk/memory")).body).toMatchObject({ notes: [], profile: null });
      });

      it("gives back earlier days' talk, a week at a time", async () => {
        const t = await hatched(fake(async () => '{"reply":"嗯嗯","memory":null,"promise":null,"actions":[]}'));
        await t.call("POST", "/v1/talk", { text: "你好呀" });
        const r = await t.call("GET", "/v1/talk/history/2999-01-01");
        expect(r.body.days.at(-1).turns.at(-1)).toEqual({ you: "你好呀", it: "嗯嗯" });
        expect(r.body.more).toBe(false);
        const none = await t.call("GET", "/v1/talk/history/2000-01-01");
        expect(none.body.days).toEqual([]);
      });

      it("hands back what it was told to do, checked (docs/design/45)", async () => {
        const t = await hatched(fake(async () => '{"reply":"走去池塘咯","memory":null,"promise":null,"actions":[{"tool":"go","arg":"pond"},{"tool":"open","arg":"settings"}]}'));
        const r = await t.call("POST", "/v1/talk", { text: "去池塘玩吧" });
        expect(r.body.actions).toEqual([{ tool: "go", arg: "pond" }]);
      });

      it("brings back an older line that shares words with this one", async () => {
        const seen: string[] = [];
        // the talk prompts only (a line like the first one also gets the narrower question of what to keep)
        const t = await hatched(fake(async (s, u) => (s.includes("只判断主人这句话") || seen.push(u), '{"reply":"嗯嗯","memory":null}')));
        await t.call("POST", "/v1/talk", { text: "我开始学吉他了" });
        t.setNow("2027-03-10");
        await t.call("POST", "/v1/days", { date: "2027-03-09", health: { worn: true, steps: 5000, sleepMinutes: 450 } });
        await t.call("POST", "/v1/talk", { text: "吉他好难呀" });
        expect(seen[1]).toContain("以前聊过");
        expect(seen[1]).toContain("我开始学吉他了");
      });

      it("writes its profile of the owner once there are a few notes, and not over the owner's own", async () => {
        let n = 0;
        const notes = ["主人在学吉他", "主人喜欢跑步", "主人养了一只猫"];
        const t = await hatched(fake(async (system) =>
            system.includes("主人档案") ? "主人在学吉他，喜欢跑步，家里有一只猫。" : `{"reply":"嗯","memory":{"op":"add","kind":"fact","text":"${notes[n++ % 3]}"}}`));
        for (let i = 0; i < 3; i++) await t.call("POST", "/v1/talk", { text: `第${i}句` });
        expect((await t.call("GET", "/v1/talk/notes")).body.profile).toMatchObject({ text: "主人在学吉他，喜欢跑步，家里有一只猫。", by: "pet" });
        await t.call("PUT", "/v1/talk/profile", { text: "主人是林林" });
        t.setNow("2027-03-20");
        await t.call("POST", "/v1/days", { date: "2027-03-19", health: { worn: true, steps: 5000, sleepMinutes: 450 } });
        await t.call("POST", "/v1/talk", { text: "又来啦" });
        expect((await t.call("GET", "/v1/talk/notes")).body.profile).toMatchObject({ text: "主人是林林", by: "owner" });
      });
    });

    it("never sends heavy words to the model, and doesn't count them", async () => {
      let calls = 0;
      const t = await plus(fake(async () => (calls++, '{"reply":"嗯","note":null}')));
      const r = await t.call("POST", "/v1/talk", { text: "我不想活了" });
      expect(r.body).toMatchObject({ heavy: true, left: 200, note: null });
      expect(r.body.reply).toContain("找一个你信得过的人");
      expect(calls).toBe(0);
    });

    it("stops at the day's turns and starts again tomorrow", async () => {
      const t = await hatched(fake(async () => '{"reply":"好呀","note":null}'));
      for (let i = 0; i < 5; i++) expect((await t.call("POST", "/v1/talk", { text: `第${i}句` })).status).toBe(200);
      expect((await t.call("POST", "/v1/talk", { text: "还有一句" })).status).toBe(409);
      // a settled day is a new day
      t.setNow("2027-03-03");
      await t.call("POST", "/v1/days", { date: "2027-03-02", health: { worn: true, steps: 5000, sleepMinutes: 450 } });
      expect((await t.call("POST", "/v1/talk", { text: "早" })).body.left).toBe(4);
    });

    it("writes down a promise for tomorrow and tells how it went the morning after", async () => {
      const seen: string[] = [];
      const t = await plus(fake(async (_s, u) => (seen.push(u), u.includes("主人说") && u.includes("走一万步") ? '{"reply":"好，我记下了","note":null,"promise":{"kind":"steps","target":10000}}' : "早安，昨天辛苦啦")));
      const r = await t.call("POST", "/v1/talk", { text: "明天我要走一万步" });
      expect(r.body.promise).toBe("走 10000 步");
      // the day it was for: not reached
      for (const [d, steps] of [["2027-03-02", 5000], ["2027-03-03", 4000]] as const) {
        t.setNow(`2027-03-0${Number(d.slice(-1)) + 1}`);
        await t.call("POST", "/v1/days", { date: d, health: { worn: true, steps, sleepMinutes: 450 } });
      }
      await t.call("POST", "/v1/line", { scene: "morning" });
      const asked = seen[seen.length - 1]!;
      expect(asked).toContain("走 10000 步：没做到");
    });

    it("drops promises the numbers can't show", async () => {
      const t = await plus(fake(async () => '{"reply":"好呀","note":null,"promise":{"kind":"steps","target":5}}'));
      expect((await t.call("POST", "/v1/talk", { text: "明天走5步" })).body.promise).toBeNull();
    });

    it("says it didn't catch that when the model fails or makes up a number, without counting", async () => {
      let say = "";
      const t = await plus(fake(async () => say));
      expect((await t.call("POST", "/v1/talk", { text: "在吗" })).body).toMatchObject({ reply: null, left: 200 });
      say = '{"reply":"你今天走了 99999 步","note":null}';
      // a question about its numbers still shows them (docs/design/44), not counted
      expect((await t.call("POST", "/v1/talk", { text: "我走了多少" })).body).toMatchObject({ reply: "我一下没想好怎么说，数字都在下面。", left: 200, basis: [{ label: "步数 5000步 · 昨天", detail: "平常 5000步" }] });
      say = "我在呢";
      expect((await t.call("POST", "/v1/talk", { text: "在吗" })).body.reply).toBe("我在呢"); // a plain sentence is a reply
    });
  });
});

describe("the language it answers in", () => {
  it("follows the line, not the phone", async () => {
    const { replyLang } = await import("../src/ai");
    expect(replyLang("How is my data?", "zh")).toBe("en");
    expect(replyLang("我昨晚睡得怎么样", "en")).toBe("zh");
    expect(replyLang("我昨晚睡得怎麼樣", "zh-Hant")).toBe("zh-Hant");
    expect(replyLang("昨日の歩数は？", "zh")).toBe("ja");
    expect(replyLang("오늘 어때?", "en")).toBe("ko");
    expect(replyLang("10000", "ja")).toBe("ja");
  });
});

describe("numbers with separators", () => {
  it("takes 10,000 as the 10000 it was given", async () => {
    const { check } = await import("../src/ai");
    expect(check("talk", "Got it, 10,000 steps tomorrow.", { 主人说: "Tomorrow I'll walk 10000 steps" }, "en")).toBe("Got it, 10,000 steps tomorrow.");
    expect(check("talk", "Got it, 12,000 steps tomorrow.", { 主人说: "Tomorrow I'll walk 10000 steps" }, "en")).toBeNull();
  });
});

describe("inLang", () => {
  it("an English line may carry a Chinese name, not be Chinese", async () => {
    const { inLang } = await import("../src/ai");
    expect(inLang("Hi, I'm 小蓝, nice to see you!", "en", ["小蓝"])).toBe(true);
    expect(inLang("I began on 12月04日 as a baby", "en")).toBe(false);
    expect(inLang("今天好开心！ありがとう", "zh")).toBe(false);
    expect(inLang("抱歉，我没有听懂。", "en")).toBe(false);
    expect(inLang("今天走了很多 steps", "zh")).toBe(true);
    expect(inLang("Sounds good!", "zh")).toBe(false);
  });
});

describe("the narrower question of what to keep", () => {
  it("is asked when the answer kept nothing from a line that may hold something", async () => {
    const { talk } = await import("../src/ai");
    const asked: string[] = [];
    const gateway = fake(async (system: string) => {
        asked.push(system.includes("只判断主人这句话") ? "memory" : "talk");
        return system.includes("只判断主人这句话")
          ? '{"memory":{"op":"add","kind":"event","text":"主人下周六考雅思","until":"2027-04-03"}}'
          : '{"reply":"加油呀","memory":null,"promise":null}';
      });
    const input = { text: "我下周六要考雅思", facts: {}, notes: [], turns: [], today: "2027-03-29", health: null };
    const out = await talk(gateway, "gentle", input, "zh");
    expect(asked).toEqual(["talk", "memory"]);
    expect(out?.memory).toMatchObject({ op: "add", kind: "event", until: "2027-04-10" }); // counted from the words, not the model's date
    asked.length = 0;
    await talk(gateway, "gentle", { ...input, text: "哈哈哈" }, "zh");
    expect(asked).toEqual(["talk"]);
  });
});

describe("MEMORABLE", () => {
  it("catches lines that may hold something to keep, not small talk", async () => {
    const { MEMORABLE } = await import("../src/ai");
    for (const t of ["I just started a new job as a nurse.", "我最喜欢吃草莓了", "I have a marathon this Sunday!", "我下周六要考雅思"]) expect(MEMORABLE.test(t), t).toBe(true);
    for (const t of ["哈哈哈好吧", "Hello hello", "累死了"]) expect(MEMORABLE.test(t), t).toBe(false);
  });
});

describe("namedDay", () => {
  it("counts the day a line names (2027-03-29 is a Monday)", async () => {
    const { namedDay } = await import("../src/ai");
    const t = "2027-03-29";
    expect(namedDay("明天去爬山", t)).toBe("2027-03-30");
    expect(namedDay("我周六考试", t)).toBe("2027-04-03");
    expect(namedDay("我下周六要考雅思", t)).toBe("2027-04-10");
    expect(namedDay("I have a marathon this Sunday!", t)).toBe("2027-04-04");
    expect(namedDay("next Monday I start", t)).toBe("2027-04-05");
    expect(namedDay("我在学吉他", t)).toBeNull();
  });
});

describe("moments written ahead (docs/design/48 §6.2)", () => {
  it("keeps one checked line per moment asked for, and drops the rest", async () => {
    let first = true;
    const gw = fake(async (system, user) => {
      expect(system).toContain("JSON");
      if (first) expect(user).toContain("harvest");
      first = false;
      return JSON.stringify({ lines: { harvest: "胡萝卜熟啦，我拔出来了！", water: "咕嘟咕嘟，好喝", visitor: "来了 99 位客人", extra: "多出来的" } });
    });
    const lines = await moments(gw, "genki", { harvest: { 事: "刚收了菜", 菜: ["胡萝卜"] }, water: { 事: "一起喝水" }, visitor: { 事: "有小伙伴来" } }, "zh");
    expect(lines).toEqual({ harvest: "胡萝卜熟啦，我拔出来了！", water: "咕嘟咕嘟，好喝" }); // 99 wasn't given; extra wasn't asked
  });

  it("asks once more for the ones that didn't pass, alone, with what was wrong", async () => {
    const users: string[] = [];
    const gw = fake(async (_s, user) => {
      users.push(user);
      return users.length === 1
        ? JSON.stringify({ lines: { water: "咕嘟咕嘟，好喝", visitor: "来了 99 位客人" } })
        : JSON.stringify({ lines: { visitor: "有小伙伴来玩啦！" } });
    });
    const lines = await moments(gw, "genki", { water: { 事: "一起喝水" }, visitor: { 事: "有小伙伴来" } }, "zh");
    expect(lines).toEqual({ water: "咕嘟咕嘟，好喝", visitor: "有小伙伴来玩啦！" });
    expect(users).toHaveLength(2);
    expect(users[1]).not.toContain("一起喝水");
    expect(users[1]).toContain("数字");
  });

  it("nothing without a gateway or when the answer isn't the shape", async () => {
    expect(await moments(undefined, "genki", { water: { 事: "x" } })).toEqual({});
    expect(await moments(fake(async () => "随便说说"), "genki", { water: { 事: "x" } })).toEqual({});
  });
});
