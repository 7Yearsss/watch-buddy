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
  return out;
}
