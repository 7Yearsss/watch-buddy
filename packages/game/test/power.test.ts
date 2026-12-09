import { describe, expect, it } from "vitest";
import { createGame, liveDay, power, powerOf, SKILL_POWER, type GameState } from "../src";

const day = { worn: true, steps: 12000, sleepMinutes: 470, cardioMinutes: 30, standHours: 11 };
const fresh = (id: string): GameState => createGame({ userId: id, starter: "grass", installDate: "2026-03-01", history: [] });

describe("战力 (packages/game power.ts)", () => {
  it("is the stats plus skills, grows with the days, and the week's parts add up to its gain", () => {
    let s = liveDay(fresh("power-1"), day);
    const start = power(s).value;
    expect(start).toBeGreaterThan(200);
    for (let i = 0; i < 5; i++) s = liveDay(s, day);
    const p = power(s);
    expect(p.value).toBeGreaterThan(start);
    expect(p.gain).toBe(p.parts.reduce((a, x) => a + x.n, 0));
    expect(p.parts.every((x) => x.n > 0)).toBe(true);
  });

  it("counts a skill a friend taught", () => {
    const s = liveDay(fresh("power-2"), day);
    const before = powerOf(s.pet, s.learned);
    expect(powerOf(s.pet, [...s.learned, "night-fang"])).toBe(before + SKILL_POWER);
  });

  it("starts the week's count again on Monday", () => {
    let s = fresh("power-3");
    for (let i = 0; i < 9; i++) s = liveDay(s, day);
    expect(s.powerMark?.week).toBeDefined();
    const week = s.powerMark!.week;
    for (let i = 0; i < 7; i++) s = liveDay(s, day);
    expect(s.powerMark!.week).not.toBe(week);
  });
});

describe("a befriended visitor comes to help (docs/design/48 C)", () => {
  it("leaves a seed each time it comes back", () => {
    let s = fresh("help-1");
    let helped = 0;
    for (let i = 0; i < 60; i++) {
      const friends = new Set(Object.keys(s.dex).filter((id) => s.dex[id]!.captured));
      const seeds = s.world.pocket.seed ?? 0;
      s = liveDay(s, day);
      const back = s.world.visits.list.filter((v) => friends.has(v.species)).length;
      expect((s.world.pocket.seed ?? 0) - seeds).toBeGreaterThanOrEqual(back);
      helped += back;
    }
    expect(helped).toBeGreaterThan(0);
  });
});
