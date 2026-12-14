import { describe, expect, it } from "vitest";
import { createGame, FORAGE_EVERY, FORAGE_MAX, foragedToday, forageFind, liveDay, worldAct, type GameState } from "../src";

const game = (id = "forage-1"): GameState => liveDay(createGame({ userId: id, starter: "grass", installDate: "2026-03-01", history: [] }), { worn: true, steps: 9000, sleepMinutes: 470 });
const pocketed = (s: GameState) => Object.values(s.world.pocket).reduce((n, c) => n + c, 0);

describe("walking drops (docs/design/53)", () => {
  it("picks up one thing every FORAGE_EVERY steps, all that's waiting at once, never twice", () => {
    let s = game();
    expect(() => worldAct(s, { action: "forage", todaySteps: FORAGE_EVERY - 1 })).toThrow();
    const beans = s.world.beans, items = pocketed(s);
    s = worldAct(s, { action: "forage", todaySteps: 3 * FORAGE_EVERY + 400 });
    expect(foragedToday(s)).toHaveLength(3);
    const got = foragedToday(s).reduce((n, f) => n + (f.item === "bean" ? 0 : f.n), 0);
    const gotBeans = foragedToday(s).reduce((n, f) => n + (f.item === "bean" ? f.n : 0), 0);
    expect(pocketed(s) - items).toBe(got);
    expect(s.world.beans - beans).toBe(gotBeans);
    expect(() => worldAct(s, { action: "forage", todaySteps: 3 * FORAGE_EVERY + 900 })).toThrow();
    s = worldAct(s, { action: "forage", todaySteps: 5 * FORAGE_EVERY });
    expect(foragedToday(s)).toHaveLength(5);
  });

  it("stops at FORAGE_MAX a day, and the same walk finds the same things", () => {
    let s = game();
    s = worldAct(s, { action: "forage", todaySteps: 99_000 });
    expect(foragedToday(s)).toHaveLength(FORAGE_MAX);
    expect(() => worldAct(s, { action: "forage", todaySteps: 100_000 })).toThrow();
    const again = worldAct(game(), { action: "forage", todaySteps: 99_000 });
    expect(foragedToday(again)).toEqual(foragedToday(s));
  });

  it("is mostly little finds, sometimes beans", () => {
    const counts: Record<string, number> = {};
    for (let u = 0; u < 200; u++) {
      const s = game(`u${u}`);
      for (let i = 0; i < FORAGE_MAX; i++) {
        const f = forageFind(s, i);
        counts[f.item] = (counts[f.item] ?? 0) + 1;
      }
    }
    const total = Object.values(counts).reduce((a, b) => a + b, 0);
    expect((counts.bean ?? 0) / total).toBeLessThan(0.25);
    expect((counts.seed ?? 0) / total).toBeGreaterThan(0.15);
  });
});
