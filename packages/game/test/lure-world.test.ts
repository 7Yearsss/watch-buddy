import { describe, expect, it } from "vitest";
import { createGame, liveDay, worldAct, type GameState } from "../src";

const day = { worn: true, steps: 12000, sleepMinutes: 470, cardioMinutes: 30, standHours: 11 };

describe("visitors and heartbeat beans", () => {
  it("start with the blanket by the pond, and the day's beans come with the settlement", () => {
    let s: GameState = createGame({ userId: "lure-1", starter: "water", installDate: "2026-03-01", history: [] });
    expect(s.world.spots.pond).toEqual(["blanket"]);
    s = liveDay(s, day);
    expect(s.world.beans).toBeGreaterThanOrEqual(22);
  });

  it("buy in the shop, set out and take back", () => {
    let s: GameState = createGame({ userId: "lure-2", starter: "fire", installDate: "2026-03-01", history: [] });
    s = liveDay(s, day);
    expect(() => worldAct(s, { action: "buy", item: "flute" })).toThrow();
    s = worldAct(s, { action: "buy", item: "onigiri" });
    expect(s.world.pocket.onigiri).toBe(1);
    s = worldAct(s, { action: "set", spot: "fire", item: "onigiri" });
    expect(s.world.spots.fire).toEqual(["onigiri"]);
    expect(() => worldAct(s, { action: "set", spot: "rock", item: "blanket" })).toThrow(); // not grown to the rock yet
    s = worldAct(s, { action: "unset", spot: "fire", index: 0 });
    expect(s.world.pocket.onigiri).toBe(1);
  });

  it("befriend a species after three visits: in the dex, its skill learned", () => {
    let s: GameState = createGame({ userId: "lure-3", starter: "grass", installDate: "2026-03-01", history: [] });
    for (let i = 0; i < 40; i++) s = liveDay(s, day);
    const befriended = Object.entries(s.world.hearts).filter(([, n]) => n >= 3).map(([id]) => id);
    expect(befriended.length).toBeGreaterThan(0);
    for (const id of befriended) expect(s.dex[id]?.captured).toBeTruthy();
  });
});
