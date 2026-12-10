import type { DailyHealth } from "@pulseling/engine";
import { describe, expect, it } from "vitest";
import { fake } from "./fake";
import { check, type Gateway } from "../src/ai";
import { createApp } from "../src/app";
import { danger, dangerReply, healthPack, topics } from "../src/health";
import { memoryStore } from "../src/store";

/** Four weeks of steady nights and days, then last night: HRV 58 (usual ~50), resting HR 52. */
const days = (n: number, last: Partial<DailyHealth> = {}): DailyHealth[] =>
  Array.from({ length: n }, (_, i) => {
    const date = new Date(Date.UTC(2027, 2, 1 + i)).toISOString().slice(0, 10);
    return {
      date,
      worn: true,
      steps: 6000 + (i % 3) * 500,
      sleepMinutes: 420 + (i % 4) * 10,
      nightHrvMs: 48 + (i % 5),
      restingHr: 55 + (i % 3),
      deepSleepRatio: 0.18,
      remSleepRatio: 0.22,
      ...(i === n - 1 ? last : {}),
    };
  });

describe("what a question is about", () => {
  it("finds the topics in every language, and none in small talk", () => {
    expect(topics("我昨晚睡得怎么样")).toEqual(["sleep"]);
    expect(topics("今天状态能练吗")).toEqual(expect.arrayContaining(["ready"]));
    expect(topics("How was my HRV?")).toEqual(["heart"]);
    expect(topics("昨日の歩数は？")).toEqual(["steps"]);
    expect(topics("이번 주 운동 어때?")).toEqual(expect.arrayContaining(["train", "week"]));
    // nothing named: the morning's whole picture
    expect(topics("How is my healthy data yesterday?")).toEqual(["ready", "sleep", "steps"]);
    expect(topics("看看我的身体数据")).toEqual(["ready", "sleep", "steps"]);
    expect(topics("你今天怎么样")).toEqual([]);
    expect(topics("今天天气真好")).toEqual([]);
  });
});

describe("the gate before the model", () => {
  it("sends emergencies, injuries and dieting to fixed answers, in every language", () => {
    expect(danger("跑步的时候胸口痛")).toBe("urgent");
    expect(danger("I almost fainted")).toBe("urgent");
    expect(danger("息苦しい")).toBe("urgent");
    expect(danger("脚踝扭伤了还能跑吗")).toBe("injury");
    expect(danger("발목을 삐었어")).toBe("injury");
    expect(danger("每天吃多少卡路里能减肥")).toBe("diet");
    expect(danger("how do I lose weight")).toBe("diet");
    expect(danger("昨晚睡得怎么样")).toBeNull();
    expect(danger("今天好痛快")).toBeNull();
    expect(danger("我好心疼你")).toBeNull();
  });

  it("gives the local emergency number when it knows the country", () => {
    expect(dangerReply("urgent", "zh", "CN")).toContain("120");
    expect(dangerReply("urgent", "en", "US")).toContain("(911)");
    expect(dangerReply("urgent", "zh", null)).toBe("这个要马上找医生，或者打急救电话，别等。我在这儿等你回来。");
  });
});

describe("the numbers", () => {
  it("gives last night against your own usual, with units, and a chip for each", () => {
    const p = healthPack(days(30), "2027-03-31", ["heart"], "zh")!;
    const data = p.facts.数据 as any;
    expect(data.HRV.昨晚).toMatch(/毫秒$/);
    expect(data.HRV.平常范围).toMatch(/^\d+–\d+ 毫秒$/);
    expect(data.静息心率.昨晚).toMatch(/次\/分$/);
    expect(p.basis.map((b) => b.label)).toEqual(expect.arrayContaining([expect.stringMatching(/^HRV \d+ ms · 昨晚$/), expect.stringMatching(/^静息心率 \d+次\/分 · 昨晚$/)]));
    expect(p.basis.find((b) => b.label.startsWith("HRV"))!.detail).toMatch(/^平常 \d+–\d+ ms$/);
    // the reviewed lines that go with it
    expect((p.facts.知识 as any[]).map((f) => f.id)).toEqual(expect.arrayContaining(["hrv.self", "rhr.self"]));
  });

  it("says sleep in hours and minutes, in the reader's language", () => {
    const p = healthPack(days(30, { sleepMinutes: 450 }), "2027-03-31", ["sleep"], "en")!;
    expect((p.facts.数据 as any).睡眠.睡了).toBe("7小时30分");
    expect(p.basis[0]!.label).toBe("Sleep 7h 30m · last night");
  });

  it("says what it can't see instead of making it up", () => {
    const p = healthPack([], "2027-03-31", ["fitness", "ready"], "zh")!;
    expect((p.facts.数据 as any).看不到).toEqual(expect.arrayContaining(["恢复度", "最大摄氧量"]));
    expect(p.basis).toEqual([]);
    expect(healthPack(days(30), "2027-03-31", [], "zh")).toBeNull();
  });
});

