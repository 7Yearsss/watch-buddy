import { describe, expect, it } from "vitest";
import { addDays, bedtimeSpread, dayBeans, guideMet, guideOf, readiness, trainingLoad, type DailyHealth } from "../src";

const day = (date: string, x: Partial<DailyHealth> = {}): DailyHealth => ({ date, worn: true, ...x });
const days = (from: string, n: number, x: (i: number) => Partial<DailyHealth>) => Array.from({ length: n }, (_, i) => day(addDays(from, i), x(i)));

describe("the week against the guidelines", () => {
  it("counts vigorous minutes twice, strength days, 7,000-step days and good nights", () => {
    const week = days("2026-12-07", 7, (i) => ({ highIntensityMinutes: 20, highHrZoneMinutes: i < 2 ? 10 : 0, strengthMinutes: i % 3 === 0 ? 30 : 0, steps: i < 5 ? 8000 : 3000, sleepMinutes: i < 5 ? 450 : 360 }));
    const g = guideOf(week);
    expect(g).toEqual({ minutes: 160, strengthDays: 3, stepDays: 5, nights: 5 });
    expect(guideMet(g)).toBe(true);
    expect(guideMet({ ...g, strengthDays: 1 })).toBe(false);
  });
  it("leaves unworn days out", () => {
    expect(guideOf([{ date: "2026-12-07", worn: false, steps: 9000 }]).stepDays).toBe(0);
  });
});

describe("readiness", () => {
  const month = days("2026-11-01", 20, () => ({ nightHrvMs: 50, restingHr: 60, sleepMinutes: 450 }));
  it("is middling on an ordinary night", () => {
    const r = readiness([...month, day("2026-11-21", { nightHrvMs: 50, restingHr: 60, sleepMinutes: 420 })])!;
    expect(r.parts.map((p) => p.key)).toEqual(["hrv", "rhr", "sleep"]);
    expect(r.score).toBeGreaterThanOrEqual(60);
    expect(r.grade).not.toBe("low");
  });
  it("is low after a short night with HRV down and heart rate up", () => {
    const r = readiness([...month, day("2026-11-21", { nightHrvMs: 38, restingHr: 66, sleepMinutes: 240 })])!;
    expect(r.grade).toBe("low");
  });
  it("needs data to compare with", () => {
    expect(readiness([day("2026-11-21", { nightHrvMs: 50 })])).toBeUndefined();
  });
});

describe("bedtimes and load", () => {
  it("measures how far bedtimes wander", () => {
    expect(bedtimeSpread(days("2026-11-01", 7, () => ({ bedtimeMinutes: -30 })))).toBe(0);
    expect(bedtimeSpread(days("2026-11-01", 4, (i) => ({ bedtimeMinutes: i % 2 ? 60 : -60 })))).toBe(60);
    expect(bedtimeSpread(days("2026-11-01", 3, () => ({ bedtimeMinutes: 0 })))).toBeUndefined();
  });
  it("flags a sharp rise in the week's minutes", () => {
    const h = [...days("2026-11-01", 28, () => ({ highIntensityMinutes: 20 })), ...days("2026-11-29", 7, () => ({ highIntensityMinutes: 40 }))];
    expect(trainingLoad(h, "2026-12-05")).toMatchObject({ week: 280, usual: 140, trend: "spike" });
  });
});

describe("rest days", () => {
  it("earn the workout beans when readiness was low", () => {
    expect(dayBeans({ steps: 0 }, undefined, true)).toBe(5);
    expect(dayBeans({ steps: 0 })).toBe(0);
  });
});
