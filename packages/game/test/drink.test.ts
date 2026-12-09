import { describe, expect, it } from "vitest";
import { createGame, CUPS_MAX, cupsToday, liveDay, worldAct, WATER_STEPS, WATERINGS, type GameState } from "../src";

const T0 = Date.UTC(2026, 2, 2, 8);
const game = (): GameState => liveDay(createGame({ userId: "drink-1", starter: "grass", installDate: "2026-03-01", history: [] }), { worn: true, steps: 9000, sleepMinutes: 470 });

describe("drinking water with it (docs/design/48, H)", () => {
  it("lifts its mood a little, waters the garden for the first few, stops at the day's cups", () => {
    let s = game();
    s.world.plots[0] = { crop: "carrot", at: 1000 };
    s.world.needs = { full: 80, clean: 80, mood: 50, at: T0, petted: 0 };
    s = worldAct(s, { action: "drink" }, T0);
    expect(cupsToday(s)).toBe(1);
    expect(s.world.needs!.mood).toBeGreaterThan(50);
    expect(s.world.plots[0]!.at).toBe(1000 - WATER_STEPS);
    for (let i = 1; i < CUPS_MAX; i++) s = worldAct(s, { action: "drink" }, T0 + i * 60_000);
    expect(s.world.plots[0]!.at).toBe(1000 - WATERINGS * WATER_STEPS);
    expect(() => worldAct(s, { action: "drink" }, T0 + 3_600_000)).toThrow();
  });
});
