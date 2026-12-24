/**
 * Looking after it, and sending it out (docs/design/19, borrowed from QQ pets without the punishments): three needs
 * that drift down with real time and only change how it looks, and outings from the notice board — work for beans,
 * classes for its battle stats. Beans buy things, never growth.
 */
import { nightGrade, STATS, usualSleep, type Stat } from "@pulseling/engine";
import type { GameState } from "./state";
import { CARE_SLOW, roomCare, STARTER_ROOM } from "./room";

export interface Needs {
  /** 0–100 each, as they were at `at` (ms since the epoch); they drift down from there. */
  full: number;
  clean: number;
  mood: number;
  at: number;
  /** When it was last stroked (ms), so a stroke counts once in ten minutes. */
  petted: number;
}

export type Job = "courier" | "shop" | "porter" | "guide";
export type Course = Stat;

export interface Outing {
  kind: "work" | "study";
  /** A job or a course. */
  id: string;
  hours: number;
  start: number;
  end: number;
  /** The day it went out and today's steps then, for the overtime. */
  day: string;
  stepsAt: number;
  /** A food from the pocket packed for the way: it won't get hungry out there, and it looks around more. */
  lunch?: string | null;
  /** Set out in good spirits (caredFor): twice as likely to bring something back. */
  cared?: boolean;
}

/** What the last outing brought back, for the phone to unpack when it's home. */
export interface Return {
  kind: "work" | "study";
  id: string;
  at: number;
  beans: number;
  grade: "A" | "B" | "C" | null;
  gain: number;
  recalled: boolean;
  /** Something small it picked up on the way (it's in the pocket already). */
  found?: string | null;
}

/** Per hour. Two days and more to run down: it's a mood, not a chore. */
export const NEED_DRIFT = { full: 2, clean: 1.5, mood: 1.5 } as const;
export const FOOD_FULL = 25;
export const PET_MOOD = 8;
export const PET_EVERY_MS = 10 * 60_000;
export const CATCH_MOOD = 20;
/** What it may pick up on the way home (the last is rare). */
export const FINDS = ["seed", "clover", "shell", "acorn", "star"];
/** How often it brings something home, with a packed lunch and without. */
export const FIND_CHANCE = { lunch: 1, cared: 0.6, none: 0.3 } as const;
/** Fed, clean and happy, each at least this, when it sets out: it's in good spirits and looks around more. */
export const CARED_AT = 60;
export const caredFor = (n: Pick<Needs, "full" | "clean" | "mood">) => n.full >= CARED_AT && n.clean >= CARED_AT && n.mood >= CARED_AT;

/** `rate`: beans for each thousand steps you walk while it's out. Work pays for walking, not for waiting: beans
 * are meant to say how the week moved, so a shift left to run on its own brings home only `WORK_BASE`. */
export const JOBS: { id: Job; rate: number; needs: Partial<Record<Course, number>> }[] = [
  { id: "courier", rate: 1, needs: {} },
  { id: "shop", rate: 2, needs: { defense: 2 } },
  { id: "porter", rate: 2, needs: { attack: 3 } },
  { id: "guide", rate: 3, needs: { speed: 4, hp: 2 } },
];
/** For coming home at its time. */
export const WORK_BASE = 4;
/** The most one shift pays (with the base). */
export const WORK_MAX = 15;
export const WORK_HOURS = [1, 4, 8];
export const COURSE_HOURS = 4;
export const COURSE_GAIN = { A: 6, B: 4, C: 2 } as const;
const HOUR = 3_600_000;

export const workCost = (hours: number) => ({ full: 8 + 5 * hours, mood: 5 + 2 * hours });
export const COURSE_COST = { full: 15, mood: 10 };

export const freshNeeds = (now: number): Needs => ({ full: 80, clean: 80, mood: 80, at: now, petted: 0 });

function hash(str: string): number {
  let h = 2166136261;
  for (let i = 0; i < str.length; i++) h = Math.imul(h ^ str.charCodeAt(i), 16777619);
  return h >>> 0;
}

const clamp = (v: number) => Math.max(0, Math.min(100, v));

/** How much each need drops an hour in this world: the room's furniture slows some (docs/design/28, board ㉔). */
export function needDrift(s: GameState): { full: number; clean: number; mood: number } {
  const care = roomCare(s.world.room && s.world.furniture ? s.world.room : STARTER_ROOM); // as roomOf
  const slow = (k: "full" | "clean" | "mood") => Math.round(NEED_DRIFT[k] * (1 - CARE_SLOW * care[k].length) * 1000) / 1000;
  return { full: slow("full"), clean: slow("clean"), mood: slow("mood") };
}

/** The needs as they are at `now`, dropping at `drift` an hour (the room's, `needDrift`). */
export function needsAt(n: Needs, now: number, drift: { full: number; clean: number; mood: number } = NEED_DRIFT): Needs {
  const h = Math.max(0, now - n.at) / HOUR;
  return {
    full: clamp(n.full - drift.full * h),
    clean: clamp(n.clean - drift.clean * h),
    mood: clamp(n.mood - drift.mood * h),
    at: Math.max(n.at, now),
    petted: n.petted,
  };
}

/** Changes the needs as of `now` (rounded, so the save stays small). */
export function bump(s: GameState, now: number, d: Partial<Record<"full" | "clean" | "mood", number>>) {
  const n = needsAt(s.world.needs ?? freshNeeds(now), now, needDrift(s));
  s.world.needs = {
    full: Math.round(clamp(n.full + (d.full ?? 0))),
    clean: Math.round(clamp(n.clean + (d.clean ?? 0))),
    mood: Math.round(clamp(n.mood + (d.mood ?? 0))),
    at: now,
    petted: n.petted,
  };
}

