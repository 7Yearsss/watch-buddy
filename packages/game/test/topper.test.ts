import { describe, expect, it } from "vitest";
import { badges, createGame, liveDay, setTopper, toppersUnlocked, TOPPERS, type GameState } from "../src";

describe("toppers", () => {
  it("one unlocks per earned badge, in order; locked ones can't be worn; null takes it off", () => {
    let s: GameState = createGame({ userId: "top", starter: "grass", installDate: "2026-03-01", history: [] });
    expect(toppersUnlocked(s)).toEqual([]);
    expect(setTopper(s, "leaf")).toBe(s);
    // A 20K day earns a secret badge: the first topper opens.
    s = liveDay(s, { worn: true, steps: 21000, sleepMinutes: 450, standHours: 10 });
    const earned = badges(s).filter((b) => b.progress >= 1).length;
    expect(earned).toBeGreaterThan(0);
    expect(toppersUnlocked(s)).toEqual(TOPPERS.slice(0, earned));
    s = setTopper(s, "leaf");
    expect(s.topper).toBe("leaf");
    expect(setTopper(s, "antenna").topper).toBe(earned >= TOPPERS.length ? "antenna" : "leaf");
    expect(setTopper(s, null).topper).toBeNull();
  });
});
