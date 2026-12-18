import { describe, expect, it } from "vitest";
import { createGame, liveDay, worldAct, guideStreak, FREEZE_PRICE, setRest, REST_BACK_BEANS, REST_MAX_DAYS, type GameState } from "../src";
import { KEEP_DAYS } from "@pulseling/engine";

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

describe("a kept week is showing up, not hitting every guideline (39 §2.1, revised)", () => {
  // Three days of 8,000 steps: three lit dots, but the minutes, strength and night rings stay open.
  const walk = { worn: true, steps: 8000, sleepMinutes: 360 };
  const keep = (s: GameState, lit: number) => {
    for (let i = 0; i < 7; i++) s = liveDay(s, (i < lit ? walk : lazy) as never);
    return s;
  };
  it("keeps the run on KEEP_DAYS lit days, with the beans only for all four rings", () => {
    let s: GameState = createGame({ userId: "keep-1", starter: "grass", installDate: "2026-03-02", history: [] });
    s = keep(s, KEEP_DAYS);
    s = keep(s, KEEP_DAYS);
    expect(guideStreak(s)).toBe(2);
    expect(s.guideMet ?? 0).toBe(0);
    expect(s.milestones?.some((m) => m.id === "guide-week")).toBe(false);
    expect(s.feed.some((f) => JSON.stringify(f.text).includes("feed.guide"))).toBe(false);
    s = keep(s, KEEP_DAYS - 1);
    expect(guideStreak(s)).toBe(0);
  });

  it("reaches the four-week milestone for someone who only walks", () => {
    let s: GameState = createGame({ userId: "keep-2", starter: "fire", installDate: "2026-03-02", history: [] });
    for (let w = 0; w < 5; w++) s = keep(s, 4);
    expect(guideStreak(s)).toBeGreaterThanOrEqual(4);
    expect(s.milestones?.some((m) => m.id === "streak-4")).toBe(true);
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

  it("ends by itself after the most days", () => {
    let s: GameState = createGame({ userId: "rest-2", starter: "fire", installDate: "2026-03-02", history: [] });
    s = setRest(s, "away");
    for (let i = 0; i < REST_MAX_DAYS + 1; i++) s = liveDay(s, lazy as never);
    expect(s.rest).toBeNull();
    expect(s.restSpans?.length).toBe(1);
  });
});
