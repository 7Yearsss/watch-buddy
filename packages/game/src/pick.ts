/**
 * Where it goes today (docs/design/48 §0): one suggestion a day from what the rules already know, so the main decision
 * comes with a reason. Only a suggestion: the board still offers everything, and doing nothing loses nothing.
 */
import { STATS } from "@pulseling/engine";
import { COURSE_COST, COURSE_GAIN, coursesTaken, gradeFor, JOBS, jobOpen, needDrift, needsAt, studiedToday, WORK_BASE, WORK_MAX, workCost, workedToday, type Course, type Job } from "./outing";
import type { GameState } from "./state";

export interface Pick {
  kind: "study" | "work" | "home";
  /** The course or job; null at home. */
  id: string | null;
  /** For work. */
  hours: number | null;
  /** slept_well: an A class today; next_job: a class that opens a better job; earn: the best job open; low: too
   * hungry or glum to go out; done: both done today. */
  why: "slept_well" | "next_job" | "earn" | "low" | "done";
}

/** Below this, it stays in to eat and be fussed over first. */
const LOW = 30;

/** The course that gets it nearest to the next job it can't do yet (or its least-taken one). */
function nextCourse(s: GameState): { course: Course; opens: boolean } {
  const taken = coursesTaken(s);
  for (const j of JOBS) {
    if (jobOpen(s, j.id)) continue;
    const short = Object.entries(j.needs).find(([c, n]) => taken[c as Course] < n!);
    if (short) return { course: short[0] as Course, opens: true };
  }
  return { course: [...STATS].sort((a, b) => taken[a] - taken[b])[0]!, opens: false };
}

const bestJob = (s: GameState): Job => [...JOBS].reverse().find((j) => jobOpen(s, j.id))!.id;

/** Today's suggestion; null while it's out or away on a trip. */
export function todayPick(s: GameState, now: number): Pick | null {
  const w = s.world;
  if (w.outing || w.trip) return null;
  const n = w.needs ? needsAt(w.needs, now, needDrift(s)) : null;
  if (n && (n.full < LOW || n.mood < LOW)) return { kind: "home", id: null, hours: null, why: "low" };
  const studied = studiedToday(s);
  const worked = workedToday(s);
  const grade = gradeFor(s);
  if (!studied && grade === "A") return { kind: "study", id: nextCourse(s).course, hours: null, why: "slept_well" };
  if (!studied && grade === "B" && nextCourse(s).opens) return { kind: "study", id: nextCourse(s).course, hours: null, why: "next_job" };
  if (!worked) return { kind: "work", id: bestJob(s), hours: 4, why: "earn" };
  if (!studied) return { kind: "study", id: nextCourse(s).course, hours: null, why: "next_job" };
  return { kind: "home", id: null, hours: null, why: "done" };
}

/** One side of the day's choice (docs/design/56 §3), with what it gets and what it costs, from the same rules. */
export interface Choice {
  kind: "study" | "work";
  id: string;
  hours: number;
  /** Study: points on the course's stat at today's grade. Work: beans for each thousand steps you walk while it's out. */
  gain: number;
  /** Study: today's grade (last night's sleep). */
  grade: "A" | "B" | "C" | null;
  /** Work: what a shift pays at least and at most. */
  beans: { min: number; max: number } | null;
  /** Study: the next job this class leads to, and how many classes are still short after it (0: it opens). */
  opens: { job: Job; left: number } | null;
  /** How hungry and glum it comes home. */
  cost: { full: number; mood: number };
  /** The rules' own pick between the two. */
  suggested: boolean;
}

/** Today's two ways to spend the day, side by side, with what each gets (docs/design/56 §3): null while it's out or
 * away, too low to go, or when one of the two is already done (the board still offers it). */
export function todayChoices(s: GameState, now: number): Choice[] | null {
  const pick = todayPick(s, now);
  if (!pick || pick.kind === "home" || studiedToday(s) || workedToday(s)) return null;
  const grade = gradeFor(s);
  const next = nextCourse(s);
  const taken = coursesTaken(s);
  const target = next.opens ? JOBS.find((j) => !jobOpen(s, j.id) && Object.entries(j.needs).some(([c, n]) => c === next.course && taken[c as Course] < n!)) : undefined;
  const left = target ? Object.entries(target.needs).reduce((a, [c, n]) => a + Math.max(0, n! - taken[c as Course] - (c === next.course ? 1 : 0)), 0) : 0;
  const job = JOBS.find((j) => j.id === bestJob(s))!;
  return [
    { kind: "study", id: next.course, hours: 4, gain: COURSE_GAIN[grade], grade, beans: null, opens: target ? { job: target.id, left } : null, cost: { ...COURSE_COST }, suggested: pick.kind === "study" },
    { kind: "work", id: job.id, hours: 4, gain: job.rate, grade: null, beans: { min: WORK_BASE, max: WORK_MAX }, opens: null, cost: workCost(4), suggested: pick.kind === "work" },
  ];
}
