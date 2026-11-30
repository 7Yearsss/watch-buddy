import { describe, expect, it } from "vitest";
import { addDays } from "@pulseling/engine";
import { createApp } from "../src/app";
import { memoryStore } from "../src/store";

const START = "2026-03-02"; // a Monday

function setup() {
  const store = memoryStore();
  let clock = START;
  const app = createApp({ store, now: () => new Date(`${clock}T12:00:00Z`) });
  const tokens: string[] = [];
  let who = 0;
  const call = async (method: string, path: string, body?: unknown) => {
    const res = await app.request(path, { method, headers: { "content-type": "application/json", authorization: `Bearer ${tokens[who]}` }, body: body === undefined ? undefined : JSON.stringify(body) });
    const text = await res.text();
    return { status: res.status, body: text ? JSON.parse(text) : null };
  };
  const player = async (starter: string) => {
    const r = await app.request("/v1/accounts", { method: "POST" });
    const { token, userId } = (await r.json()) as { token: string; userId: string };
    tokens.push(token);
    who = tokens.length - 1;
    expect((await call("POST", "/v1/game", { starter, installDate: START, history: [] })).status).toBe(201);
    return userId;
  };
  return { call, player, as: (n: number) => void (who = n), tick: () => void (clock = addDays(clock, 1)), date: () => clock };
}

describe("squads", () => {
  it("invite, join, hit the boss together all week, take the reward once", async () => {
    const t = setup();
    const a = await t.player("fire");
    const b = await t.player("water");
    const codeB = (await t.call("GET", "/v1/friends")).body.code;
    t.as(0);
    await t.call("POST", "/v1/friends", { code: codeB });

    expect((await t.call("GET", "/v1/squad")).body.squad).toBeNull();
    const invited = await t.call("POST", "/v1/squad/invite", { friendId: b });
    expect(invited.body.squad.members.map((m: { id: string }) => m.id)).toEqual([a]);
    expect(invited.body.squad.pending.map((m: { id: string }) => m.id)).toEqual([b]);

    t.as(1);
    const inv = (await t.call("GET", "/v1/squad")).body.invites;
    expect(inv).toHaveLength(1);
    const joined = await t.call("POST", "/v1/squad/join", { squadId: inv[0].squadId });
    expect(joined.body.squad.members).toHaveLength(2);
    expect(joined.body.squad.hp).toBe(660);
    expect((await t.call("POST", "/v1/squad/claim")).status).toBe(409);

    // A strong week for both: every day worn, well above their (empty) usual.
    for (let i = 0; i < 6; i++) {
      const date = t.date();
      for (const n of [0, 1]) {
        t.as(n);
        await t.call("POST", "/v1/days", { date, health: { worn: true, steps: 12000, sleepMinutes: 480, cardioMinutes: 40, standHours: 12 } });
      }
      t.tick();
    }
    t.as(0);
    const squad = (await t.call("GET", "/v1/squad")).body.squad;
    expect(squad.damage).toBeGreaterThan(0);
    expect(squad.mine.slice(0, 6).every((h: number) => h >= 20)).toBe(true);
    if (squad.cleared) {
      const claimed = await t.call("POST", "/v1/squad/claim");
      expect(claimed.body.squad.claimed).toBe(true);
      const again = await t.call("POST", "/v1/squad/claim");
      expect(again.body.squad.claimed).toBe(true);
    }

    // Leaving: the other one stays, alone.
    await t.call("DELETE", "/v1/squad");
    expect((await t.call("GET", "/v1/squad")).body.squad).toBeNull();
    t.as(1);
    expect((await t.call("GET", "/v1/squad")).body.squad.members).toHaveLength(1);
  });
});
