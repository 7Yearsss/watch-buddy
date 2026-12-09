import { describe, expect, it } from "vitest";
import { createGame, liveDay, needsAt, WORK_BASE, worldAct, type GameState } from "../src";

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
  it("work pays for the walking meanwhile, a few beans for coming home, one shift a day", () => {
    let s = game();
    const beans = s.world.beans;
    s = worldAct(s, { action: "go", kind: "work", id: "courier", hours: 4, todaySteps: 1000 }, T0);
    expect(() => worldAct(s, { action: "go", kind: "work", id: "courier", hours: 1, todaySteps: 0 }, T0)).toThrow(); // one at a time
    expect(() => worldAct(s, { action: "claim", todaySteps: 2000 }, T0 + H)).toThrow(); // not back yet
    s = worldAct(s, { action: "claim", todaySteps: 6500 }, T0 + 4 * H);
    expect(s.world.outing).toBeNull();
    expect(s.world.back).toMatchObject({ kind: "work", beans: 5 + WORK_BASE });
    expect(s.world.beans).toBe(beans + 5 + WORK_BASE);
    expect(() => worldAct(s, { action: "go", kind: "work", id: "courier", hours: 1, todaySteps: 6500 }, T0 + 5 * H)).toThrow(); // one a day
  });

  it("left to wait, a shift brings home only its base pay; a long walk is capped", () => {
    let s = worldAct(game(), { action: "go", kind: "work", id: "courier", hours: 8, todaySteps: 0 }, T0);
    s = worldAct(s, { action: "claim", todaySteps: 0 }, T0 + 8 * H);
    expect(s.world.back).toMatchObject({ beans: WORK_BASE });
    s = liveDay(s, day(470));
    s = worldAct(s, { action: "go", kind: "work", id: "courier", hours: 8, todaySteps: 0 }, T0 + 24 * H);
    s = worldAct(s, { action: "claim", todaySteps: 40000 }, T0 + 32 * H);
    expect(s.world.back).toMatchObject({ beans: 15 });
  });

  it("called back early, it's paid for the steps so far, without the bean", () => {
    let s = worldAct(game(), { action: "go", kind: "work", id: "courier", hours: 8, todaySteps: 0 }, T0);
    s = worldAct(s, { action: "recall", todaySteps: 3000 }, T0 + 2.5 * H);
    expect(s.world.back).toMatchObject({ beans: 3, recalled: true });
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

describe("good spirits", () => {
  it("fed, clean and happy when it sets out: it brings something back more often", () => {
    let cared = 0;
    let plain = 0;
    for (let i = 0; i < 60; i++) {
      for (const n of [80, 30]) {
        let s = worldAct(game(), { action: "bathe" }, T0);
        s.world.needs = { full: n, clean: n, mood: n, at: T0 + i * 10 * H, petted: 0 };
        s.world.worked = undefined;
        s = worldAct(s, { action: "go", kind: "work", id: "courier", hours: 1, todaySteps: 0 }, T0 + i * 10 * H);
        expect(s.world.outing!.cared).toBe(n === 80);
        s = worldAct(s, { action: "claim", todaySteps: 0 }, T0 + i * 10 * H + H);
        if (s.world.back!.found) n === 80 ? cared++ : plain++;
      }
    }
    expect(cared).toBeGreaterThan(plain);
  });
});

describe("trips (docs/design/25)", () => {
  const go = (s: GameState, dest = "meadow", steps = 0) => worldAct(s, { action: "travel", dest, todaySteps: steps }, T0);

  it("the road is the steps walked since it left; each third writes a card, the last one arrives with a souvenir", () => {
    let s = go(game());
    expect(s.world.trip).toMatchObject({ dest: "meadow", got: 0 });
    expect(() => worldAct(s, { action: "mail", todaySteps: 7000 }, T0)).toThrow(); // 8000 to the first stop
    s = worldAct(s, { action: "mail", todaySteps: 8000 }, T0 + 1);
    expect(s.world.mail).toMatchObject({ dest: "meadow", stop: 1, beans: 0, souvenir: null });
    expect(s.world.trip!.got).toBe(1);
    expect(() => worldAct(s, { action: "mail", todaySteps: 8000 }, T0 + 2)).toThrow(); // already got that one
    // a settled day of 9000 steps (liveDay) and today's 8000 more: 17000 → past the second stop (16000), not the third
    s = liveDay(s, day(470));
    s = worldAct(s, { action: "mail", todaySteps: 8000 }, T0 + 3);
    expect(s.world.mail!.stop).toBe(2);
    expect(() => worldAct(s, { action: "mail", todaySteps: 8000 }, T0 + 4)).toThrow();
    const beans = s.world.beans;
    s = worldAct(s, { action: "mail", todaySteps: 15000 }, T0 + 5);
    expect(s.world.mail).toMatchObject({ stop: 3, beans: 10, souvenir: "clover" });
    expect(s.world.trip).toBeNull();
    expect(s.world.beans).toBe(beans + 10);
    expect(s.world.pocket.clover).toBe(1);
    expect(s.world.trips).toBe(1);
  });

  it("steps walked before it left that day don't count", () => {
    let s = go(game(), "meadow", 5000);
    expect(() => worldAct(s, { action: "mail", todaySteps: 12999 }, T0)).toThrow(); // 7999 on the road
    s = worldAct(s, { action: "mail", todaySteps: 13000 }, T0);
    expect(s.world.mail!.stop).toBe(1);
  });

  it("a workout counts as road, 100 steps a minute, 60 minutes at most", () => {
    let s = go(game());
    s = liveDay(s, { worn: true, steps: 0, cardioMinutes: 30, sleepMinutes: 470, standHours: 10 });
    expect(() => worldAct(s, { action: "mail", todaySteps: 4999 }, T0)).toThrow(); // 3000 + 4999 < 8000
    s = worldAct(s, { action: "mail", todaySteps: 5000 }, T0);
    expect(s.world.mail!.stop).toBe(1);
    // 200 minutes in a day counts as 60: 6000
    let c = liveDay(go(game()), { worn: true, steps: 0, cardioMinutes: 200, sleepMinutes: 470, standHours: 10 });
    expect(() => worldAct(c, { action: "mail", todaySteps: 1999 }, T0)).toThrow();
    c = worldAct(c, { action: "mail", todaySteps: 2000 }, T0);
    expect(c.world.mail!.stop).toBe(1);
  });

  it("one at a time: no outing on a trip, no trip on an outing; called home it keeps the cards", () => {
    let s = go(game());
    expect(() => worldAct(s, { action: "go", kind: "work", id: "courier", hours: 1, todaySteps: 0 }, T0)).toThrow();
    expect(() => go(s, "forest")).toThrow();
    expect(() => go(game(), "moon")).toThrow();
    s = worldAct(s, { action: "mail", todaySteps: 8000 }, T0);
    s = worldAct(s, { action: "home" }, T0 + 1);
    expect(s.world.trip).toBeNull();
    expect(s.world.mail!.stop).toBe(1);
    expect(() => worldAct(s, { action: "home" }, T0 + 2)).toThrow();
    const out = worldAct(game(), { action: "go", kind: "work", id: "courier", hours: 1, todaySteps: 0 }, T0);
    expect(() => go(out)).toThrow();
  });
});
