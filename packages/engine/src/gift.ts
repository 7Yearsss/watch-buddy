import { TYPE_SKILL, type SkillId } from "./skills";
import { ECHO_TYPES, type EchoScores, type EchoType } from "./types";
import { clamp } from "./util";

/** Docs/design/33. Every this much growth is one step; each step opens a gift the next morning. */
export const STEP_GROWTH = 30;
/** A known skill met again gains a star; each star adds this much power, five at most. */
export const STAR_MAX = 5;
export const STAR_BONUS = 0.02;
/** Beans for a gift of something already in the book. */
export const DUPLICATE_BEANS = 5;
/** Share of gifts that are skills (the rest are items), before the sure skill after an item. */
export const SKILL_SHARE = 0.4;

export type GiftKind = "skill" | "item";

export const stepsOf = (totalGrowth: number): number => Math.floor(Math.max(0, totalGrowth) / STEP_GROWTH);

/** The skill's power multiplier at `stars`. */
export const starMultiplier = (stars: number): number => 1 + STAR_BONUS * clamp(Math.floor(stars), 0, STAR_MAX);

/** `roll` in [0,1). After an item (`pity`) the next gift is always a skill. */
export function giftKind(roll: number, pity: boolean): GiftKind {
  return pity || roll < SKILL_SHARE ? "skill" : "item";
}

const mean = (xs: number[]) => (xs.length ? xs.reduce((a, b) => a + b, 0) / xs.length : 0);

/** The echo types by how high they ran over `days` (missing counts as 0), highest first; ties keep the usual order. */
export function echoRanking(days: EchoScores[]): EchoType[] {
  const score = (t: EchoType) => mean(days.map((d) => d[t] ?? 0));
  return [...ECHO_TYPES].sort((a, b) => score(b) - score(a) || ECHO_TYPES.indexOf(a) - ECHO_TYPES.indexOf(b));
}

/**
 * The skill a skill gift gives: the type skill of the habit that ran highest. A skill not known yet is learned; one
 * already known gains a star; at five stars the next habit down is tried. `null` when everything is maxed.
 */
export function giftSkill(
  ranking: EchoType[],
  known: SkillId[],
  stars: Partial<Record<string, number>>,
): { skill: SkillId; echo: EchoType; learn: boolean } | null {
  for (const echo of ranking) {
    const skill = TYPE_SKILL[echo];
    if (!known.includes(skill)) return { skill, echo, learn: true };
  }
  for (const echo of ranking) {
    const skill = TYPE_SKILL[echo];
    if ((stars[skill] ?? 0) < STAR_MAX) return { skill, echo, learn: false };
  }
  return null;
}
