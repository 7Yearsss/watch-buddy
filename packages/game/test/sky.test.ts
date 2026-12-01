import { describe, expect, it } from "vitest";
import { claimTogether, createGame, liveDay, setSky, TOGETHER_ITEM, type GameState } from "../src";

const day = { worn: true, steps: 8000, sleepMinutes: 450, cardioMinutes: 20, standHours: 10 };

describe("real sky", () => {
  it("rain leans the next morning towards water, and it shows that morning only", () => {
    let s: GameState = createGame({ userId: "sky", starter: "fire", installDate: "2026-03-01", history: [] });
    s = setSky(s, "rain");
    expect(s.tomorrow).toMatchObject({ weather: "water" });
    s = liveDay(s, day);
    expect(s.sky).toMatchObject({ date: s.today, kind: "rain" });
    s = liveDay(s, day);
    expect(s.sky?.date).not.toBe(s.today);
  });

  it("a weather surprise already queued wins", () => {
    let s: GameState = createGame({ userId: "sky2", starter: "fire", installDate: "2026-03-01", history: [] });
    s = { ...s, tomorrow: { date: "2026-03-02", weather: "electric" } };
    expect(setSky(s, "clear").tomorrow?.weather).toBe("electric");
  });
});

describe("walk together", () => {
  it("the reward comes once per friend per week", () => {
    const s = createGame({ userId: "t", starter: "grass", installDate: "2026-03-01", history: [] });
    const once = claimTogether(s, "f:2026-02-23", "阿跑");
    expect(once.collection[TOGETHER_ITEM]).toBe(1);
    expect(claimTogether(once, "f:2026-02-23", "阿跑")).toBe(once);
    expect(claimTogether(once, "f:2026-03-02", "阿跑").collection[TOGETHER_ITEM]).toBe(2);
  });
});
