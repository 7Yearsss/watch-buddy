/**
 * Looking after it, and sending it out (docs/design/19, borrowed from QQ pets without the punishments): three needs
 * that drift down with real time and only change how it looks, and outings from the notice board — work for beans,
 * classes for its battle stats. Beans buy things, never growth.
 */
import { STATS, type Stat } from "@pulseling/engine";
import type { GameState } from "./state";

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
}

/** Per hour. A day and more to run down. */
export const NEED_DRIFT = { full: 4, clean: 3, mood: 3 } as const;
export const FOOD_FULL = 25;
export const PET_MOOD = 8;
export const PET_EVERY_MS = 10 * 60_000;
export const CATCH_MOOD = 20;
/** Below this mood it won't go out. */
export const MOOD_TO_GO = 20;

export const JOBS: { id: Job; rate: number; needs: Partial<Record<Course, number>> }[] = [
  { id: "courier", rate: 2, needs: {} },
  { id: "shop", rate: 3, needs: { defense: 2 } },
  { id: "porter", rate: 4, needs: { attack: 3 } },
  { id: "guide", rate: 5, needs: { speed: 4, hp: 2 } },
];
export const WORK_HOURS = [1, 4, 8];
export const COURSE_HOURS = 4;
export const COURSE_GAIN = { A: 6, B: 4, C: 2 } as const;
const HOUR = 3_600_000;

export const workCost = (hours: number) => ({ full: 8 + 5 * hours, mood: 5 + 2 * hours });
export const COURSE_COST = { full: 15, mood: 10 };

export const freshNeeds = (now: number): Needs => ({ full: 80, clean: 80, mood: 80, at: now, petted: 0 });

const clamp = (v: number) => Math.max(0, Math.min(100, v));

/** The needs as they are at `now`. */
export function needsAt(n: Needs, now: number): Needs {
  const h = Math.max(0, now - n.at) / HOUR;
  return {
    full: clamp(n.full - NEED_DRIFT.full * h),
    clean: clamp(n.clean - NEED_DRIFT.clean * h),
    mood: clamp(n.mood - NEED_DRIFT.mood * h),
    at: Math.max(n.at, now),
    petted: n.petted,
  };
}

/** Changes the needs as of `now` (rounded, so the save stays small). */
export function bump(s: GameState, now: number, d: Partial<Record<"full" | "clean" | "mood", number>>) {
  const n = needsAt(s.world.needs ?? freshNeeds(now), now);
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

/** A class was already started today (one a day). */
export const studiedToday = (s: GameState) => s.world.studied === s.today;

/** Last night's sleep → the class's grade. No night on the watch counts as an ordinary one (B), like growth. */
export function gradeFor(s: GameState): "A" | "B" | "C" {
  const last = s.history.filter((d) => d.date < s.today).at(-1);
  const m = last?.sleepMinutes;
  if (m === undefined || m === null) return "B";
  return m >= 420 ? "A" : m >= 360 ? "B" : "C";
}

export class OutingRefusal extends Error {
  constructor(readonly code: string) {
    super(code);
  }
}

/** Out on the board's say-so: checks it's fed and happy enough, and the job or class is open. */
export function goOut(s: GameState, now: number, kind: "work" | "study", id: string, hours: number, todaySteps: number) {
  if (s.world.outing) throw new OutingRefusal("already_out");
  const n = needsAt(s.world.needs ?? freshNeeds(now), now);
  let cost: { full: number; mood: number };
  if (kind === "work") {
    if (!JOBS.some((j) => j.id === id)) throw new OutingRefusal("unknown_job");
    if (!jobOpen(s, id as Job)) throw new OutingRefusal("job_locked");
    if (!WORK_HOURS.includes(hours)) throw new OutingRefusal("bad_hours");
    cost = workCost(hours);
  } else {
    if (!(STATS as readonly string[]).includes(id)) throw new OutingRefusal("unknown_course");
    if (studiedToday(s)) throw new OutingRefusal("studied_today");
    hours = COURSE_HOURS;
    cost = COURSE_COST;
    s.world.studied = s.today;
  }
  if (n.full < cost.full) throw new OutingRefusal("hungry");
  if (n.mood < MOOD_TO_GO) throw new OutingRefusal("sad");
  bump(s, now, { full: -cost.full, mood: -cost.mood });
  s.world.outing = { kind, id, hours, start: now, end: now + hours * HOUR, day: s.today, stepsAt: Math.max(0, Math.round(todaySteps)) };
}

/**
 * Home: back at its time (claim), or called back early (recall). Work pays its rate for each whole hour out, and
 * overtime for the walking you did meanwhile (only when it came home on its own); a class raises its stat by grade.
 */
export function comeHome(s: GameState, now: number, todaySteps: number, early: boolean) {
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
    const hours = recalled ? Math.floor((now - o.start) / HOUR) : o.hours;
    beans = job.rate * hours;
    if (!recalled) {
      // Steps since it left: the same day's count went up by them; past midnight, today's count is all new.
      const walked = o.day === s.today ? Math.max(0, todaySteps - o.stepsAt) : Math.max(0, todaySteps);
      beans += Math.min(2 * o.hours, Math.floor(walked / 1000));
    }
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
  s.world.outing = null;
  s.world.back = { kind: o.kind, id: o.id, at: now, beans, grade, gain, recalled };
}

/** A stroke: counts once in ten minutes. */
export function stroke(s: GameState, now: number) {
  const n = s.world.needs ?? freshNeeds(now);
  if (now - n.petted < PET_EVERY_MS) return;
  bump(s, now, { mood: PET_MOOD });
  s.world.needs!.petted = now;
}
