import { describe, expect, it } from "vitest";
import { addDays, bedtimeSpread, dayBeans, guideMet, guideOf, readiness, trainingLoad, loadBeans, sleepMix, stimulusLines, stimulusZone, grewFrom, formLine, usualRange, evolutionEta, bodyWeather, type DailyHealth } from "../src";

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
  it("gives each part your usual range, its last seven nights and the night's sleep stages", () => {
    const varied = days("2026-11-01", 20, (i) => ({ nightHrvMs: 40 + i, restingHr: 60, sleepMinutes: 450 }));
    const r = readiness([...varied, day("2026-11-21", { nightHrvMs: 70, restingHr: 58, sleepMinutes: 420, deepSleepRatio: 0.18, remSleepRatio: 0.22 })])!;
    const hrv = r.parts.find((p) => p.key === "hrv")!;
    expect(hrv.band).toEqual([45, 54]);
    expect(hrv.week).toEqual([54, 55, 56, 57, 58, 59, 70]);
    expect(r.parts.find((p) => p.key === "rhr")!.band).toEqual([60, 60]);
    expect(r).toMatchObject({ date: "2026-11-21", deep: 0.18, rem: 0.22 });
    const few = readiness([...varied.slice(-5), day("2026-11-21", { nightHrvMs: 50 })])!;
    expect(few.parts.find((p) => p.key === "hrv")!.band).toBeNull();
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

describe("professional data", () => {
  const month = days("2026-11-01", 20, () => ({ nightHrvMs: 50, restingHr: 60, sleepMinutes: 450, nightRespiratoryRate: 14 }));
  it("reads faster breathing in sleep as strain", () => {
    const calm = readiness([...month, day("2026-11-21", { nightHrvMs: 50, restingHr: 60, sleepMinutes: 450, nightRespiratoryRate: 14 })])!;
    const fast = readiness([...month, day("2026-11-21", { nightHrvMs: 50, restingHr: 60, sleepMinutes: 450, nightRespiratoryRate: 16.5 })])!;
    expect(calm.parts.map((p) => p.key)).toContain("breath");
    expect(fast.parts.find((p) => p.key === "breath")!.score).toBe(0);
    expect(fast.score).toBeLessThan(calm.score);
  });
  it("pays more workout beans for a harder session, by load tier", () => {
    expect(loadBeans(undefined)).toBe(0);
    expect(loadBeans(29)).toBe(0);
    expect(loadBeans(30)).toBe(5);
    expect(loadBeans(100)).toBe(8);
    expect(loadBeans(200)).toBe(10);
    expect(dayBeans({ trimp: 160 })).toBe(10);
    // The flat 20-minute rule still counts on its own.
    expect(dayBeans({ cardioMinutes: 25, trimp: 10 })).toBe(5);
  });
  it("measures load in TRIMP once the days carry it, minutes otherwise", () => {
    const withT = days("2026-11-01", 35, (i) => ({ trimp: i >= 28 ? 120 : 60, highIntensityMinutes: 30 }));
    expect(trainingLoad(withT, "2026-12-05")!).toMatchObject({ unit: "trimp", week: 840, usual: 420, trend: "spike" });
    const without = days("2026-11-01", 35, () => ({ highIntensityMinutes: 30 }));
    expect(trainingLoad(without, "2026-12-05")!.unit).toBe("min");
  });
  it("averages deep and REM sleep over the last staged nights", () => {
    expect(sleepMix(days("2026-11-01", 2, () => ({ deepSleepRatio: 0.2, remSleepRatio: 0.2 })))).toBeUndefined();
    expect(sleepMix(days("2026-11-01", 5, (i) => ({ deepSleepRatio: 0.1 + i * 0.05, remSleepRatio: 0.22 })))).toEqual({ deep: 0.2, rem: 0.22 });
  });
});

describe("today's stimulus (39 §1.1)", () => {
  const month = days("2026-11-01", 42, (i) => ({ trimp: i % 2 ? 80 : 20, sleepMinutes: 450 }));
  const asOf = addDays("2026-11-01", 42);
  it("puts three rising lines from fitness and fatigue", () => {
    const s = stimulusLines(month, asOf);
    expect(s.unit).toBe("trimp");
    expect(s.estimate).toBe(false);
    expect(s.effective).toBeGreaterThanOrEqual(15);
    expect(s.enough).toBeGreaterThan(s.effective);
    expect(s.over).toBeGreaterThan(s.enough);
    // Fitness ~50 a day: keeping it is ~25, enough lands around a usual hard day.
    expect(s.effective).toBeCloseTo(25, -1);
    expect(s.enough).toBeGreaterThan(60);
    expect(s.enough).toBeLessThan(200);
  });
  it("lowers the lines on a low morning and raises them on a good one", () => {
    const ok = stimulusLines(month, asOf, "ok");
    expect(stimulusLines(month, asOf, "low").enough).toBeLessThan(ok.enough);
    expect(stimulusLines(month, asOf, "high").enough).toBeGreaterThan(ok.enough);
  });
  it("guesses from minutes without heart-rate load, and for a new player", () => {
    const mins = stimulusLines(days("2026-11-01", 30, () => ({ highIntensityMinutes: 30 })), addDays("2026-11-01", 30));
    expect(mins.unit).toBe("min");
    expect(mins.estimate).toBe(true);
    const fresh = stimulusLines([], "2026-12-08");
    expect(fresh).toMatchObject({ estimate: true, effective: 60, enough: 135, over: 270 });
  });
  it("names the zone", () => {
    const l = { effective: 30, enough: 100, over: 200 };
    expect([0, 30, 120, 250].map((x) => stimulusZone(x, l))).toEqual(["warm", "effective", "enough", "over"]);
  });
  it("turns yesterday's training into strength overnight", () => {
    const hard = [...month, day(asOf, { trimp: 160, sleepMinutes: 460 })];
    expect(grewFrom(hard)).toEqual({ date: asOf, level: "full" });
    expect(grewFrom([...month, day(asOf, { trimp: 160, sleepMinutes: 300 })])?.level).toBe("half");
    expect(grewFrom([...month, day(asOf, { trimp: 5, sleepMinutes: 460 })])).toBeNull();
  });
});

describe("the form line and usual range (39 §1.2, §1.4)", () => {
  it("waits for 28 days, then draws 30 days with a band", () => {
    expect(formLine(days("2026-11-01", 12, () => ({ trimp: 50 })), "2026-11-13").need).toBe(16);
    const f = formLine(days("2026-10-01", 70, (i) => ({ trimp: 50, workouts: i % 3 ? [] : [{ activity: "running", kind: "cardio", minutes: 30, trimp: 50 }] })), "2026-12-10");
    expect(f.need).toBe(0);
    expect(f.days).toHaveLength(30);
    const last = f.days[29]!;
    expect(last.value).toBe(50);
    expect(last.low).toBe(40);
    expect(last.high).toBe(65);
  });
  it("is the middle half of the last 28 worn days", () => {
    const r = usualRange(days("2026-11-01", 28, (i) => ({ steps: 1000 * (i + 1) })), "2026-11-29");
    expect(r.steps).toEqual([7750, 21250]);
    expect(usualRange(days("2026-11-01", 5, () => ({ steps: 1 })), "2026-11-06").steps).toBeNull();
  });
});

describe("evolution eta (39 §1.6)", () => {
  const st = { nextStage: "juvenile" as const, progress: 100, threshold: 200, daysInStage: 3, minDays: 10, ready: false };
  it("is held back by points or by days, whichever is longer", () => {
    expect(evolutionEta(st, [10, 10, 10], 15)).toEqual({ days: 10, by: "points", avgGain: 10 });
    expect(evolutionEta(st, [50, 50], 15)).toEqual({ days: 7, by: "days", avgGain: 50 });
    expect(evolutionEta({ ...st, ready: true }, [], 15)?.days).toBe(0);
    expect(evolutionEta({ ...st, nextStage: null }, [], 15)).toBeNull();
    expect(evolutionEta(st, [], 15)?.avgGain).toBe(15);
  });
});

describe("body weather (docs/design/39 §5.2)", () => {
  const base = (i: number) => ({ date: addDays("2026-03-01", i), worn: true, restingHr: 58 + (i % 3), nightHrvMs: 50 + (i % 5), nightRespiratoryRate: 14 + (i % 2) * 0.4 });
  it("is clear on a usual night, and counts the signals that sit far off", () => {
    const usual = Array.from({ length: 28 }, (_, i) => base(i));
    const asOf = addDays("2026-03-01", 29);
    expect(bodyWeather([...usual, base(28)], asOf)?.level).toBe(0);
    const off = { ...base(28), restingHr: 70, nightHrvMs: 30, nightRespiratoryRate: 17 };
    const w = bodyWeather([...usual, off], asOf);
    expect(w?.level).toBe(3);
    expect(w?.signals.map((s) => s.id)).toEqual(["hr", "hrv", "resp"]);
    expect(bodyWeather(usual.slice(0, 5).concat(off), asOf)).toBeNull();
  });
});
