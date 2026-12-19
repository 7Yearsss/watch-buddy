import { addDays, weekStart } from "@pulseling/engine";
import type { GameState } from "./state";
import { restTouches } from "./rest";

/**
 * Keeping it up (docs/design/39 §2.1–2.2): weeks in a row with KEEP_DAYS days that helped a ring (a freeze, bought in
 * the shop, keeps a missed week from breaking it), and the milestones that get a balloon on the morning they come.
 */
export const FREEZE_PRICE = 40;
export const FREEZE_MAX = 1;

/** Weeks in a row kept, counting back from the last finished week. */
export function guideStreak(s: Pick<GameState, "guideKept" | "today" | "rest" | "restSpans">): number {
  const kept = new Set(s.guideKept ?? []);
  let wk = weekStart(addDays(weekStart(s.today), -1));
  let n = 0;
  // Weeks a rest touched are stepped over: they neither add to the run nor break it (§5.1).
  for (let guard = 0; guard < 520; guard++) {
    if (kept.has(wk)) n++;
    else if (!restTouches(s, wk)) break;
    wk = addDays(wk, -7);
  }
  return n;
}

export interface Milestone {
  id: string;
  /** The number on the balloon. */
  n: number;
  /** The morning it came; "" for ones reached before milestones existed (never celebrated). */
  date: string;
}

const DAYS = [7, 30, 100, 365];
const STREAKS = [4, 12];

/** Which milestones the save has reached now, each with its number. */
function reached(s: GameState): { id: string; n: number }[] {
  const out: { id: string; n: number }[] = [];
  for (const n of DAYS) if (s.pet.activeDays >= n) out.push({ id: `day-${n}`, n });
  if ((s.guideMet ?? 0) >= 1) out.push({ id: "guide-week", n: 1 });
  const streak = guideStreak(s);
  for (const n of STREAKS) if (streak >= n) out.push({ id: `streak-${n}`, n });
  if (s.pet.stage !== "baby") out.push({ id: "juvenile", n: s.pet.activeDays });
  if (s.pet.stage === "adult") out.push({ id: "adult", n: s.pet.activeDays });
  // Each Bond level (docs/design/55): the balloon shows the level.
  for (let n = 1; n <= (s.bond?.seen ?? 0); n++) out.push({ id: `bond-${n}`, n });
  return out;
}

/** Add what's newly reached, dated this morning. */
export function checkMilestones(s: GameState) {
  const have = new Set((s.milestones ??= []).map((m) => m.id));
  for (const m of reached(s)) if (!have.has(m.id)) s.milestones.push({ ...m, date: s.today });
}

/** Old saves: everything already reached counts as seen, so nothing celebrates out of the blue. */
export function seedMilestones(s: GameState): Milestone[] {
  return reached(s).map((m) => ({ ...m, date: "" }));
}
