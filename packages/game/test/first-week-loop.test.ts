import { describe, expect, it } from "vitest";
import { addDays, type DailyHealth } from "@pulseling/engine";
import { BOSS_BEANS, createGame, fightBoss, liveDay, type GameState } from "../src";

const day = (i: number): Omit<DailyHealth, "date"> => ({
  worn: true, steps: 6000 + (i % 5) * 800, standHours: 10, activeEnergyKcal: 420, flightsClimbed: 6,
  sleepMinutes: 420, bedtimeMinutes: -30, deepSleepRatio: 0.16, nightHrvMs: 45, restingHr: 62,
  cardioMinutes: i % 3 === 0 ? 30 : 0, strengthMinutes: i % 4 === 0 ? 30 : 0,
});
const start = "2026-03-01";
const history = Array.from({ length: 28 }, (_, i) => ({ date: addDays(start, i - 28), ...day(i) }));
const hatch = (userId: string): GameState => createGame({ userId, starter: (["fire", "water", "grass"] as const)[userId.length % 3], installDate: start, history });

describe("the first week closes its loops", () => {
  it("the first morning after hatching always meets a wild creature (decision 70)", () => {
    for (let i = 0; i < 40; i++) {
      const s = liveDay(hatch(`player-${i}`), day(0));
      expect(s.morning?.encounter, `player-${i}`).toBe(true);
      expect(Object.keys(s.dex).length).toBeGreaterThan(0);
    }
  });

  it("every weekly boss win pays beans, not only the first", () => {
    let wins = 0;
    for (let p = 0; p < 12 && wins < 2; p++) {
      let s = hatch(`boss-${p}`);
      for (let i = 0; i < 28; i++) {
        s = liveDay(s, day(i));
        if (!s.bossPending) continue;
        const before = s.world.beans;
        s = fightBoss(s, 1);
        if (s.boss?.result.winner === "a") {
          wins++;
          expect(s.world.beans - before).toBe(BOSS_BEANS);
          expect(s.feed.some((f) => f.kind === "boss" && f.date === s.boss?.date)).toBe(true);
        } else {
          expect(s.world.beans).toBe(before);
        }
      }
    }
    expect(wins).toBeGreaterThanOrEqual(2);
  });
});
