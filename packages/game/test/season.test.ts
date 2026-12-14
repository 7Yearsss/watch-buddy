import { describe, expect, it } from "vitest";
import { createGame, liveDay, winterOf, snowballs, snowStage, yearBook, beaconToClose, beaconClose, beaconTarget, BEACON_BEANS, BEACON_MIN, type GameState } from "../src";

const good = { worn: true, steps: 9000, highIntensityMinutes: 30, highHrZoneMinutes: 0, sleepMinutes: 480 };
const lazy = { worn: true, steps: 1000, sleepMinutes: 300 };

describe("the seasons and the year (docs/design/39 §6)", () => {
  it("names winters by their December", () => {
    expect(winterOf("2026-12-08")).toBe("2026");
    expect(winterOf("2027-02-28")).toBe("2026");
    expect(winterOf("2027-03-01")).toBeNull();
  });

  it("builds a snowman from winter's counting days and pays each stage once", () => {
    let s: GameState = createGame({ userId: "snow-1", starter: "grass", installDate: "2026-11-28", history: [] });
    for (let i = 0; i < 3; i++) s = liveDay(s, good as never); // Nov 28–30: not winter yet
    expect(snowballs(s)).toBe(0);
    s = liveDay(s, lazy as never); // Dec 1, doesn't count
    expect(snowballs(s)).toBe(0);
    const before = s.world.beans;
    for (let i = 0; i < 7; i++) s = liveDay(s, good as never);
    expect(snowballs(s)).toBe(7);
    expect(snowStage(snowballs(s))).toBe(1);
    expect(JSON.stringify(s.feed)).toContain("feed.snow.1");
    expect(s.world.beans).toBeGreaterThanOrEqual(before + 10);
  });

  it("opens the year's book in December and January only", () => {
    let s: GameState = createGame({ userId: "year-1", starter: "grass", installDate: "2026-11-30", history: [] });
    for (let i = 0; i < 5; i++) s = liveDay(s, good as never);
    const b = yearBook(s)!;
    expect(b.year).toBe("2026");
    expect(b.activeDays).toBe(5);
    expect(b.steps).toBe(45000);
    expect(yearBook(s, "2027-03-01")).toBeNull();
  });

  it("adds lights by the week and pays when the lighthouse was lit", () => {
    let s: GameState = createGame({ userId: "beacon-1", starter: "grass", installDate: "2026-03-02", history: [] });
    s = liveDay(s, good as never);
    s = liveDay(s, good as never);
    expect(s.beacon).toEqual({ week: "2026-03-02", mine: 2 });
    expect(beaconToClose(s, "2026-03-04")).toBeNull();
    expect(beaconToClose(s, "2026-03-09")).toBe("2026-03-02");
    const beans = s.world.beans;
    beaconClose(s, true);
    expect(s.world.beans).toBe(beans + BEACON_BEANS);
    expect(s.beacon).toBeUndefined();
    expect(beaconTarget(0)).toBe(BEACON_MIN);
    expect(beaconTarget(1000)).toBe(950);
  });
});
