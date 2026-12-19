import { describe, expect, it } from "vitest";
import type { GameState } from "@pulseling/game";
import { createApp } from "../src/app";
import { memoryStore } from "../src/store";

const TODAY = "2026-03-10";

function setup() {
  const store = memoryStore();
  const app = createApp({ store, dev: false, now: () => new Date(`${TODAY}T12:00:00Z`) });
  let token = "";
  const call = async (method: string, path: string, body?: unknown) => {
    const res = await app.request(path, {
      method,
      headers: { "content-type": "application/json", ...(token ? { authorization: `Bearer ${token}` } : {}) },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    const text = await res.text();
    return { status: res.status, body: text ? JSON.parse(text) : null };
  };
  const start = async () => {
    const r = await call("POST", "/v1/accounts");
    token = r.body.token;
    expect((await call("POST", "/v1/game", { starter: "fire", installDate: TODAY, history: [] })).status).toBe(201);
    return r.body.userId as string;
  };
  const edit = async (userId: string, f: (s: GameState) => void) => {
    const g = (await store.getGame(userId))!;
    f(g.state);
    expect(await store.saveGame(userId, g.state, g.rev, `${TODAY}T12:00:00Z`)).toBe(true);
  };
  return { call, start, edit };
}

describe("Bond on the pet page and PUT /v1/form (docs/design/55)", () => {
  it("is null before adult, and no look can be worn", async () => {
    const t = setup();
    await t.start();
    const view = await t.call("GET", "/v1/game");
    expect(view.body.display.bond).toBeNull();
    expect(view.body.starCap).toBe(5);
    expect((await t.call("PUT", "/v1/form", { form: "leafcat" })).status).toBe(409);
  });

  it("shows the ladder and wears only open looks", async () => {
    const t = setup();
    const id = await t.start();
    await t.edit(id, (s) => {
      s.pet = { ...s.pet, stage: "adult", adultVariant: "pure", adultForm: "capybara", totalGrowth: 1000 };
      s.bond = { from: 970, seen: 0, look: "capybara" };
    });
    let bond = (await t.call("GET", "/v1/game")).body.display.bond;
    expect(bond).toMatchObject({ level: 0, into: 30, need: 60, next: { kind: "form", n: 2 } });
    expect(bond.next.name).toBe("第2个样子");
    expect(bond.forms).toEqual([
      { id: "capybara", name: expect.any(String), open: true, at: 0, worn: true },
      { id: "leafcat", name: expect.any(String), open: false, at: 1, worn: false },
      { id: "squirrel", name: expect.any(String), open: false, at: 4, worn: false },
    ]);
    const locked = await t.call("PUT", "/v1/form", { form: "leafcat" });
    expect(locked.status).toBe(409);
    expect(locked.body.error.code).toBe("form_locked");

    // Bond 1 opens the second look; a level owed but not yet reached shows as a full bar due tomorrow.
    await t.edit(id, (s) => void (s.bond = { from: 800, seen: 1, look: "capybara" }));
    const worn = await t.call("PUT", "/v1/form", { form: "leafcat" });
    expect(worn.status).toBe(200);
    expect(worn.body.display.adultForm).toBe("leafcat");
    bond = worn.body.display.bond;
    expect(bond).toMatchObject({ level: 1, into: 100, need: 100, etaDays: 1, next: { kind: "stars", n: 6 } });
    expect(bond.forms.map((f: { id: string; open: boolean; worn: boolean }) => [f.id, f.open, f.worn])).toEqual([
      ["capybara", true, false],
      ["leafcat", true, true],
      ["squirrel", false, false],
    ]);
    expect((await t.call("PUT", "/v1/form", { form: "squirrel" })).status).toBe(409);
    expect((await t.call("PUT", "/v1/form", { form: "owl" })).status).toBe(409);
    expect((await t.call("PUT", "/v1/form", {})).status).toBe(422);
  });
});
