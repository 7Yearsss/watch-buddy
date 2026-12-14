/**
 * Where it goes today (docs/design/48 §0): one suggestion a day from what the rules already know, so the main decision
 * comes with a reason. Only a suggestion: the board still offers everything, and doing nothing loses nothing.
 */
import { STATS } from "@pulseling/engine";
import { coursesTaken, gradeFor, JOBS, jobOpen, needDrift, needsAt, studiedToday, workedToday, type Course, type Job } from "./outing";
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
