/**
 * The fitness side, measured against public guidelines as well as against yourself (docs/design/36):
 * - the week against WHO 2020 (150 minutes of moderate-or-harder activity, vigorous counting double; strength on two
 *   days) plus steps (benefits flatten past ~7,000 a day, Lancet Public Health 2025) and good nights;
 * - this morning's readiness: last night's HRV and resting heart rate against your own month, and how you slept;
 * - how regular bedtimes are (regularity predicts health better than length, Sleep 2023);
 * - this week's training load against the four weeks before (a rough guide, not an injury predictor).
 * All of it is pure, so the phone (engine.js) and the server agree to the number.
 */
import { goodNight, goodNightAt } from "./night";
import type { DailyHealth } from "./types";
import { addDays } from "./util";
import { weekStart } from "./weekly";

/** The week's four targets. */
export const GUIDE = { minutes: 150, strengthDays: 2, strengthAt: 10, stepDays: 5, stepsAt: 7000, nights: 5 } as const;
/** Closing all four in a week. */
export const GUIDE_BEANS = 30;

/** Minutes toward the WHO 150: exercise minutes (moderate or harder), with high-heart-rate minutes counted again. */
export const guideMinutes = (d: Pick<DailyHealth, "highIntensityMinutes" | "highHrZoneMinutes">) =>
  (d.highIntensityMinutes ?? 0) + (d.highHrZoneMinutes ?? 0);

export interface GuideWeek {
  minutes: number;
  strengthDays: number;
  stepDays: number;
  nights: number;
}

/** The four counts over some days (worn ones only). A day's night is the one after it (DailyHealth's sleep). */
export function guideOf(days: DailyHealth[], usualSleep?: number): GuideWeek {
  const worn = days.filter((d) => d.worn);
  return {
    minutes: Math.round(worn.reduce((a, d) => a + guideMinutes(d), 0)),
    strengthDays: worn.filter((d) => (d.strengthMinutes ?? 0) >= GUIDE.strengthAt).length,
    stepDays: worn.filter((d) => (d.steps ?? 0) >= GUIDE.stepsAt).length,
    nights: worn.filter((d) => goodNight(d.sleepMinutes, usualSleep)).length,
  };
}

export const guideMet = (g: GuideWeek) =>
  g.minutes >= GUIDE.minutes && g.strengthDays >= GUIDE.strengthDays && g.stepDays >= GUIDE.stepDays && g.nights >= GUIDE.nights;

/** The settled days of the week `date` is in, up to and including it. */
export const weekDays = (history: DailyHealth[], date: string) => {
  const from = weekStart(date);
  return history.filter((d) => d.date >= from && d.date <= date);
};

const median = (v: number[]) => {
  if (!v.length) return undefined;
  const a = [...v].sort((x, y) => x - y);
  const m = a.length >> 1;
  return a.length % 2 ? a[m]! : (a[m - 1]! + a[m]!) / 2;
};
const clamp = (x: number) => Math.max(0, Math.min(100, Math.round(x)));

export interface ReadinessPart {
  key: "hrv" | "rhr" | "sleep" | "breath";
  value: number;
  /** Your usual (the month's median), or for sleep what a good night needs. */
  usual: number;
  score: number;
}
export interface Readiness {
  score: number;
  grade: "high" | "ok" | "low";
  parts: ReadinessPart[];
}
/** Below this, rest counts: the day's workout beans come for resting too. */
export const REST_BELOW = 40;
const WEIGHT = { hrv: 0.35, rhr: 0.25, sleep: 0.25, breath: 0.15 } as const;

/**
 * This morning's readiness from the last settled night (`history`'s last worn row): HRV against the month before it
 * (±20% spans the scale), resting heart rate against the same (5 bpm above usual is the floor), and sleep against
 * what a good night needs. Parts without data drop out; HRV and heart rate need five nights to compare with.
 */
