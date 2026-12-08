import { describe, expect, it } from "vitest";
import type { Gateway } from "../src/ai";
import { createApp } from "../src/app";
import { pickRecall } from "../src/memory";
import { memoryStore, type TalkNote } from "../src/store";

const note = (id: string, kind: TalkNote["kind"], text: string, until: string | null = null, mine = false): TalkNote => ({ id, text, at: "2027-03-01", kind, until, mine });

describe("what it brings up in the morning", () => {
  const today = "2027-03-10"; // a Wednesday
  it("asks how yesterday's event went first, then today's, then one coming up", () => {
    const notes = [note("a", "event", "主人周二考试", "2027-03-09"), note("b", "event", "主人今天比赛", today), note("c", "event", "主人周五出差", "2027-03-12")];
    expect(pickRecall(notes, today, [])!.note.id).toBe("a");
    expect(pickRecall(notes, today, [])!.how).toContain("昨天");
    expect(pickRecall(notes.slice(1), today, [])!.how).toContain("今天");
    expect(pickRecall(notes.slice(2), today, [])!.how).toContain("还有 2 天");
  });

  it("asks after a goal only after a few quiet days, the owner's own first", () => {
    const notes = [note("g", "goal", "主人想跑完半马"), note("p", "plan", "主人每周练三次", null, true)];
    expect(pickRecall(notes, today, [])!.note.id).toBe("p");
    expect(pickRecall(notes, today, [{ date: "2027-03-08", id: "x" }])).toBeNull();
    expect(pickRecall([note("f", "fact", "主人养了一只猫")], today, [])).toBeNull();
  });

  it("brings things up twice a week at most, and not the same one within two weeks", () => {
    const notes = [note("a", "event", "主人周二考试", "2027-03-09")];
    expect(pickRecall(notes, today, [{ date: "2027-03-08", id: "x" }, { date: "2027-03-09", id: "y" }])).toBeNull();
    expect(pickRecall(notes, today, [{ date: "2027-03-01", id: "a" }])).toBeNull();
  });
});

describe("the morning line remembers", () => {
  it("brings up yesterday's exam once, in the morning after", async () => {
    const store = memoryStore();
    let clock = "2027-03-01";
    const users: string[] = [];
    const gateway: Gateway = {
      complete: async (system, user) => {
        users.push(user);
        if (system.includes("正在和主人聊天")) return '{"reply":"加油呀","memory":{"op":"add","kind":"event","text":"主人明天考试","until":"2027-03-03"},"promise":null}';
        return "考试怎么样呀";
      },
    };
    const app = createApp({ store, now: () => new Date(`${clock}T12:00:00Z`), gateway });
    const { token } = (await (await app.request("/v1/accounts", { method: "POST" })).json()) as { token: string };
    const call = async (method: string, path: string, body?: unknown) => {
      const res = await app.request(path, { method, headers: { "content-type": "application/json", authorization: `Bearer ${token}` }, body: body === undefined ? undefined : JSON.stringify(body) });
      return { status: res.status, body: (await res.json()) as any };
    };
    await call("POST", "/v1/game", { starter: "grass", installDate: clock, history: [] });
    await call("PUT", "/v1/ai", { on: true });
    clock = "2027-03-02";
    await call("POST", "/v1/days", { date: "2027-03-01", health: { worn: true, steps: 5000, sleepMinutes: 450 } });
    expect((await call("POST", "/v1/talk", { text: "我明天要考试了" })).body.note).toMatchObject({ kind: "event", until: "2027-03-03" });
    // the morning after the exam
    for (const d of ["2027-03-03", "2027-03-04"]) {
      await call("POST", "/v1/days", { date: d === "2027-03-03" ? "2027-03-02" : "2027-03-03", health: { worn: true, steps: 5000, sleepMinutes: 450 } });
      clock = d;
    }
    users.length = 0;
    expect((await call("POST", "/v1/line", { scene: "morning" })).body.text).toBe("考试怎么样呀");
    expect(users[0]).toContain("主人明天考试");
    expect(users[0]).toContain("问问主人怎么样了");
  });
});
