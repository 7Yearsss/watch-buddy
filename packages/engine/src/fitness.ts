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
  /** Your usual range: 25th–75th percentile of the month before (null under seven readings). For sleep, of your nights. */
  band: [number, number] | null;
  /** The last seven worn nights' readings, oldest first, last night last (nights without one left out). */
  week: number[];
}
export interface Readiness {
  score: number;
  grade: "high" | "ok" | "low";
  parts: ReadinessPart[];
  /** The night it reads, and that night's deep and REM shares of sleep when the watch staged it. */
  date: string;
  deep: number | null;
  rem: number | null;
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
  const of = (k: "nightHrvMs" | "restingHr" | "nightRespiratoryRate" | "sleepMinutes") => (d: DailyHealth) => (typeof d[k] === "number" ? [d[k]!] : []);
  const band = (v: number[], dp = 0): [number, number] | null => {
    if (v.length < 7) return null;
    const s = [...v].sort((a, b) => a - b);
    const r = (x: number) => Math.round(x * 10 ** dp) / 10 ** dp;
    return [r(quantile(s, 0.25)), r(quantile(s, 0.75))];
  };
  const week = (k: Parameters<typeof of>[0]) => worn.slice(-7).flatMap(of(k));
  const extra = (k: Parameters<typeof of>[0], dp = 0) => ({ band: band(before.flatMap(of(k)), dp), week: week(k) });
  const hrvUsual = median(before.flatMap((d) => (typeof d.nightHrvMs === "number" ? [d.nightHrvMs] : [])));
  if (typeof last.nightHrvMs === "number" && hrvUsual && before.filter((d) => typeof d.nightHrvMs === "number").length >= 5) {
    parts.push({ key: "hrv", value: last.nightHrvMs, usual: Math.round(hrvUsual), score: clamp(50 + (last.nightHrvMs / hrvUsual - 1) * 250), ...extra("nightHrvMs") });
  }
  const rhrUsual = median(before.flatMap((d) => (typeof d.restingHr === "number" ? [d.restingHr] : [])));
  if (typeof last.restingHr === "number" && rhrUsual && before.filter((d) => typeof d.restingHr === "number").length >= 5) {
    parts.push({ key: "rhr", value: last.restingHr, usual: Math.round(rhrUsual), score: clamp(50 - (last.restingHr - rhrUsual) * 10), ...extra("restingHr") });
  }
  // Breathing faster than usual in sleep is an early sign of strain or a cold: +2 a minute is the floor.
  const breathUsual = median(before.flatMap((d) => (typeof d.nightRespiratoryRate === "number" ? [d.nightRespiratoryRate] : [])));
  if (typeof last.nightRespiratoryRate === "number" && breathUsual && before.filter((d) => typeof d.nightRespiratoryRate === "number").length >= 5) {
    parts.push({ key: "breath", value: last.nightRespiratoryRate, usual: Math.round(breathUsual * 10) / 10, score: clamp(70 - (last.nightRespiratoryRate - breathUsual) * 35), ...extra("nightRespiratoryRate", 1) });
  }
  if (typeof last.sleepMinutes === "number") {
    const need = goodNightAt(median(before.flatMap((d) => (typeof d.sleepMinutes === "number" ? [d.sleepMinutes] : []))));
    parts.push({ key: "sleep", value: last.sleepMinutes, usual: need, score: clamp((last.sleepMinutes / need) * 100), ...extra("sleepMinutes") });
  }
  if (!parts.length) return undefined;
  const w = parts.reduce((a, p) => a + WEIGHT[p.key], 0);
  const score = clamp(parts.reduce((a, p) => a + p.score * WEIGHT[p.key], 0) / w);
  return {
    score,
    grade: score >= 70 ? "high" : score >= REST_BELOW ? "ok" : "low",
    parts,
    date: last.date,
    deep: last.deepSleepRatio ?? null,
    rem: last.remSleepRatio ?? null,
  };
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

// ── Batch 1 (docs/design/39): today's training stimulus, the form line, the usual range ──────────────────────────

/** Without heart-rate load a minute toward the guideline counts as this much (moderate effort, roughly). */
export const STIM_PER_MIN = 3;
/** A new user's lines in minutes (×STIM_PER_MIN): effective, enough, over. */
const STIM_DEFAULT = [20, 45, 90] as const;
/** Readiness scales today's lines: a good morning can take more, a low one says rest is today's training. */
export const STIM_FACTOR = { high: 1.15, ok: 1, low: 0.6 } as const;

export interface Stimulus {
  unit: "trimp" | "min";
  /** Today's three lines, in load (TRIMP, or guide minutes × STIM_PER_MIN). */
  effective: number;
  enough: number;
  over: number;
  factor: number;
  /** No heart-rate load or too little history: the lines are a guess ("≈"). */
  estimate: boolean;
}

/** One day's load in a unit: TRIMP, or guide minutes × STIM_PER_MIN. */
export const stimulusOf = (d: Pick<DailyHealth, "trimp" | "highIntensityMinutes" | "highHrZoneMinutes">, unit: "trimp" | "min") =>
  unit === "trimp" ? (d.trimp ?? 0) : guideMinutes(d) * STIM_PER_MIN;

/**
 * Today's lines from the settled days before `asOf` (docs/design/39 §1.1). Fitness (CTL, 42-day average) and fatigue
 * (ATL, 7-day) from daily load; "effective" keeps fitness (half of it a day, at least 15), "enough" and "over" are the
 * loads that would put tomorrow's form (CTL − ATL) at −10 and −30. Readiness scales all three.
 */
export function stimulusLines(history: DailyHealth[], asOf: string, grade?: "high" | "ok" | "low"): Stimulus {
  const days = history.filter((d) => d.date < asOf && d.date >= addDays(asOf, -42));
  const recent = days.filter((d) => d.worn && d.date >= addDays(asOf, -28));
  const unit = recent.length > 0 && recent.filter((d) => typeof d.trimp === "number").length >= recent.length * 0.8 ? "trimp" : "min";
  const factor = grade ? STIM_FACTOR[grade] : 1;
  const r = (x: number) => Math.round(x);
  if (recent.length < 14) {
    const [e, n, o] = STIM_DEFAULT.map((m) => m * STIM_PER_MIN * factor);
    return { unit, effective: r(Math.max(15, e!)), enough: r(n!), over: r(o!), factor, estimate: true };
  }
  const byDate = new Map(days.map((d) => [d.date, d]));
  // Seed with the month's mean so the averages don't start from zero.
  const seed = recent.reduce((a, d) => a + stimulusOf(d, unit), 0) / recent.length;
  let ctl = seed;
  let atl = seed;
  for (let i = 42; i >= 1; i--) {
    const d = byDate.get(addDays(asOf, -i));
    const x = d?.worn ? stimulusOf(d, unit) : 0;
    ctl += (x - ctl) / 42;
    atl += (x - atl) / 7;
  }
  const c = ctl * (41 / 42) - atl * (6 / 7);
  const at = (k: number) => Math.max(0, (k + c) / (5 / 42));
  const effective = Math.max(15, ctl * 0.5) * factor;
  const enough = Math.max(effective + 15, at(10) * factor);
  const over = Math.max(enough * 1.5, at(30) * factor);
  return { unit, effective: r(effective), enough: r(enough), over: r(over), factor, estimate: unit === "min" };
}

/** Where a load sits against the lines. */
export const stimulusZone = (load: number, s: Pick<Stimulus, "effective" | "enough" | "over">) =>
  load >= s.over ? "over" : load >= s.enough ? "enough" : load >= s.effective ? "effective" : "warm";

/**
 * Last night turned yesterday's training into strength (§1.1, supercompensation): "full" when the load reached
 * enough (or effective with a good night), "half" when it reached effective but the night was short. `history`
 * ends with yesterday's row, whose night is the one after it.
 */
export function grewFrom(history: DailyHealth[], usualSleepMin?: number): { date: string; level: "full" | "half" } | null {
  const y = history[history.length - 1];
  if (!y?.worn) return null;
  const before = history.slice(0, -1);
  const lines = stimulusLines(before, y.date, readiness(before)?.grade);
  const zone = stimulusZone(stimulusOf(y, lines.unit), lines);
  if (zone === "warm") return null;
  const good = goodNight(y.sleepMinutes, usualSleepMin);
  return { date: y.date, level: good ? "full" : "half" };
}

export interface FormDay {
  date: string;
  /** The 7-day daily average of load ending that day, and the band (28 days before × [0.8, 1.3]). */
  value: number;
  low: number;
  high: number;
  /** The day's biggest workout, for the stamp. */
  kind?: "cardio" | "strength" | "interval" | "walk" | "other";
}

/** The form line for the 30 days before `asOf` (§1.2); `need` is how many more days before it can be drawn. */
export function formLine(history: DailyHealth[], asOf: string): { unit: "trimp" | "min"; days: FormDay[]; need: number } {
  const settled = history.filter((d) => d.date < asOf);
  const worn = settled.filter((d) => d.worn);
  const need = Math.max(0, 28 - worn.length);
  const recent = worn.filter((d) => d.date >= addDays(asOf, -35));
  const unit = recent.length > 0 && recent.filter((d) => typeof d.trimp === "number").length >= recent.length * 0.8 ? "trimp" : "min";
  if (need > 0) return { unit, days: [], need };
  const byDate = new Map(settled.map((d) => [d.date, d]));
  // Daily loads from 65 days back to yesterday, oldest first: enough for 30 days × (7-day value, 28-day band before it).
  const span = 30 + 35;
  const dates = Array.from({ length: span }, (_, i) => addDays(asOf, i - span));
  const loads = dates.map((date) => {
    const d = byDate.get(date);
    return d?.worn ? (unit === "trimp" ? (d.trimp ?? 0) : guideMinutes(d)) : 0;
  });
  const avg = (end: number, n: number) => {
    let t = 0;
    for (let i = end - n + 1; i <= end; i++) t += loads[i] ?? 0;
    return t / n;
  };
  const days: FormDay[] = [];
  for (let i = span - 30; i < span; i++) {
    const date = dates[i]!;
    const base = avg(i - 7, 28);
    const ws = byDate.get(date)?.workouts ?? [];
    const top = [...ws].sort((a, b) => (b.trimp ?? b.minutes) - (a.trimp ?? a.minutes))[0];
    days.push({ date, value: Math.round(avg(i, 7)), low: Math.round(base * 0.8), high: Math.round(base * 1.3), ...(top ? { kind: top.kind } : {}) });
  }
  return { unit, days, need: 0 };
}

const quantile = (sorted: number[], q: number) => {
  const p = (sorted.length - 1) * q;
  const lo = Math.floor(p);
  return sorted[lo]! + (sorted[Math.min(lo + 1, sorted.length - 1)]! - sorted[lo]!) * (p - lo);
};

/** Your usual range (25th–75th percentile over the last 28 worn days, §1.4); null with fewer than seven. */
export function usualRange(history: DailyHealth[], asOf: string) {
  const days = history.filter((d) => d.worn && d.date < asOf && d.date >= addDays(asOf, -28));
  const range = (v: number[]): [number, number] | null => {
    if (v.length < 7) return null;
    const s = [...v].sort((a, b) => a - b);
    return [Math.round(quantile(s, 0.25)), Math.round(quantile(s, 0.75))];
  };
  return {
    steps: range(days.map((d) => d.steps ?? 0)),
    sleepMinutes: range(days.flatMap((d) => (typeof d.sleepMinutes === "number" ? [d.sleepMinutes] : []))),
    moveMinutes: range(days.map((d) => (d.cardioMinutes ?? 0) + (d.strengthMinutes ?? 0))),
  };
}

/** The day helped at least one of the week's rings (docs/design/39 §2.1, the week's seven dots); an easy day (§5.4) counts. */
export const dayCounts = (d: DailyHealth, usualSleepMin?: number) =>
  d.worn && (d.easyDay === true || guideMinutes(d) >= 10 || (d.strengthMinutes ?? 0) >= GUIDE.strengthAt || (d.steps ?? 0) >= GUIDE.stepsAt || goodNight(d.sleepMinutes, usualSleepMin));

/**
 * Days lit that keep a week in the run (docs/design/39 §2.1, revised 2026-12-18). The run used to need all four rings,
 * which the persona sim put at ~0% of weeks (WHO's aerobic plus strength alone is met by about a quarter of adults), so
 * the run, its milestones and the freeze were out of reach for nearly everyone. Showing up on three days keeps a week;
 * closing all four rings stays the week's honour and its beans. Weekly runs with a low bar are the norm (Strava, Peloton).
 */
export const KEEP_DAYS = 3;

/** The week is kept: at least KEEP_DAYS of its days helped a ring. */
export const weekKept = (days: DailyHealth[], usualSleepMin?: number) =>
  days.filter((d) => dayCounts(d, usualSleepMin)).length >= KEEP_DAYS;

/** Body weather (docs/design/39 §5.2): which of last night's signals sit well off your own last four weeks. */
export const WEATHER = { z: 1.5, minHr: 3, minHrvShare: 0.1, minResp: 1, minReadings: 10 };
export type WeatherSignal = "hr" | "hrv" | "resp";
export interface BodyWeather {
  /** 0 clear, 1 mist, 2 drizzle, 3 blanket. */
  level: 0 | 1 | 2 | 3;
  signals: { id: WeatherSignal; delta: number }[];
  date: string;
}

export function bodyWeather(history: DailyHealth[], asOf: string): BodyWeather | null {
  const night = history.find((d) => d.date === addDays(asOf, -1));
  if (!night) return null;
  const before = history.filter((d) => d.date < night.date && d.date >= addDays(night.date, -28));
  const check = (pick: (d: DailyHealth) => number | undefined, up: boolean, min: (mean: number) => number) => {
    const v = pick(night);
    const xs = before.map(pick).filter((x): x is number => typeof x === "number" && x > 0);
    if (typeof v !== "number" || v <= 0 || xs.length < WEATHER.minReadings) return { known: false, off: 0 };
    const mean = xs.reduce((a, b) => a + b, 0) / xs.length;
    const sd = Math.sqrt(xs.reduce((a, b) => a + (b - mean) ** 2, 0) / xs.length);
    const delta = v - mean;
    const far = up ? delta >= Math.max(WEATHER.z * sd, min(mean)) : -delta >= Math.max(WEATHER.z * sd, min(mean));
    return { known: true, off: far ? delta : 0 };
  };
  const hr = check((d) => d.restingHr, true, () => WEATHER.minHr);
  const hrv = check((d) => d.nightHrvMs, false, (m) => m * WEATHER.minHrvShare);
  const resp = check((d) => d.nightRespiratoryRate, true, () => WEATHER.minResp);
  if (!hr.known && !hrv.known && !resp.known) return null;
  const signals: BodyWeather["signals"] = [];
  if (hr.off) signals.push({ id: "hr", delta: Math.round(hr.off) });
  if (hrv.off) signals.push({ id: "hrv", delta: Math.round(hrv.off) });
  if (resp.off) signals.push({ id: "resp", delta: Math.round(resp.off * 10) / 10 });
  return { level: signals.length as BodyWeather["level"], signals, date: night.date };
}

/** After yesterday's training (docs/design/39 §5.3): a plaster after 20+ minutes of strength, the hot spring after a
 * day over the line. */
export const PLASTER_AT = 20;
export function afterTraining(history: DailyHealth[], asOf: string, grade?: "high" | "ok" | "low") {
  const y = history.find((d) => d.date === addDays(asOf, -1));
  if (!y || !y.worn) return { plaster: false, spring: false };
  const lines = stimulusLines(history, asOf, grade);
  return { plaster: (y.strengthMinutes ?? 0) >= PLASTER_AT, spring: stimulusOf(y, lines.unit) >= lines.over };
}
