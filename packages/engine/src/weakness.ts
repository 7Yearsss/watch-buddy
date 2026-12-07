import { BEATS } from "./typechart";
import { ECHO_TYPES, type EchoScores, type EchoType } from "./types";
import { clamp } from "./util";

/** The week's weakness: the habit that makes this boss easier. A full gauge adds this much damage on Sunday. */
export const WEAKNESS_BONUS = 0.15;

/** The echoes that beat `boss` (dragon isn't an echo, so it never shows up here). */
export function counterEchoes(boss: EchoType): EchoType[] {
  return ECHO_TYPES.filter((t) => BEATS[t].includes(boss));
}

/** Mean daily score of one echo over `days`; a missing or unworn day counts as 0 (neither help nor harm). */
function meanScore(echo: EchoType, days: { echoes: EchoScores }[], span: number): number {
  return days.slice(-span).reduce((s, d) => s + (d.echoes[echo] ?? 0), 0) / span;
}

/**
 * Pick the week's weakness on Monday: of the two echoes that counter the boss, the one you did less of lately
 * (score is against your own usual, so it's the one with the most room). Fixed for the week. `before` = days up to Sunday.
 */
export function pickWeakness(boss: EchoType, before: { echoes: EchoScores }[]): EchoType {
  const [a, b] = counterEchoes(boss);
  if (!b) return a!;
  return meanScore(b, before, 7) < meanScore(a!, before, 7) ? b : a!;
}

/**
 * The gauge, 0–1: the 7-day mean of that echo's daily score. A score of 1 is +50% over your own usual (ratioScale 0.5),
 * so a full gauge is a week at half again your usual. Never below 0: doing less costs nothing.
 */
export function weaknessFill(echo: EchoType, week: { echoes: EchoScores }[]): number {
  return clamp(meanScore(echo, week, 7), 0, 1);
}

export const weaknessMultiplier = (fill: number): number => 1 + WEAKNESS_BONUS * clamp(fill, 0, 1);
