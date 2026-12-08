import { addDays, daysBetween } from "@pulseling/engine";
import { msg } from "./i18n";
import type { GameState } from "./state";

/**
 * Resting (docs/design/39 §5.1): ill, or away. While it lasts the week's guideline rings don't count against the run
 * (the week is skipped, neither kept nor broken) and the weekly boss stays away. It ends by itself after REST_MAX_DAYS,
 * or when the player comes back; coming back is welcomed with REST_BACK_BEANS.
 */
export type RestWhy = "sick" | "away";
export interface Rest {
  since: string;
  why: RestWhy;
}

export const REST_MAX_DAYS = 21;
export const REST_BACK_BEANS = 10;

/** Resting on `date` (the day it started counts). */
export const restingOn = (s: Pick<GameState, "rest">, date: string) => !!s.rest && date >= s.rest.since;

/** A week (its Monday) that a rest touched: skipped by the run. */
export function restTouches(s: Pick<GameState, "rest" | "restSpans" | "today">, monday: string): boolean {
  const sunday = addDays(monday, 6);
  const spans = [...(s.restSpans ?? []), ...(s.rest ? [{ from: s.rest.since, to: s.today }] : [])];
  return spans.some((r) => r.from <= sunday && r.to >= monday);
}

/** Start resting, or come back (why = null). */
export function setRest(prev: GameState, why: RestWhy | null): GameState {
  if (why === null && !prev.rest) return prev;
  if (why !== null && prev.rest?.why === why) return prev;
  const s: GameState = structuredClone(prev);
  if (why === null) {
    endRest(s);
  } else {
    s.rest = { since: s.rest?.since ?? s.today, why };
    s.feed.unshift({ date: s.today, text: msg(why === "sick" ? "feed.rest.sick" : "feed.rest.away"), kind: "info" });
  }
  return s;
}

/** Back from a rest: the span is kept (its weeks stay skipped), beans and a line in the feed. */
export function endRest(s: GameState) {
  if (!s.rest) return;
  s.restSpans = [{ from: s.rest.since, to: s.today }, ...(s.restSpans ?? [])].slice(0, 20);
  s.rest = null;
  s.restBack = s.today;
  s.world.beans += REST_BACK_BEANS;
  s.feed.unshift({ date: s.today, text: msg("feed.rest.back", { n: REST_BACK_BEANS }), kind: "info" });
}

/** At the morning's settle: a rest that has run its course ends by itself. */
export function restDay(s: GameState) {
  if (s.rest && daysBetween(s.rest.since, s.today) >= REST_MAX_DAYS) endRest(s);
}
