import { describe, expect, it } from "vitest";
import { challengeKind, stepChallenge, weekOf } from "../src";

const d = (date: string, x: Record<string, number> = {}) => ({ date, worn: true, ...x });

describe("weekly challenge", () => {
  it("weeks start on Monday and everyone gets the same theme", () => {
    expect(weekOf("2026-03-01")).toBe("2026-02-23"); // a Sunday
    expect(weekOf("2026-03-02")).toBe("2026-03-02");
    expect(challengeKind("2026-03-02")).toBe(challengeKind("2026-03-02"));
    expect(challengeKind("2026-03-02")).not.toBe(challengeKind("2026-03-09"));
  });

  it("four days beating your own usual open the chest once", () => {
    const history = Array.from({ length: 28 }, (_, i) => d(`2026-02-${String(i + 1).padStart(2, "0")}`, { steps: 4000, flightsClimbed: 2, standHours: 8, sleepMinutes: 400, cardioMinutes: 0, bedtimeMinutes: 0 }));
    const big = { steps: 9000, flightsClimbed: 9, standHours: 12, sleepMinutes: 480, cardioMinutes: 40, bedtimeMinutes: -60 };
    let c = null;
    let finishes = 0;
    for (let i = 2; i <= 8; i++) {
      const step = stepChallenge(c, d(`2026-03-0${i}`, big), history);
      c = step.challenge;
      if (step.finished) finishes++;
    }
    expect(c!.done).toBe(true);
    expect(c!.days.length).toBe(4);
    expect(finishes).toBe(1);
  });
});