export function readiness(history: DailyHealth[]): Readiness | undefined {
  const worn = history.filter((d) => d.worn);
  const last = worn[worn.length - 1];
  if (!last) return undefined;
  const before = worn.filter((d) => d.date < last.date && d.date >= addDays(last.date, -30));
  const parts: ReadinessPart[] = [];
  const hrvUsual = median(before.flatMap((d) => (typeof d.nightHrvMs === "number" ? [d.nightHrvMs] : [])));
  if (typeof last.nightHrvMs === "number" && hrvUsual && before.filter((d) => typeof d.nightHrvMs === "number").length >= 5) {
    parts.push({ key: "hrv", value: last.nightHrvMs, usual: Math.round(hrvUsual), score: clamp(50 + (last.nightHrvMs / hrvUsual - 1) * 250) });
  }
  const rhrUsual = median(before.flatMap((d) => (typeof d.restingHr === "number" ? [d.restingHr] : [])));
  if (typeof last.restingHr === "number" && rhrUsual && before.filter((d) => typeof d.restingHr === "number").length >= 5) {
    parts.push({ key: "rhr", value: last.restingHr, usual: Math.round(rhrUsual), score: clamp(50 - (last.restingHr - rhrUsual) * 10) });
  }
  // Breathing faster than usual in sleep is an early sign of strain or a cold: +2 a minute is the floor.
  const breathUsual = median(before.flatMap((d) => (typeof d.nightRespiratoryRate === "number" ? [d.nightRespiratoryRate] : [])));
  if (typeof last.nightRespiratoryRate === "number" && breathUsual && before.filter((d) => typeof d.nightRespiratoryRate === "number").length >= 5) {
    parts.push({ key: "breath", value: last.nightRespiratoryRate, usual: Math.round(breathUsual * 10) / 10, score: clamp(70 - (last.nightRespiratoryRate - breathUsual) * 35) });
  }
  if (typeof last.sleepMinutes === "number") {
    const need = goodNightAt(median(before.flatMap((d) => (typeof d.sleepMinutes === "number" ? [d.sleepMinutes] : []))));
    parts.push({ key: "sleep", value: last.sleepMinutes, usual: need, score: clamp((last.sleepMinutes / need) * 100) });
  }
  if (!parts.length) return undefined;
  const w = parts.reduce((a, p) => a + WEIGHT[p.key], 0);
  const score = clamp(parts.reduce((a, p) => a + p.score * WEIGHT[p.key], 0) / w);
  return { score, grade: score >= 70 ? "high" : score >= REST_BELOW ? "ok" : "low", parts };
}

/** The new best cardio fitness, if `vo2` beats `best` by VO2_STEP (the first reading only sets the mark). */
export const VO2_STEP = 0.5;
export const VO2_BEANS = 20;

/** Average sleep structure over the last seven nights with stages: deep and REM shares. */
export function sleepMix(history: DailyHealth[]): { deep: number; rem: number } | undefined {
  const v = history.filter((d) => d.worn && typeof d.deepSleepRatio === "number" && typeof d.remSleepRatio === "number").slice(-7);
  if (v.length < 3) return undefined;
  const avg = (k: "deepSleepRatio" | "remSleepRatio") => Math.round((v.reduce((a, d) => a + d[k]!, 0) / v.length) * 100) / 100;
  return { deep: avg("deepSleepRatio"), rem: avg("remSleepRatio") };
}

/** How far bedtimes wander over the last seven nights (standard deviation, minutes); needs four nights. */
export function bedtimeSpread(history: DailyHealth[]): number | undefined {
  const v = history.filter((d) => d.worn && typeof d.bedtimeMinutes === "number").slice(-7).map((d) => d.bedtimeMinutes!);
  if (v.length < 4) return undefined;
  const mean = v.reduce((a, x) => a + x, 0) / v.length;
  return Math.round(Math.sqrt(v.reduce((a, x) => a + (x - mean) ** 2, 0) / v.length));
}

export interface Load {
  /** Training load (TRIMP) when the days have it, else guide minutes. */
  unit: "trimp" | "min";
  /** Over the last seven days, and the weekly average of the 28 before. */
  week: number;
  usual: number;
  ratio: number;
  trend: "spike" | "steady" | "dip";
}

/** The last seven days' load against the four weeks before; needs two weeks of worn days in that window. */
export function trainingLoad(history: DailyHealth[], asOf: string): Load | undefined {
  const inRange = (d: DailyHealth, from: string, to: string) => d.worn && d.date > from && d.date <= to;
  const week = history.filter((d) => inRange(d, addDays(asOf, -7), asOf));
  const before = history.filter((d) => inRange(d, addDays(asOf, -35), addDays(asOf, -7)));
  if (before.length < 14) return undefined;
  // TRIMP once nearly every day in the window carries it (older rows don't); minutes otherwise, never mixed.
  const all = [...week, ...before];
  const unit = all.filter((d) => typeof d.trimp === "number").length >= all.length * 0.8 ? "trimp" : "min";
  const of = (d: DailyHealth) => (unit === "trimp" ? (d.trimp ?? 0) : guideMinutes(d));
  const w = week.reduce((a, d) => a + of(d), 0);
  const usual = (before.reduce((a, d) => a + of(d), 0) / before.length) * 7;
  if (usual < 1) return undefined;
  const ratio = w / usual;
  return { unit, week: Math.round(w), usual: Math.round(usual), ratio: Math.round(ratio * 100) / 100, trend: ratio > 1.3 ? "spike" : ratio < 0.8 ? "dip" : "steady" };
}
