import { describe, expect, it } from "vitest";
import { growthForLevel, levelOf, levelProgress } from "@pulseling/engine";
import { bossLevel, createGame, foeLevel, liveDay } from "../src";

describe("level", () => {
  it("reads total growth as Lv 1–100, quick at first", () => {
    expect(levelOf(0)).toBe(1);
    expect(levelOf(growthForLevel(10))).toBe(10);
    expect(levelOf(growthForLevel(10) - 1)).toBe(9);
    expect(levelOf(1e9)).toBe(100);
    expect(levelProgress(growthForLevel(5) + 3)).toEqual({ level: 5, into: 3, need: growthForLevel(6) - growthForLevel(5) });
  });

  it("a week of ordinary days is several levels; foes stand where the pet was a week ago", () => {
    let s = createGame({ userId: "lv", starter: "fire", installDate: "2026-03-01", history: [] });
    for (let i = 0; i < 14; i++) s = liveDay(s, { worn: true, steps: 8000, sleepMinutes: 450 });
    const now = levelOf(s.pet.totalGrowth);
    expect(now).toBeGreaterThanOrEqual(10);
    expect(foeLevel(s)).toBeLessThan(now);
  });

  it("living well wins more of the daily fights than barely wearing it", () => {
    const run = (steps: number) => {
      let s = createGame({ userId: `lv-${steps}`, starter: "grass", installDate: "2026-03-01", history: [] });
      let wins = 0;
      for (let i = 0; i < 40; i++) {
        s = liveDay(s, { worn: true, steps: i < 20 ? 6000 : steps, sleepMinutes: i < 20 ? 420 : steps > 6000 ? 480 : 360 });
        if (i >= 20 && s.morning?.trial.result.winner === "a") wins++;
      }
      return wins;
    };
    expect(run(12000)).toBeGreaterThanOrEqual(run(1500));
  });
});

describe("the body counts, not only the change (49 §C2, C3)", () => {
  const live = (steps: number, sleepMinutes: number, cardioMinutes: number) => {
    let s = createGame({ userId: "body", starter: "fire", installDate: "2026-03-01", history: [] });
    for (let i = 0; i < 30; i++) s = liveDay(s, { worn: true, steps, sleepMinutes, cardioMinutes });
    return s;
  };

  it("an active month grows more than an ordinary one, and past the caps nothing more", () => {
    const ordinary = live(7000, 430, 5).pet.totalGrowth;
    const active = live(11000, 470, 35).pet.totalGrowth;
    expect(active).toBeGreaterThan(ordinary * 1.1);
    expect(live(25000, 470, 35).pet.totalGrowth / active).toBeLessThan(1.01);
  });

  it("the weekly boss stands where an ordinary player would be, whoever fights it", () => {
    const a = live(2000, 380, 0);
    const b = live(11000, 470, 35);
    expect(bossLevel(a, a.today)).toBe(bossLevel(b, b.today));
    expect(levelOf(b.pet.totalGrowth)).toBeGreaterThan(bossLevel(b, b.today));
  });
});
