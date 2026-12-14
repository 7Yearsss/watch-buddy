/**
 * Trips (docs/design/19 "以后", docs/design/25): pick a place and the steps you walk are the pet's road. It writes home
 * from each third of the way, and on arrival brings a souvenir back. A workout speeds the road (minutes × 100 steps,
 * 60 minutes a day at most) — that's where the old "go out after a workout" lives on. No punishments: it can be called
 * home any time and keeps the postcards it already sent.
 */
import type { DailyHealth } from "@pulseling/engine";
import type { GameState } from "./state";
import { OutingRefusal } from "./outing";

export type Dest = "meadow" | "forest" | "seaside" | "mountain";

export const DESTS: { id: Dest; goal: number; souvenir: string; beans: number }[] = [
  { id: "meadow", goal: 24_000, souvenir: "clover", beans: 10 },
  { id: "forest", goal: 40_000, souvenir: "acorn", beans: 20 },
  { id: "seaside", goal: 60_000, souvenir: "shell", beans: 30 },
  { id: "mountain", goal: 100_000, souvenir: "star", beans: 50 },
];
export const STOPS = 3;
/** A workout minute counts as this many steps on the road, up to this many minutes a day. */
export const MINUTE_STEPS = 100;
export const MINUTES_CAP = 60;

export interface Trip {
  dest: Dest;
  /** The day it set out (the game's today then), and today's steps then — they came before it left. */
  from: string;
  stepsAt: number;
  startedAt: number;
  /** How many stops have written home already. */
  got: number;
}

/** The last card it sent: a stop on the way (`stop` 1…2) or the arrival (`stop` = STOPS). `at` names the card. */
export interface Mail {
  dest: Dest;
  stop: number;
  at: number;
  beans: number;
  souvenir: string | null;
  /** An arrival sometimes brings an egg that hatches on the way home: a resident of the place, befriended. */
  egg?: string | null;
}

export const destOf = (id: string) => DESTS.find((d) => d.id === id);

const dayRoad = (d: DailyHealth) =>
  Math.max(0, d.steps ?? 0) + MINUTE_STEPS * Math.min(MINUTES_CAP, Math.max(0, (d.cardioMinutes ?? 0) + (d.strengthMinutes ?? 0) + (d.intervalMinutes ?? 0)));

/** The road on settled days from the day it left (that day's steps from before it left are taken off in `roadNow`). */
export function roadSettled(s: GameState, t: Trip): number {
  return s.history.reduce((n, d) => (d.date >= t.from ? n + dayRoad(d) : n), 0);
}

const TODAY_MAX = 100_000;
/** The whole road so far: settled days, plus today's live steps, less what was already walked the day it left. */
export const roadNow = (s: GameState, t: Trip, todaySteps: number) => Math.max(0, roadSettled(s, t) + Math.max(0, Math.min(TODAY_MAX, Math.round(todaySteps))) - t.stepsAt);

/** How many stops the road so far has reached (0…STOPS). */
export function stopsReached(road: number, dest: Dest): number {
  const goal = destOf(dest)!.goal;
  return Math.max(0, Math.min(STOPS, Math.floor((road / goal) * STOPS)));
}

export function startTrip(s: GameState, now: number, dest: string, todaySteps: number) {
  if (s.world.outing) throw new OutingRefusal("already_out");
  if (s.world.trip) throw new OutingRefusal("already_travelling");
  if (!destOf(dest)) throw new OutingRefusal("unknown_dest");
  s.world.trip = { dest: dest as Dest, from: s.today, stepsAt: Math.max(0, Math.min(TODAY_MAX, Math.round(todaySteps))), startedAt: now, got: 0 };
}

/** The next card from the road, if it has gone far enough; the arrival one ends the trip with a souvenir and beans. */
export function collectMail(s: GameState, now: number, todaySteps: number) {
  const t = s.world.trip;
  if (!t) throw new OutingRefusal("not_travelling");
  if (stopsReached(roadNow(s, t, todaySteps), t.dest) <= t.got) throw new OutingRefusal("no_mail");
  const d = destOf(t.dest)!;
  const stop = t.got + 1;
  const arrived = stop >= STOPS;
  // two cards at the same millisecond would share a name
  const at = Math.max(now, (s.world.mail?.at ?? 0) + 1);
  if (arrived) {
    // Its place opens (lands.ts; saves from before: as many as trips finished, in order).
    const open = s.world.lands ?? DESTS.slice(0, Math.min(DESTS.length, s.world.trips ?? 0)).map((x) => x.id);
    s.world.lands = open.includes(t.dest) ? open : [...open, t.dest];
    s.world.pocket[d.souvenir] = (s.world.pocket[d.souvenir] ?? 0) + 1;
    s.world.beans += d.beans;
    s.world.trip = null;
    s.world.trips = (s.world.trips ?? 0) + 1;
  } else t.got = stop;
  s.world.mail = { dest: t.dest, stop, at, beans: arrived ? d.beans : 0, souvenir: arrived ? d.souvenir : null };
}

/** Called home early: the cards it already sent stay, nothing more comes. */
export function endTrip(s: GameState) {
  if (!s.world.trip) throw new OutingRefusal("not_travelling");
  s.world.trip = null;
}