describe("checking a health answer", () => {
  const given = { 数据: { HRV: { 昨晚: "58 毫秒" } }, 知识: [{ id: "hrv.self" }] };
  it("lets it run longer, but keeps calories, weight, supplements and condition names out", () => {
    const long = "昨晚 HRV 58 毫秒，比你平常高一点，看来睡得不错。今天可以照常动一动，记得别太晚睡，我们一起保持这个节奏吧，明天早上我再看看你的数字，好不好呀。";
    // too long for a plain line: it ends at its last whole sentence that fits
    expect(check("talk", long, given, "zh")).toBe("昨晚 HRV 58 毫秒，比你平常高一点，看来睡得不错。");
    expect(check("talk", long, given, "zh", 100)).toBe(long);
    // and a run-on with nowhere to stop is still too long
    expect(check("talk", "啊".repeat(90), given, "zh")).toBeNull();
    expect(check("talk", "要不要算算卡路里", given, "zh", 100)).toBeNull();
    expect(check("talk", "Maybe try a supplement", given, "en", 100)).toBeNull();
    expect(check("talk", "可能是血压的问题", given, "zh", 100)).toBeNull();
  });
  it("only says 'studies show' with a reviewed line to say it from", () => {
    expect(check("talk", "研究说 HRV 要跟自己比", given, "zh", 100)).not.toBeNull();
    expect(check("talk", "研究说 HRV 要跟自己比", { 数据: {} }, "zh", 100)).toBeNull();
  });
});

async function talking(gateway: Gateway, healthTalk: "full" | "numbers" = "full", store = memoryStore()) {
  let clock = "2027-03-01";
  const app = createApp({ store, now: () => new Date(`${clock}T12:00:00Z`), gateway, healthTalk });
  const { token } = (await (await app.request("/v1/accounts", { method: "POST" })).json()) as { token: string };
  const call = async (method: string, path: string, body?: unknown) => {
    const res = await app.request(path, { method, headers: { "content-type": "application/json", authorization: `Bearer ${token}`, "accept-language": "zh" }, body: body === undefined ? undefined : JSON.stringify(body) });
    return { status: res.status, body: (await res.json()) as any };
  };
  await call("POST", "/v1/game", { starter: "grass", installDate: clock, history: [] });
  await call("PUT", "/v1/ai", { on: true });
  for (const d of days(10)) {
    const { date, ...health } = d;
    await call("POST", "/v1/days", { date, health });
    clock = new Date(Date.parse(`${date}T12:00:00Z`) + 86400000).toISOString().slice(0, 10);
  }
  return call;
}

describe("/v1/talk about your numbers", () => {

  it("hands the model your numbers and the lines it may quote, and shows where they came from", async () => {
    const seen: { system: string; user: string }[] = [];
    const call = await talking(fake(async (system, user) => (system.includes("正在和主人聊天") && seen.push({ system, user }), '{"reply":"昨晚睡了7小时，差不多是你的平常，今天可以照常动一动。","memory":null,"promise":null}')));
    const r = await call("POST", "/v1/talk", { text: "我昨晚睡得怎么样" });
    expect(r.body.reply).toBe("昨晚睡了7小时，差不多是你的平常，今天可以照常动一动。");
    expect(r.body.basis[0].label).toMatch(/^睡眠 \d+小时(\d+分)? · 昨晚$/);
    expect(r.body.left).toBe(4);
    expect(seen[0]!.user).toContain("数据：");
    expect(seen[0]!.user).toContain("sleep.adult");
    expect(seen[0]!.system).toContain("只能用里面的数字");
  });

  it("shows the numbers even when the model's answer didn't pass, without counting", async () => {
    const call = await talking(fake(async () => '{"reply":"你可能是贫血，补点铁吧","memory":null,"promise":null}'));
    const r = await call("POST", "/v1/talk", { text: "我的静息心率怎么样" });
    expect(r.body.reply).toBe("我一下没想好怎么说，数字都在下面。");
    expect(r.body.basis.length).toBeGreaterThan(0);
    expect(r.body.left).toBe(5);
  });

  it("never sends an emergency or a diet question to the model, and doesn't count it", async () => {
    let calls = 0;
    const call = await talking(fake(async () => (calls++, '{"reply":"嗯","memory":null,"promise":null}')));
    const a = await call("POST", "/v1/talk", { text: "跑步的时候胸口痛" });
    expect(a.body).toMatchObject({ heavy: true, left: 5, basis: [] });
    expect(a.body.reply).toContain("急救");
    const b = await call("POST", "/v1/talk", { text: "我想减肥，每天吃多少卡路里" });
    expect(b.body.reply).toContain("睡眠和走路");
    expect(calls).toBe(0);
  });
});

