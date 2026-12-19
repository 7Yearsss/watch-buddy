import { WILD_ROSTER } from "@pulseling/engine";
import { PLACE_ITEMS, PLACES } from "./expedition";
import { CHALLENGE_ITEMS } from "./challenge";
import { TREASURE_ITEMS } from "./surprise";
import type { GameState } from "./state";

/**
 * Badges: milestones worked out from the save (nothing extra stored), each with progress toward it. Collecting only,
 * never battle power. The phone shows them as a grid: earned ones in colour, the rest filling a ring.
 */
export interface Badge {
  id: string;
  /** 0–1. */
  progress: number;
  /** Count so far and the goal, for the ring's label. */
  have: number;
  need: number;
  /** A secret one: a question mark until it's earned (docs/design/12, 隐藏成就). */
  hidden?: boolean;
}

const has = (s: GameState, id: string) => (s.collection[id] ?? 0) > 0;

export function badges(s: GameState): Badge[] {
  const out: Badge[] = [];
  const add = (id: string, have: number, need: number) => out.push({ id, have: Math.min(have, need), need, progress: Math.min(1, have / need) });

  // Each expedition place: all three keepsakes.
  for (const place of PLACES) add(`place.${place}`, PLACE_ITEMS[place].filter((i) => has(s, i)).length, 3);
  add("treasure", TREASURE_ITEMS.filter((i) => has(s, i)).length, TREASURE_ITEMS.length);
  add("challenges", Object.values(CHALLENGE_ITEMS).filter((i) => has(s, i)).length, 3);
  add("dex", Object.values(s.dex).filter((d) => d.captured).length, Math.min(12, WILD_ROSTER.length));
  add("boss", s.bosses.filter((b) => b.result.winner === "a").length, 5);
  add("spar", s.friendBattles.filter((b) => b.won).length, 10);
  add("squad", s.raidClaims.length, 3);
  add("active", s.pet.activeDays, 100);
  add("adult", s.pet.stage === "adult" ? 1 : 0, 1);
  // Bond 6 (docs/design/55): the title "Old Partner".
  add("bond", s.bond?.seen ?? 0, 6);
  add("keepsakes", Object.values(s.collection).filter((n) => n > 0).length, 20);

  // Secret ones, found by doing them.
  const worn = s.history.filter((d) => d.worn);
  const secret = (id: string, have: number, need: number) => out.push({ id, have: Math.min(have, need), need, progress: Math.min(1, have / need), hidden: true });
  secret("climber", worn.reduce((a, d) => a + (d.flightsClimbed ?? 0), 0), 100);
  secret("half-marathon", worn.some((d) => (d.distanceKm ?? 0) >= 21.1) ? 1 : 0, 1);
  secret("twenty-k", worn.some((d) => (d.steps ?? 0) >= 20000) ? 1 : 0, 1);
  secret("good-sleep-week", longestRun(worn, (d) => (d.sleepMinutes ?? 0) >= 450), 7);
  secret("stand-tall", worn.filter((d) => (d.standHours ?? 0) >= 12).length, 30);
  // Fruit fed (a catch of 15 on the old watch game already counts).
  secret("fruit", (s.bestCatch ?? 0) >= 15 ? 30 : s.fruitEaten ?? 0, 30);
  // Asleep by 23:00 (bedtime is minutes from midnight, so 23:00 is -60).
  secret("early-bird", worn.filter((d) => d.bedtimeMinutes !== undefined && d.bedtimeMinutes <= -60).length, 7);
  secret("weekend-walker", worn.filter((d) => isWeekend(d.date) && (d.steps ?? 0) >= 8000).length, 8);
  secret("shiny-hunter", Object.values(s.dex).some((d) => d.captured && d.shiny) ? 1 : 0, 1);
  return out;
}

/** Saturday or Sunday (dates are calendar days, read in UTC so the weekday doesn't depend on where the code runs). */
const isWeekend = (date: string) => [0, 6].includes(new Date(`${date}T00:00:00Z`).getUTCDay());

/** The most days in a row (by date) that pass `ok`. */
function longestRun(days: { date: string }[], ok: (d: any) => boolean): number {
  let best = 0, run = 0, prev = "";
  for (const d of [...days].sort((a, b) => a.date.localeCompare(b.date))) {
    const next = prev && new Date(`${prev}T00:00:00Z`).getTime() + 86400000 === new Date(`${d.date}T00:00:00Z`).getTime();
    run = ok(d) ? (next ? run + 1 : 1) : 0;
    if (!ok(d)) prev = "";
    else prev = d.date;
    best = Math.max(best, run);
  }
  return best;
}
