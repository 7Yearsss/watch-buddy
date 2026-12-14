import { describe, expect, it } from "vitest";
import { createGame, liveDay, monthFacts, prevMonth, startTrial, type GameState } from "../src";

const good = { worn: true, steps: 9000, highIntensityMinutes: 30, highHrZoneMinutes: 0, sleepMinutes: 480 };

describe("Plus's monthly gift and report (docs/design/40)", () => {
  it("names the month before", () => {
    expect(prevMonth("2027-01")).toBe("2026-12");
    expect(prevMonth("2026-11")).toBe("2026-10");
  });

  it("gives a freeze and a piece of furniture once a month, only with Plus", () => {
    let s: GameState = createGame({ userId: "plus-1", starter: "grass", installDate: "2026-11-27", history: [] });
    s = liveDay(s, good as never);
    expect(s.plusMonth).toBeUndefined();
    s = startTrial(s);
    s = liveDay(s, good as never);
    expect(s.plusMonth).toBe("2026-11");
    expect(s.freezes).toBe(1);
    const pieces = (f?: Record<string, number>) => Object.values(f ?? {}).reduce((a, n) => a + n, 0);
    const before = pieces(s.world.furniture);
    expect(before).toBeGreaterThan(0);
    s = liveDay(s, good as never); // settles Nov 29: same month, nothing more
    expect(pieces(s.world.furniture)).toBe(before);
    s = liveDay(s, good as never); // settles Nov 30 into the morning of Dec 1
    expect(s.plusMonth).toBe("2026-12");
    expect(pieces(s.world.furniture)).toBe(before + 1);
    expect(JSON.stringify(s.feed)).toContain("feed.plus.");
  });

  it("sums a month from its settled days", () => {
    let s: GameState = createGame({ userId: "plus-2", starter: "grass", installDate: "2026-11-01", history: [] });
    for (let i = 0; i < 10; i++) s = liveDay(s, good as never);
    const m = monthFacts(s, "2026-11")!;
    expect(m.worn).toBe(10);
    expect(m.steps).toBe(9000);
    expect(m.sleep).toBe(480);
    expect(m.weakest).toBe("strength");
    expect(monthFacts(s, "2026-10")).toBeNull();
  });
});
