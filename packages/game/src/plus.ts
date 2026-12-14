import { dayCounts, GUIDE, guideOf, type DailyHealth } from "@pulseling/engine";
import { msg } from "./i18n";
import { FURNITURE, FURNITURE_EACH_MAX } from "./room";
import type { GameState } from "./state";
import { FREEZE_MAX } from "./streak";

/**
 * What Plus adds besides the pet's voice (docs/design/40): a month's report from the rules' numbers (the model only
 * words it), and each month's gift of a freeze and a piece of furniture.
 */

/** "2026-11" for any date in November 2026. */
export const monthOf = (date: string) => date.slice(0, 7);

/** The month before "YYYY-MM". */
export function prevMonth(month: string): string {
  const y = Number(month.slice(0, 4)), m = Number(month.slice(5, 7));
  return m === 1 ? `${y - 1}-12` : `${y}-${String(m - 1).padStart(2, "0")}`;
}

export type Ring = "minutes" | "strength" | "steps" | "nights";

export interface MonthFacts {
  month: string;
  /** Days the watch was worn. */
  worn: number;
  activeDays: number;
  /** Per worn day. */
  steps: number;
  /** Minutes per night with sleep. */
  sleep: number;
  workoutDays: number;
  goalWeeks: number;
  /** The ring met least often across the month, as a share of its target (null: too few days to tell). */
  weakest: Ring | null;
}

/** A month's numbers from the settled days (null with fewer than 7 worn days). */
export function monthFacts(s: Pick<GameState, "history" | "guideKept">, month: string): MonthFacts | null {
  const days = s.history.filter((d) => d.date.startsWith(month));
  const worn = days.filter((d) => d.worn);
  if (worn.length < 7) return null;
  const nights = worn.filter((d) => (d.sleepMinutes ?? 0) > 0);
  const g = guideOf(days);
  const weeks = days.length / 7;
  const share: [Ring, number][] = [
    ["minutes", g.minutes / (GUIDE.minutes * weeks)],
    ["strength", g.strengthDays / (GUIDE.strengthDays * weeks)],
    ["steps", g.stepDays / (GUIDE.stepDays * weeks)],
    ["nights", g.nights / (GUIDE.nights * weeks)],
  ];
  const low = share.reduce((a, b) => (b[1] < a[1] ? b : a));
  return {
    month,
    worn: worn.length,
    activeDays: worn.filter((d) => dayCounts(d)).length,
    steps: Math.round(worn.reduce((a, d) => a + (d.steps ?? 0), 0) / worn.length),
    sleep: nights.length ? Math.round(nights.reduce((a, d) => a + (d.sleepMinutes ?? 0), 0) / nights.length) : 0,
    workoutDays: worn.filter((d) => workedOut(d)).length,
    goalWeeks: (s.guideKept ?? []).filter((w) => w.startsWith(month)).length,
    weakest: low[1] >= 1 ? null : low[0],
  };
}

const workedOut = (d: DailyHealth) => (d.cardioMinutes ?? 0) + (d.highIntensityMinutes ?? 0) + (d.intervalMinutes ?? 0) >= 10 || (d.strengthMinutes ?? 0) >= GUIDE.strengthAt;

/** Each month, the first settle with Plus on gives a freeze (up to the one held) and a piece of furniture. `room` is the
 * room as it stands (the starter room for a save without one). */
export function plusMonth(s: GameState, stage: number, room: { furniture: Record<string, number>; room: { id: number; item: string; x: number; y: number }[]; next: number }) {
  if (s.trial !== "active") return;
  const month = monthOf(s.today);
  if (s.plusMonth === month) return;
  s.plusMonth = month;
  let freeze = false;
  if ((s.freezes ?? 0) < FREEZE_MAX) {
    s.freezes = (s.freezes ?? 0) + 1;
    freeze = true;
  }
  const owned = room.furniture;
  const piece = FURNITURE.filter((f) => f.stage <= stage && (owned[f.id] ?? 0) < FURNITURE_EACH_MAX).sort(
    (a, b) => (owned[a.id] ?? 0) - (owned[b.id] ?? 0) || b.price - a.price,
  )[0];
  if (piece) {
    s.world.furniture = { ...owned, [piece.id]: (owned[piece.id] ?? 0) + 1 };
    s.world.room = room.room;
    s.world.roomNext = room.next;
  }
  if (freeze || piece) s.feed.unshift({ date: s.today, text: msg(freeze && piece ? "feed.plus.both" : freeze ? "feed.plus.freeze" : "feed.plus.furniture"), kind: "info" });
}
