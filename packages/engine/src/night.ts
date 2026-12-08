/**
 * What counts as a good night, everywhere (beans, the class's grade, the morning card, promises, fishing): seven hours,
 * or half an hour more than your own usual (never under five), so a six-hour sleeper can have one too.
 */
import type { DailyHealth } from "./types";

export const GOOD_NIGHT = 420;
const OK_NIGHT = 360;
const FLOOR = 300;
const ABOVE_USUAL = 30;

/** Median sleep of the last 28 worn nights with data, before `asOf` (none: undefined). */
export function usualSleep(history: DailyHealth[], asOf?: string): number | undefined {
  const v = history
    .filter((d) => d.worn && typeof d.sleepMinutes === "number" && (asOf === undefined || d.date < asOf))
    .slice(-28)
    .map((d) => d.sleepMinutes!)
    .sort((a, b) => a - b);
  if (v.length < 3) return undefined;
  const m = v.length >> 1;
  return v.length % 2 ? v[m]! : (v[m - 1]! + v[m]!) / 2;
}

export function goodNight(sleep: number | undefined, usual?: number): boolean {
  if (sleep === undefined) return false;
  return sleep >= GOOD_NIGHT || (usual !== undefined && sleep >= FLOOR && sleep >= usual + ABOVE_USUAL);
}

/** The sleep a good night needs, for someone with this usual: seven hours, or less for a short sleeper. */
export function goodNightAt(usual?: number): number {
  return usual === undefined ? GOOD_NIGHT : Math.min(GOOD_NIGHT, Math.max(FLOOR, usual + ABOVE_USUAL));
}

/** Good, ordinary or short: ordinary is six hours, or within half an hour under your usual. */
export function nightGrade(sleep: number, usual?: number): "good" | "ok" | "short" {
  if (goodNight(sleep, usual)) return "good";
  return sleep >= OK_NIGHT || (usual !== undefined && sleep >= FLOOR && sleep >= usual - ABOVE_USUAL) ? "ok" : "short";
}
