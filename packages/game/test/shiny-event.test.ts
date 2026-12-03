import { describe, expect, it } from "vitest";
import { BUILTIN_CONFIG, createGame, liveDay, withConfig, type GameState } from "../src";

/** Shiny monsters met over 40 days by 60 players, with the given events running all the while. */
function shinies(events: typeof BUILTIN_CONFIG.events): number {
  const config = { ...BUILTIN_CONFIG, version: "t", events };
  let n = 0;
  withConfig(config, () => {
    for (let u = 0; u < 60; u++) {
      let s: GameState = createGame({ userId: `shiny-${u}`, starter: "water", installDate: "2026-03-01", history: [] });
      for (let i = 0; i < 40; i++) s = liveDay(s, { worn: true, steps: 9000, sleepMinutes: 450, cardioMinutes: 30, standHours: 10 });
      n += Object.values(s.dex).filter((e) => e.shiny).length;
    }
  });
  return n;
}

describe("shiny event", () => {
  it("makes shiny monsters show up several times as often", () => {
    const base = shinies([]);
    const boosted = shinies([{ id: "glow", text: "闪光周", start: "2026-01-01", end: "2027-01-01", effect: { shinyBoost: 8 } }]);
    expect(boosted).toBeGreaterThan(base * 3);
  });
});
