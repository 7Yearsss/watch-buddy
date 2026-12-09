/**
 * 战力 (docs/design/48 §1): one number for how strong it is, so every branch that makes it stronger shows up in the
 * same place. It comes only from what health data grows (doc 28): the five stats, plus the skills its friends taught
 * it and the stars its skills earned. Beans, furniture and the room never add to it.
 */
import { petBaseStats, statValue, STATS, type AdultVariant, type PetState, type SkillId, type Stat } from "@pulseling/engine";
import { weekOf } from "./challenge";
import type { GameState } from "./state";

/** Each skill learned from a befriended wild one. */
export const SKILL_POWER = 10;
/** Each star a skill has earned. */
export const STAR_POWER = 4;

/** Where the week started: enough of the pet to say what grew since. */
export interface PowerMark {
  week: string;
  stage: PetState["stage"];
  adultVariant: AdultVariant | null;
  statGrowth: Record<Stat, number>;
  skills: number;
  stars: number;
}

const starsOf = (pet: PetState) => Object.values(pet.skillStars ?? {}).reduce<number>((a, b) => a + (b ?? 0), 0);
const learnedOf = (learned: SkillId[]) => new Set(learned).size;

type Shape = { starter: PetState["starter"]; stage: PetState["stage"]; adultVariant?: AdultVariant };

function statSum(pet: Shape, growth: Record<Stat, number>, stat?: Stat): number {
  const base = petBaseStats(pet as PetState);
  const ids: readonly Stat[] = stat ? [stat] : STATS;
  return ids.reduce<number>((n, s) => n + statValue(base[s], growth[s] ?? 0), 0);
}

export function powerOf(pet: PetState, learned: SkillId[]): number {
  return Math.round(statSum(pet, pet.statGrowth) + learnedOf(learned) * SKILL_POWER + starsOf(pet) * STAR_POWER);
}

export const powerMark = (s: GameState): PowerMark => ({
  week: weekOf(s.today),
  stage: s.pet.stage,
  adultVariant: s.pet.adultVariant ?? null,
  statGrowth: { ...s.pet.statGrowth },
  skills: learnedOf(s.learned),
  stars: starsOf(s.pet),
});

/** A new week (or a save from before this): start counting again from here. */
export function markPower(s: GameState) {
  if (s.powerMark?.week !== weekOf(s.today)) s.powerMark = powerMark(s);
}

export type PowerPart = { id: Stat | "evolve" | "skill"; n: number };

/**
 * The number, and what this week added to it: each stat's growth (at the shape it had on Monday), the evolution's
 * share, and skills and stars. Only the parts that grew; the gain is their sum, so the two always agree.
 */
export function power(s: GameState): { value: number; gain: number; parts: PowerPart[] } {
  const value = powerOf(s.pet, s.learned);
  const m = s.powerMark;
  if (!m || m.week !== weekOf(s.today)) return { value, gain: 0, parts: [] };
  const then = { starter: s.pet.starter, stage: m.stage, adultVariant: m.adultVariant ?? undefined };
  const parts: PowerPart[] = STATS.map((st) => ({ id: st, n: Math.round(statSum(then, s.pet.statGrowth, st) - statSum(then, m.statGrowth, st)) }));
  parts.push({ id: "evolve", n: Math.round(statSum(s.pet, s.pet.statGrowth) - statSum(then, s.pet.statGrowth)) });
  parts.push({ id: "skill", n: (learnedOf(s.learned) - m.skills) * SKILL_POWER + (starsOf(s.pet) - m.stars) * STAR_POWER });
  const grew = parts.filter((p) => p.n > 0);
  return { value, gain: grew.reduce((a, p) => a + p.n, 0), parts: grew };
}