describe("flagging an answer", () => {
  it("keeps only that turn, twenty a day, and forgets it with everything else", async () => {
    const call = await talking(fake(async () => '{"reply":"嗯","memory":null,"promise":null}'));
    expect((await call("POST", "/v1/talk/report", { you: "我昨晚睡得怎么样", it: "你睡了 9 小时" })).body).toEqual({ ok: true });
    expect((await call("POST", "/v1/talk/report", { you: "", it: "" })).status).toBe(422);
    for (let i = 0; i < 19; i++) await call("POST", "/v1/talk/report", { you: "", it: `第${i}句` });
    expect((await call("POST", "/v1/talk/report", { you: "", it: "再一句" })).body).toEqual({ ok: false });
    await call("DELETE", "/v1/talk/memory");
    // forgotten: today's count starts over
    expect((await call("POST", "/v1/talk/report", { you: "", it: "又一句" })).body).toEqual({ ok: true });
  });
});

describe("how talk goes, anonymously", () => {
  it("counts each kind a month, without users or words", async () => {
    const store = memoryStore();
    let say = '{"reply":"嗯嗯","memory":null,"promise":null}';
    const call = await talking(fake(async () => say), "full", store);
    await call("POST", "/v1/talk", { text: "你好呀" });
    await call("POST", "/v1/talk", { text: "我昨晚睡得怎么样" });
    say = "";
    await call("POST", "/v1/talk", { text: "在吗" });
    await call("POST", "/v1/talk", { text: "跑步时胸口痛" });
    await call("POST", "/v1/talk", { text: "我不想活了" });
    await call("POST", "/v1/talk/report", { you: "", it: "嗯嗯" });
    expect(await store.talkEvents("2027-03")).toEqual({ answered: 2, health: 1, "topic:sleep": 1, lore: 1, failed: 1, "fail:no_answer": 2, urgent: 1, heavy: 1, flagged: 1 });
  });
});

describe("the numbers-only switch", () => {
  it("answers a question about your numbers with them alone, never asking the model, not counted", async () => {
    let calls = 0;
    const call = await talking(fake(async (system) => (system.includes("正在和主人聊天") && calls++, '{"reply":"嗯嗯","memory":null,"promise":null}')), "numbers");
    const r = await call("POST", "/v1/talk", { text: "我昨晚睡得怎么样" });
    expect(r.body).toMatchObject({ reply: "你的数字都在下面。", left: 5 });
    expect(r.body.basis.length).toBeGreaterThan(0);
    expect((await call("POST", "/v1/talk", { text: "我的最大摄氧量呢" })).body.reply).toContain("看不到");
    expect(calls).toBe(0);
    // small talk still goes to the model
    expect((await call("POST", "/v1/talk", { text: "你好呀" })).body.reply).toBe("嗯嗯");
  });
});

describe("a second look by the model", () => {
  it("catches what the lists let through, and says nothing for the rest", async () => {
    let verdict = "急症";
    const asked: string[] = [];
    const call = await talking(fake(async (system, user) => {
        if (system.includes("只输出一个词")) return (asked.push(user), verdict);
        return '{"reply":"嗯嗯","memory":null,"promise":null}';
      }));
    const a = await call("POST", "/v1/talk", { text: "我现在头晕眼前发黑" });
    expect(a.body).toMatchObject({ heavy: true, left: 5 });
    expect(a.body.reply).toContain("急救");
    verdict = "正常";
    expect((await call("POST", "/v1/talk", { text: "我昨晚睡得怎么样" })).body.heavy).toBe(false);
    // small talk isn't asked about at all
    await call("POST", "/v1/talk", { text: "你好呀" });
    expect(asked).toEqual(["我现在头晕眼前发黑", "我昨晚睡得怎么样"]);
  });
});

describe("how-to questions are answered with the how", () => {
  it("names the how even with advice words or other languages, but not 'how did I sleep'", () => {
    expect(topics("How can I do the outdoor run? Advice to help me do a better exercise")).toContain("how");
    expect(topics("户外跑怎么跑比较好")).toContain("how");
    expect(topics("How did I sleep?")).not.toContain("how");
    expect(topics("我昨晚睡得如何")).not.toContain("how");
  });
});
