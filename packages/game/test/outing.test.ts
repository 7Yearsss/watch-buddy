import { describe, expect, it } from "vitest";
import { createGame, liveDay, needsAt, worldAct, type GameState } from "../src";

const H = 3_600_000;
const T0 = Date.UTC(2026, 2, 2, 8);
const day = (sleep: number) => ({ worn: true, steps: 9000, sleepMinutes: sleep, standHours: 10 });
const game = (sleep = 470): GameState => liveDay(createGame({ userId: "out-1", starter: "fire", installDate: "2026-03-01", history: [] }), day(sleep));

describe("needs (docs/design/19)", () => {
  it("drift down with time, never below zero, and food, a bath and a stroke bring them up", () => {
    let s = worldAct(game(), { action: "bathe" }, T0);
    expect(s.world.needs!.clean).toBe(100);
    expect(needsAt(s.world.needs!, T0 + 10 * H).clean).toBe(85);
    expect(needsAt(s.world.needs!, T0 + 100 * H).full).toBe(0);
    const mood = needsAt(s.world.needs!, T0 + H).mood;
    s = worldAct(s, { action: "pet" }, T0 + H);
    expect(s.world.needs!.mood).toBe(Math.round(Math.min(100, mood + 8)));
    // a second stroke within ten minutes doesn't count
    const again = worldAct(s, { action: "pet" }, T0 + H + 60_000);
    expect(again.world.needs!.mood).toBe(s.world.needs!.mood);
  });
});

describe("outings", () => {
  it("work pays by the hour plus overtime for the walking meanwhile", () => {
    let s = game();
    const beans = s.world.beans;
    s = worldAct(s, { action: "go", kind: "work", id: "courier", hours: 4, todaySteps: 1000 }, T0);
    expect(() => worldAct(s, { action: "go", kind: "work", id: "courier", hours: 1, todaySteps: 0 }, T0)).toThrow(); // one at a time
    expect(() => worldAct(s, { action: "claim", todaySteps: 2000 }, T0 + H)).toThrow(); // not back yet
    s = worldAct(s, { action: "claim", todaySteps: 6500 }, T0 + 4 * H);
    expect(s.world.outing).toBeNull();
    expect(s.world.back).toMatchObject({ kind: "work", beans: 2 * 4 + 5 });
    expect(s.world.beans).toBe(beans + 13);
  });

  it("called back early, it's paid for the whole hours it worked, no overtime", () => {
    let s = worldAct(game(), { action: "go", kind: "work", id: "courier", hours: 8, todaySteps: 0 }, T0);
    s = worldAct(s, { action: "recall", todaySteps: 20000 }, T0 + 2.5 * H);
    expect(s.world.back).toMatchObject({ beans: 4, recalled: true });
  });

  it("better jobs open with classes; a class's grade follows last night's sleep, one a day", () => {
    let s = game(480);
    expect(() => worldAct(s, { action: "go", kind: "work", id: "shop", hours: 1, todaySteps: 0 }, T0)).toThrow();
    const before = s.pet.statGrowth.defense;
    s = worldAct(s, { action: "go", kind: "study", id: "defense", hours: 4, todaySteps: 0 }, T0);
    s = worldAct(s, { action: "claim", todaySteps: 0 }, T0 + 4 * H);
    expect(s.world.back).toMatchObject({ grade: "A", gain: 6 });
    expect(s.pet.statGrowth.defense).toBe(before + 6);
    expect(() => worldAct(s, { action: "go", kind: "study", id: "defense", hours: 4, todaySteps: 0 }, T0 + 5 * H)).toThrow();
    s = liveDay(s, day(300));
    s.world.needs = { full: 100, clean: 100, mood: 100, at: T0 + 24 * H, petted: 0 }; // fed and happy again
    s = worldAct(s, { action: "go", kind: "study", id: "defense", hours: 4, todaySteps: 0 }, T0 + 24 * H);
    s = worldAct(s, { action: "claim", todaySteps: 0 }, T0 + 28 * H);
    expect(s.world.back).toMatchObject({ grade: "C", gain: 2 });
    expect(s.world.courses!.defense).toBe(2);
  });

  it("always goes, even hungry; a packed lunch spares its tummy and it brings something home", () => {
    const s = worldAct(game(), { action: "bathe" }, T0);
    s.world.needs = { full: 5, clean: 100, mood: 5, at: T0, petted: 0 };
    const hungry = worldAct(s, { action: "go", kind: "work", id: "courier", hours: 1, todaySteps: 0 }, T0);
    expect(hungry.world.needs!.full).toBe(0);

    s.world.pocket.berry = 1;
    let fed = worldAct(s, { action: "go", kind: "work", id: "courier", hours: 1, todaySteps: 0, lunch: "berry" }, T0);
    expect(fed.world.pocket.berry).toBeUndefined();
    expect(fed.world.needs!.full).toBe(5);
    fed = worldAct(fed, { action: "claim", todaySteps: 0 }, T0 + H);
    const found = fed.world.back!.found!;
    expect(found).toBeTruthy();
    expect(fed.world.pocket[found]).toBe(1);

    expect(() => worldAct(s, { action: "go", kind: "work", id: "courier", hours: 1, todaySteps: 0, lunch: "carrot" }, T0)).toThrow(/not_in_pocket/);
  });
});
