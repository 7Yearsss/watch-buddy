import { describe, expect, it } from "vitest";
import { createGame, liveDay, setSky, type GameState } from "../src";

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
