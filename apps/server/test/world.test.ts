import { describe, expect, it } from "vitest";
import { createApp } from "../src/app";
import { memoryStore } from "../src/store";

/** A hatched pet on a pinned clock, and a way to act in its world. */
async function hatched() {
  const store = memoryStore();
  let clock = "2027-03-01";
  const app = createApp({ store, now: () => new Date(`${clock}T12:00:00Z`) });
  const { token } = (await (await app.request("/v1/accounts", { method: "POST" })).json()) as { token: string };
  const call = async (method: string, path: string, body?: unknown) => {
    const res = await app.request(path, { method, headers: { "content-type": "application/json", authorization: `Bearer ${token}` }, body: body === undefined ? undefined : JSON.stringify(body) });
    return { status: res.status, body: (await res.json()) as any };
  };
  const first = await call("POST", "/v1/game", { starter: "grass", installDate: clock, history: [] });
  expect(first.status).toBe(201);
  const act = (body: Record<string, unknown>) => call("POST", "/v1/world", body);
  return { call, act, view: first.body, setNow: (d: string) => void (clock = d) };
}

describe("the small world's things", () => {
  it("shares the pond between devices and rejects stale actions without double credit", async () => {
    const t = await hatched();
    const date = t.view.today;
    const plan = { kind: "walk", minimum: 5, target: 10, weekdays: [1, 3, 5], hour: 12 };
    const pond = (revision: number, op: string, extra = {}) =>
      t.act({ action: "pond", command: { date, revision, op, ...extra } });
    expect((await pond(0, "plan", { plan })).body.world.pond.plan).toEqual(plan);
    const activity = { choice: "walk", amount: 7 };
    const replies = await Promise.all([pond(1, "health", activity), pond(1, "manual", activity)]);
    expect(replies.map(r => r.status).sort()).toEqual([200, 409]);
    expect((await pond(2, "leaf", { choice: "curl" })).status).toBe(200);
    const saved = (await t.call("GET", "/v1/game")).body.world.pond;
    expect(saved).toMatchObject({ revision: 3, leaf: "curl", outings: 1, records: [{ date, amount: 7, short: true }] });
    expect((await pond(3, "dock", { choice: "reeds" })).status).toBe(409);
  });

  it("digs each of today's mounds once, into the pocket", async () => {
    const t = await hatched();
    const digs = t.view.world.digs as { spot: number; item: string; u: number }[];
    expect(digs).toHaveLength(3);
    for (const d of digs) expect(d.u).toBeGreaterThan(0), expect(d.u).toBeLessThan(1);
    const r = await t.act({ action: "dig", spot: digs[0]!.spot });
    expect(r.status).toBe(200);
    expect(r.body.world.digs).toHaveLength(2);
    expect(r.body.world.pocket).toEqual([{ item: digs[0]!.item, count: 1 }]);
    expect((await t.act({ action: "dig", spot: digs[0]!.spot })).status).toBe(409);
    expect((await t.act({ action: "dig" })).status).toBe(422);
  });

  it("puts things down and picks them back up", async () => {
    const t = await hatched();
    const d = t.view.world.digs[0];
    await t.act({ action: "dig", spot: d.spot });
    const down = await t.act({ action: "place", item: d.item, x: 999, y: 300 });
    expect(down.status).toBe(200);
    expect(down.body.world.pocket).toEqual([]);
    const placed = down.body.world.placed[0];
    expect(placed).toMatchObject({ item: d.item, x: 252, y: 300 });
    expect((await t.act({ action: "place", item: d.item, x: 10, y: 10 })).status).toBe(409); // pocket's empty
    const up = await t.act({ action: "pickup", id: placed.id });
    expect(up.body.world.placed).toEqual([]);
    expect(up.body.world.pocket).toEqual([{ item: d.item, count: 1 }]);
  });

  it("grows a crop with the steps walked, then it can be eaten", async () => {
    const t = await hatched();
    // dig until there's a seed (mounds change every day)
    let seed = false;
    for (let day = 1; day <= 20 && !seed; day++) {
      for (const d of (await t.call("GET", "/v1/game")).body.world.digs) {
        const r = await t.act({ action: "dig", spot: d.spot });
        if (d.item === "seed") seed = true;
        expect(r.status).toBe(200);
      }
      if (!seed) t.setNow(`2027-03-${String(day + 1).padStart(2, "0")}`), await t.call("POST", "/v1/days", { date: `2027-03-${String(day).padStart(2, "0")}`, health: { worn: true, steps: 100 } });
    }
    expect(seed).toBe(true);
    expect((await t.act({ action: "plant", plot: 2, todaySteps: 1000 })).status).toBe(409); // the garden isn't open yet
    const planted = await t.act({ action: "plant", plot: 2, todaySteps: 30_000 }); // 15,000 + half of the rest
    expect(planted.status).toBe(200);
    expect(planted.status).toBe(200);
    const crop = planted.body.world.plots[2].crop as string;
    expect(["carrot", "radish", "beet"]).toContain(crop);
    expect((await t.act({ action: "plant", plot: 2, todaySteps: 30_000 })).status).toBe(409);
    expect((await t.act({ action: "harvest", plot: 2, todaySteps: 31_000 })).status).toBe(409); // not ripe
    const got = await t.act({ action: "harvest", plot: 2, todaySteps: 31_600 });
    expect(got.status).toBe(200);
    expect(got.body.world.plots[2].crop).toBeNull();
    expect(got.body.world.pocket.find((p: any) => p.item === crop)?.count).toBe(1);
    const before = got.body.world.bitesLeft;
    const ate = await t.act({ action: "eat", item: crop });
    expect(ate.status).toBe(200);
    expect(ate.body.world.bitesLeft).toBe(before - 1);
    expect((await t.act({ action: "eat", item: "shell" })).status).toBe(409);
  });

  it("has a stall order on the board once the garden is open, filled with crops (docs/design/46)", async () => {
    const t = await hatched();
    expect(t.view.world.board.order).toBeNull();
    for (let day = 1; day <= 2; day++) {
      t.setNow(`2027-03-0${day + 1}`);
      await t.call("POST", "/v1/days", { date: `2027-03-0${day}`, health: { worn: true, steps: 15_000 } });
    }
    const v = (await t.call("GET", "/v1/game")).body;
    expect(v.world.board.order).toEqual({ need: 3, beans: 10, done: false });
    expect(v.world.plots.every((p: any) => p.seed === false)).toBe(true);
    const r = await t.act({ action: "sell" });
    expect(r.status).toBe(409);
    expect(r.body.error.code).toBe("not_enough_crops");
  });
});
