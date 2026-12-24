import { describe, expect, it } from "vitest";
import { createGame, liveDay, worldAct, guideStreak, FREEZE_PRICE, setRest, REST_BACK_BEANS, REST_MAX_DAYS, type GameState } from "../src";

// A day that closes every ring over a week: 30 vigorous minutes, strength, 9,000 steps, a long night.
const full = { worn: true, steps: 9000, highIntensityMinutes: 30, highHrZoneMinutes: 0, strengthMinutes: 20, sleepMinutes: 480 };
const lazy = { worn: true, steps: 1000, sleepMinutes: 300 };

const week = (s: GameState, d: object) => {
  for (let i = 0; i < 7; i++) s = liveDay(s, d as never);
  return s;
};

describe("weeks in a row and freezes (docs/design/39 §2.1)", () => {
  it("counts kept weeks, a freeze saves a missed one, and milestones come once", () => {
    // 2026-03-02 is a Monday.
    let s: GameState = createGame({ userId: "streak-1", starter: "grass", installDate: "2026-03-02", history: [] });
    s = week(s, full);
    s = week(s, full);
    expect(guideStreak(s)).toBe(2);
    expect(s.milestones?.some((m) => m.id === "guide-week")).toBe(true);
    s.world.beans = FREEZE_PRICE;
    s = worldAct(s, { action: "buy", item: "freeze" }, Date.now());
    expect(s.freezes).toBe(1);
    expect(s.world.beans).toBe(0);
    expect(() => worldAct(s, { action: "buy", item: "freeze" }, Date.now())).toThrow();
    s = week(s, lazy);
    expect(s.freezes).toBe(0);
    expect(guideStreak(s)).toBe(3);
    s = week(s, lazy);
    expect(guideStreak(s)).toBe(0);
    const ids = s.milestones!.map((m) => m.id);
    expect(new Set(ids).size).toBe(ids.length);
    expect(ids).toContain("day-7");
  });
});

describe("landmarks (docs/design/39 §3)", () => {
  it("are built with beans and pay when the body lights them", () => {
    let s: GameState = createGame({ userId: "lm-1", starter: "fire", installDate: "2026-03-02", history: [] });
    s.world.beans = 120;
    s = worldAct(s, { action: "buy", item: "landmark-sunflower" }, Date.now());
    expect(s.world.landmarks).toEqual(["sunflower"]);
    expect(s.world.beans).toBe(0);
    expect(() => worldAct(s, { action: "buy", item: "landmark-sunflower" }, Date.now())).toThrow();
    const dark = liveDay(s, { ...lazy, daylightMinutes: 5 } as never).world.beans;
    const sunny = liveDay(s, { ...lazy, daylightMinutes: 45 } as never).world.beans;
    expect(sunny - dark).toBe(3);
  });
});

describe("resting (docs/design/39 §5.1)", () => {
  it("skips the weeks it touches, keeps the boss away and welcomes it back", () => {
    let s: GameState = createGame({ userId: "rest-1", starter: "water", installDate: "2026-03-02", history: [] });
    s = week(s, full);
    s = week(s, full);
    expect(guideStreak(s)).toBe(2);
    s = setRest(s, "sick");
    s = week(s, lazy);
    s = week(s, lazy);
    // two lazy weeks while resting: skipped, the run neither grows nor breaks
    expect(guideStreak(s)).toBe(2);
    expect(s.bossPending).toBeNull();
    const before = s.world.beans;
    s = setRest(s, null);
    expect(s.rest).toBeNull();
    expect(s.world.beans - before).toBe(REST_BACK_BEANS);
    s = week(s, full);
    s = week(s, full);
    expect(guideStreak(s)).toBeGreaterThanOrEqual(3);
  });

  it("waits for explicit return even after three weeks", () => {
    let s: GameState = createGame({ userId: "rest-2", starter: "fire", installDate: "2026-03-02", history: [] });
    s = setRest(s, "away");
    for (let i = 0; i < REST_MAX_DAYS + 1; i++) s = liveDay(s, lazy as never);
    expect(s.rest?.why).toBe("away");
    s = setRest(s, null);
    expect(s.rest).toBeNull();
    expect(s.restSpans?.length).toBe(1);
  });
});
