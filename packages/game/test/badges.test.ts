import { describe, expect, it } from "vitest";
import { badges, createGame, liveDay } from "../src";

describe("secret badges", () => {
  it("are found by doing them: a 20K day, a week of good sleep, 100 flights", () => {
    let s = createGame({ userId: "u", starter: "fire", installDate: "2026-03-01", history: [] });
    const secret = () => Object.fromEntries(badges(s).filter((b) => b.hidden).map((b) => [b.id, b.progress]));
    expect(Object.values(secret()).every((p) => p < 1)).toBe(true);
    for (let i = 0; i < 8; i++) s = liveDay(s, { worn: true, steps: i === 3 ? 21000 : 7000, sleepMinutes: 470, flightsClimbed: 14, standHours: 9 });
    const now = secret();
    expect(now["twenty-k"]).toBe(1);
    expect(now["good-sleep-week"]).toBe(1);
    expect(now["climber"]).toBe(1); // 8 × 14 flights
    expect(now["half-marathon"]).toBe(0);
  });
});
