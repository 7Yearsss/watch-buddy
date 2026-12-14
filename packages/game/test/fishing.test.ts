import { describe, expect, it } from "vitest";
import { createGame, FISH, liveDay, nightCatch, worldAct, type GameState } from "../src";

const night = (sleepMinutes?: number, deepSleepRatio?: number, bedtimeMinutes?: number) => ({ date: "2026-03-10", worn: true, steps: 6000, sleepMinutes, deepSleepRatio, bedtimeMinutes });
const usual = Array.from({ length: 14 }, (_, i) => ({ date: `2026-02-${String(i + 10).padStart(2, "0")}`, worn: true, steps: 6000, sleepMinutes: 380, deepSleepRatio: 0.15, bedtimeMinutes: 1380 }));

describe("night fishing (board ㊽)", () => {
  it("sleep sets the tier: none without data, +1 for a long night, +1 for more deep sleep than usual", () => {
    expect(nightCatch("u", "2026-03-11", night(), usual).tier).toBe(0);
    expect(nightCatch("u", "2026-03-11", night(360, 0.1), usual).tier).toBe(0);
    for (let d = 1; d <= 20; d++) {
      const m = `2026-04-${String(d).padStart(2, "0")}`;
      expect([1, 3]).toContain(nightCatch("u", m, night(450, 0.1), usual).tier);
      expect([2, 3]).toContain(nightCatch("u", m, night(450, 0.2), usual).tier);
      const c = nightCatch("u", m, night(450, 0.2), usual);
      expect(FISH.find((f) => f.id === c.fish)!.tier).toBe(c.tier);
    }
  });

  it("the morning reels it in: the first of a kind to the tank, the next to the pocket", () => {
    let s: GameState = createGame({ userId: "fish-1", starter: "water", installDate: "2026-03-01", history: [] });
    s = liveDay(s, { worn: true, steps: 6000, sleepMinutes: 300 });
    expect(s.world.rod).toMatchObject({ date: s.today, tier: 0 });
    s = worldAct(s, { action: "reel" });
    expect(s.world.tank).toEqual([s.world.rod!.fish]);
    expect(() => worldAct(s, { action: "reel" })).toThrow("reeled");
    s.world.rod = { date: s.today, tier: 0, fish: s.world.tank![0]! };
    const before = s.world.pocket.fish ?? 0;
    s = worldAct(s, { action: "reel" });
    expect(s.world.pocket.fish).toBe(before + 1);
    expect(s.world.rod!.first).toBe(false);
  });

  it("a rod left overnight is brought in before the next goes down", () => {
    let s: GameState = createGame({ userId: "fish-2", starter: "water", installDate: "2026-03-01", history: [] });
    s = liveDay(s, { worn: true, steps: 6000 });
    const first = s.world.rod!.fish;
    s = liveDay(s, { worn: true, steps: 6000 });
    expect(s.world.tank).toContain(first);
    expect(s.world.rod!.reeled).toBeFalsy();
  });
});
