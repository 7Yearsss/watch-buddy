import { dayCounts, weekStart, type DailyHealth } from "@pulseling/engine";
import { msg } from "./i18n";
import { LANDMARKS, lit as landmarkLit } from "./landmarks";
import type { GameState } from "./state";

/**
 * The seasons and the year (docs/design/39 §6): a snowman built from the winter's counting days, the year's book in
 * December and January, and a lighthouse everyone lights together each week.
 */

// ---- 6.1 the winter snowman ----

/** Snowballs to each stage of the snowman, and what reaching it pays. */
export const SNOW_STAGES = [
  { at: 7, beans: 10 },
  { at: 21, beans: 20 },
  { at: 45, beans: 30 },
] as const;

/** The winter a date falls in, named by its December's year ("2026" for Dec 2026–Feb 2027), or null outside winter. */
export function winterOf(date: string): string | null {
  const y = Number(date.slice(0, 4)), m = Number(date.slice(5, 7));
  if (m === 12) return String(y);
  if (m === 1 || m === 2) return String(y - 1);
  return null;
}

/** Snowballs this winter (0 outside winter, or before the first). */
export const snowballs = (s: Pick<GameState, "snow" | "today">, date = s.today) => {
  const w = winterOf(date);
  return w && s.snow?.winter === w ? s.snow.balls : 0;
};

/** The snowman's stage for a number of snowballs: 0 none yet, 1 a snowman, 2 with a scarf, 3 with a little one. */
export const snowStage = (balls: number) => SNOW_STAGES.filter((x) => balls >= x.at).length;

/** A settled winter day that counted adds a snowball; each stage reached pays once. */
export function snowDay(s: GameState, day: DailyHealth, date: string, usualSleepMin?: number) {
  const w = winterOf(date);
  if (!w || !dayCounts(day, usualSleepMin)) return;
  if (s.snow?.winter !== w) s.snow = { winter: w, balls: 0 };
  const before = snowStage(s.snow.balls);
  s.snow.balls += 1;
  const after = snowStage(s.snow.balls);
  if (after > before) {
    const beans = SNOW_STAGES[after - 1].beans;
    s.world.beans += beans;
    s.feed.unshift({ date: s.today, text: msg(`feed.snow.${after}`, { n: beans }), kind: "info" });
  }
}

// ---- 6.2 the year's book ----

export interface YearBook {
  year: string;
  activeDays: number;
  steps: number;
  goalWeeks: number;
  caught: number;
  litDays: number;
  /** 1–12, the month with the most counting days (0 with none). */
  bestMonth: number;
}

/** Which year's book is open on `today`: this year's in December, last year's in January, none otherwise. */
export function bookYear(today: string): string | null {
  const y = Number(today.slice(0, 4)), m = Number(today.slice(5, 7));
  return m === 12 ? String(y) : m === 1 ? String(y - 1) : null;
}

export function yearBook(s: GameState, today = s.today): YearBook | null {
  const year = bookYear(today);
  if (!year) return null;
  const days = s.history.filter((d) => d.date.startsWith(year) && d.date < today);
  const counted = days.filter((d) => dayCounts(d));
  const months = Array.from({ length: 12 }, () => 0);
  for (const d of counted) months[Number(d.date.slice(5, 7)) - 1]++;
  const top = Math.max(...months);
  const built = s.world.landmarks ?? [];
  return {
    year,
    activeDays: counted.length,
    steps: Math.round(days.reduce((a, d) => a + (d.worn ? d.steps ?? 0 : 0), 0)),
    goalWeeks: (s.guideKept ?? []).filter((w) => w.startsWith(year)).length,
    caught: Object.values(s.dex).filter((e) => e.captured?.startsWith(year)).length,
    litDays: days.filter((d) => d.worn && LANDMARKS.some((l) => built.includes(l.id) && landmarkLit(l.id, d))).length,
    bestMonth: top > 0 ? months.indexOf(top) + 1 : 0,
  };
}

// ---- 6.3 the lighthouse ----

export const BEACON_MIN = 30;
export const BEACON_SHARE = 0.95;
export const BEACON_BEANS = 10;

/** This week's target, set at its first light from last week's total. */
export const beaconTarget = (lastWeek: number) => Math.max(BEACON_MIN, Math.round(lastWeek * BEACON_SHARE));

/** A settled day that counted adds this player's light to its week; returns that week if it did (for the shared count). */
export function beaconDay(s: GameState, day: DailyHealth, date: string, usualSleepMin?: number): string | null {
  if (!dayCounts(day, usualSleepMin)) return null;
  const week = weekStart(date);
  if (s.beacon?.week !== week) s.beacon = { week, mine: 0 };
  s.beacon.mine += 1;
  return week;
}

/** The week this player last lit, if it has ended by `date` (the server then asks whether it was lit). */
export const beaconToClose = (s: Pick<GameState, "beacon">, date: string) =>
  s.beacon && s.beacon.mine > 0 && s.beacon.week < weekStart(date) ? s.beacon.week : null;

/** Closes a finished week: if everyone lit the lighthouse, this player's share of it pays. */
export function beaconClose(s: GameState, lit: boolean) {
  if (!s.beacon) return;
  if (lit) {
    s.world.beans += BEACON_BEANS;
    s.feed.unshift({ date: s.today, text: msg("feed.beacon", { n: BEACON_BEANS }), kind: "info" });
  }
  s.beacon = undefined;
}
