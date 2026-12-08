import { describe, expect, it } from "vitest";
import { createGame, liveDay, openLands, worldAct, type GameState } from "../src";

const T0 = Date.UTC(2026, 2, 2, 8);
const day = { worn: true, steps: 9000, sleepMinutes: 470, standHours: 10 };
const game = (): GameState => liveDay(createGame({ userId: "lands-1", starter: "water", installDate: "2026-03-01", history: [] }), day);

/** A trip to `dest` walked all the way in one day (and its three cards collected). */
function arrive(s: GameState, dest: string, goal: number): GameState {
  s = worldAct(s, { action: "travel", dest, todaySteps: 0 }, T0);
  for (let i = 1; i <= 3; i++) s = worldAct(s, { action: "mail", todaySteps: goal }, T0 + i);
  return s;
}

describe("places (docs/design/35)", () => {
  it("open when a trip arrives there, and not before", () => {
    let s = game();
    expect(openLands(s)).toEqual([]);
    expect(() => worldAct(s, { action: "greet", land: "meadow", species: "leafcat" }, T0)).toThrow("land_closed");
    s = arrive(s, "meadow", 24_000);
    expect(openLands(s)).toEqual(["meadow"]);
  });

  it("older saves open as many places as trips finished, in order", () => {
    const s = game();
    s.world.trips = 2;
    delete s.world.lands;
    expect(openLands(s)).toEqual(["meadow", "forest"]);
  });

  it("greeting a resident: a heart a day, three befriend it (dex and skill)", () => {
    let s = arrive(game(), "meadow", 24_000);
    s = worldAct(s, { action: "greet", land: "meadow", species: "leafcat" }, T0);
    expect(s.dex.leafcat).toMatchObject({ seen: s.today });
    expect(s.world.hearts.leafcat).toBe(1);
    expect(() => worldAct(s, { action: "greet", land: "meadow", species: "leafcat" }, T0)).toThrow("greeted");
    expect(() => worldAct(s, { action: "greet", land: "meadow", species: "dolphin" }, T0)).toThrow("not_here");
    s.world.hearts.leafcat = 2;
    s.world.greeted = undefined;
    s = worldAct(s, { action: "greet", land: "meadow", species: "leafcat" }, T0);
    expect(s.dex.leafcat!.captured).toBe(s.today);
    expect(s.learned).toContain("leaf-cut");
  });

  it("gives its keepsake once a day", () => {
    let s = arrive(game(), "meadow", 24_000);
    const before = s.world.pocket.clover ?? 0;
    s = worldAct(s, { action: "gather", land: "meadow" }, T0);
    expect(s.world.pocket.clover).toBe(before + 1);
    expect(() => worldAct(s, { action: "gather", land: "meadow" }, T0)).toThrow("gathered");
  });

  it("an arrival sometimes brings an egg: a resident of the place, hatched and befriended", () => {
    let eggs = 0;
    for (let i = 0; i < 40; i++) {
      const s = arrive(liveDay(createGame({ userId: `egg-${i}`, starter: "water", installDate: "2026-03-01", history: [] }), day), "meadow", 24_000);
      const egg = s.world.mail?.egg;
      if (!egg) continue;
      eggs++;
      expect(["leafcat", "sproutbug", "tit"]).toContain(egg);
      expect(s.dex[egg]!.captured).toBe(s.today);
      expect(s.world.hearts[egg]).toBe(3);
    }
    expect(eggs).toBeGreaterThan(5);
    expect(eggs).toBeLessThan(30);
  });
});
