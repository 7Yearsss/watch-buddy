import { describe, expect, it } from "vitest";
import { check, say, type Gateway } from "../src/ai";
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

describe("saying it", () => {
  it("tries twice, then gives up", async () => {
    let calls = 0;
    const odd: Gateway = { complete: async () => (calls++, "你要去看医生") };
    expect(await say(odd, "morning", "genki", facts)).toBeNull();
    expect(calls).toBe(2);
    let n = 0;
    const second: Gateway = { complete: async () => (n++ === 0 ? "你要去看医生" : "早安！") };
    expect(await say(second, "morning", "genki", facts)).toBe("早安！");
  });
  it("is quiet without a model", async () => {
    expect(await say(undefined, "morning", "genki", facts)).toBeNull();
  });
});

describe("/v1/line", () => {
  async function hatched(gateway?: Gateway) {
    const store = memoryStore();
    let clock = "2027-03-01";
    const app = createApp({ store, now: () => new Date(`${clock}T12:00:00Z`), gateway });
    const { token } = (await (await app.request("/v1/accounts", { method: "POST" })).json()) as { token: string };
    const call = async (method: string, path: string, body?: unknown) => {
      const res = await app.request(path, { method, headers: { "content-type": "application/json", authorization: `Bearer ${token}` }, body: body === undefined ? undefined : JSON.stringify(body) });
      return { status: res.status, body: (await res.json()) as any };
    };
    expect((await call("POST", "/v1/game", { starter: "grass", installDate: clock, history: [] })).status).toBe(201);
    // a settled day gives the next morning
    await call("POST", "/v1/days", { date: "2027-03-01", health: { worn: true, steps: 5000, sleepMinutes: 450 } });
    clock = "2027-03-02";
    return { call, setNow: (d: string) => void (clock = d) };
  }

  it("is null without a gateway", async () => {
    const t = await hatched();
    expect((await t.call("POST", "/v1/line", { scene: "morning" })).body).toEqual({ text: null });
  });

  it("writes once a day and keeps it, so the cost is fixed", async () => {
    let calls = 0;
    const t = await hatched({ complete: async () => (calls++, "早安，今天也一起慢慢走吧") });
    const a = await t.call("POST", "/v1/line", { scene: "morning" });
    expect(a.body).toEqual({ text: "早安，今天也一起慢慢走吧" });
    const b = await t.call("POST", "/v1/line", { scene: "morning" });
    expect(b.body).toEqual(a.body);
    expect(calls).toBe(1);
  });

  it("doesn't try again the same day after a line fails the checks", async () => {
    let calls = 0;
    const t = await hatched({ complete: async () => (calls++, "你该去医院") });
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
    const t = await hatched({ complete: async (_s, u) => ((seen = u), "今天送信很顺利，带回了一枚贝壳") });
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

  it("keeps the weekly letter for Plus, and without a letter or Plus says nothing", async () => {
    let calls = 0;
    const t = await hatched({ complete: async () => (calls++, "这一周真好") });
    expect((await t.call("POST", "/v1/line", { scene: "weekly", key: "2027-03-01" })).body).toEqual({ text: null });
    expect(calls).toBe(0);
  });

  it("says a word about yesterday's guest only for that day, once", async () => {
    let calls = 0;
    const t = await hatched({ complete: async () => (calls++, "老朋友又来了") });
    expect((await t.call("POST", "/v1/line", { scene: "visit", key: "2000-01-01" })).body).toEqual({ text: null });
    expect(calls).toBe(0);
  });

  it("says nothing after a boss fight without Plus or without a fight", async () => {
    let calls = 0;
    const t = await hatched({ complete: async () => (calls++, "打得真痛快") });
    expect((await t.call("POST", "/v1/line", { scene: "battle", key: "2027-03-01" })).body).toEqual({ text: null });
    expect(calls).toBe(0);
  });

  it("looks back over the week once there's a week and the one before it, once a week", async () => {
    let calls = 0;
    const t = await hatched({ complete: async () => (calls++, "这周比上周走得多一些") });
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
});