export const coursesTaken = (s: GameState): Record<Course, number> =>
  Object.fromEntries(STATS.map((c) => [c, s.world.courses?.[c] ?? 0])) as Record<Course, number>;

export const jobOpen = (s: GameState, job: Job) => {
  const taken = coursesTaken(s);
  const j = JOBS.find((x) => x.id === job);
  return !!j && Object.entries(j.needs).every(([c, n]) => taken[c as Course] >= n!);
};

/** A shift was already started today (one a day, like a class; calling it back doesn't give it back). */
export const workedToday = (s: GameState) => s.world.worked === s.today;

/** A class was already started today (one a day). */
export const studiedToday = (s: GameState) => s.world.studied === s.today;

/** Last night's sleep → the class's grade. No night on the watch counts as an ordinary one (B), like growth. */
export function gradeFor(s: GameState): "A" | "B" | "C" {
  const last = s.history.filter((d) => d.date < s.today).at(-1);
  const m = last?.sleepMinutes;
  if (m === undefined || m === null) return "B";
  return { good: "A", ok: "B", short: "C" }[nightGrade(m, usualSleep(s.history, last!.date))] as "A" | "B" | "C";
}

export class OutingRefusal extends Error {
  constructor(readonly code: string) {
    super(code);
  }
}

/** Out on the board's say-so. It always goes (never refuses for being hungry or sad); a packed lunch spares its
 * tummy and it comes home with something. The lunch is taken from the pocket by the caller. */
export function goOut(s: GameState, now: number, kind: "work" | "study", id: string, hours: number, todaySteps: number, lunch: string | null = null) {
  if (s.world.outing) throw new OutingRefusal("already_out");
  const n = needsAt(s.world.needs ?? freshNeeds(now), now, needDrift(s));
  let cost: { full: number; mood: number };
  if (kind === "work") {
    if (!JOBS.some((j) => j.id === id)) throw new OutingRefusal("unknown_job");
    if (!jobOpen(s, id as Job)) throw new OutingRefusal("job_locked");
    if (!WORK_HOURS.includes(hours)) throw new OutingRefusal("bad_hours");
    if (workedToday(s)) throw new OutingRefusal("worked_today");
    cost = workCost(hours);
    s.world.worked = s.today;
  } else {
    if (!(STATS as readonly string[]).includes(id)) throw new OutingRefusal("unknown_course");
    if (studiedToday(s)) throw new OutingRefusal("studied_today");
    hours = COURSE_HOURS;
    cost = COURSE_COST;
    s.world.studied = s.today;
  }
  const cared = caredFor(n);
  bump(s, now, { full: lunch ? 0 : -cost.full, mood: -cost.mood });
  s.world.outing = { kind, id, hours, start: now, end: now + hours * HOUR, day: s.today, stepsAt: Math.max(0, Math.round(todaySteps)), lunch, cared };
}

/**
 * Home: back at its time (claim), or called back early (recall). Work pays its rate for each whole hour out, and
 * overtime for the walking you did meanwhile (only when it came home on its own); a class raises its stat by grade.
 */
export function comeHome(s: GameState, now: number, todaySteps: number, early: boolean, shiftSteps?: number) {
  const o = s.world.outing;
  if (!o) throw new OutingRefusal("not_out");
  const done = now >= o.end;
  if (!early && !done) throw new OutingRefusal("not_yet");
  const recalled = early && !done;
  let beans = 0;
  let grade: Return["grade"] = null;
  let gain = 0;
  if (o.kind === "work") {
    const job = JOBS.find((j) => j.id === o.id)!;
    // Steps since it left: the same day's count went up by them; past midnight, today's count is all new.
    const walked = shiftSteps ?? (o.day === s.today ? Math.max(0, todaySteps - o.stepsAt) : Math.max(0, todaySteps));
    beans = Math.min(WORK_MAX, job.rate * Math.floor(walked / 1000) + (recalled ? 0 : WORK_BASE));
    s.world.beans += beans;
  } else if (!recalled) {
    grade = gradeFor(s);
    gain = COURSE_GAIN[grade];
    const stat = o.id as Course;
    s.pet.statGrowth[stat] = (s.pet.statGrowth[stat] ?? 0) + gain;
    s.world.courses = { ...coursesTaken(s), [stat]: coursesTaken(s)[stat] + 1 };
  } else if (s.world.studied === o.day) {
    // called back from class: today's class can still be taken
    s.world.studied = undefined;
  }
  let found: string | null = null;
  if (!recalled) {
    const h = hash(`${s.userId}:${o.start}:find`);
    if ((h % 1000) / 1000 < (o.lunch ? FIND_CHANCE.lunch : o.cared ? FIND_CHANCE.cared : FIND_CHANCE.none)) {
      // the star is a fifth as likely as the rest
      const r = (h >>> 10) % 21;
      found = r >= 20 ? FINDS[4]! : FINDS[r % 4]!;
      s.world.pocket[found] = (s.world.pocket[found] ?? 0) + 1;
    }
  }
  s.world.outing = null;
  s.world.back = { kind: o.kind, id: o.id, at: now, beans, grade, gain, recalled, found };
}

/** A stroke: counts once in ten minutes. */
export function stroke(s: GameState, now: number) {
  const n = s.world.needs ?? freshNeeds(now);
  if (now - n.petted < PET_EVERY_MS) return;
  bump(s, now, { mood: PET_MOOD });
  s.world.needs!.petted = now;
}
