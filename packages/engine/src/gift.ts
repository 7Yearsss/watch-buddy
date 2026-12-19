import { TYPE_SKILL, type SkillId } from "./skills";
import { ECHO_TYPES, type EchoScores, type EchoType } from "./types";
import { clamp } from "./util";

/** Docs/design/33. Every this much growth is one step; each step opens a gift the next morning. */
export const STEP_GROWTH = 30;
/** A known skill met again gains a star; each star adds this much power, five at most until Bond (bond.ts) raises it. */
export const STAR_MAX = 5;
export const STAR_BONUS = 0.02;
/** Stars Bond can open at most (docs/design/55): starCap goes 5 → 6, 7, 8. */
export const STAR_LIMIT = 8;
/** Each star past STAR_MAX adds only this much: adults several months in already beat the weekly boss ~80% of the time. */
export const STAR_BONUS_HIGH = 0.01;
/** Beans for a gift of something already in the book. */
export const DUPLICATE_BEANS = 5;
/** Share of gifts that are skills (the rest are items), before the sure skill after an item. */
export const SKILL_SHARE = 0.4;

export type GiftKind = "skill" | "item";

export const stepsOf = (totalGrowth: number): number => Math.floor(Math.max(0, totalGrowth) / STEP_GROWTH);

/** The skill's power multiplier at `stars`. */
export function starMultiplier(stars: number): number {
  const n = clamp(Math.floor(stars), 0, STAR_LIMIT);
  return 1 + STAR_BONUS * Math.min(n, STAR_MAX) + STAR_BONUS_HIGH * Math.max(0, n - STAR_MAX);
}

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

export interface SkillOption {
  skill: SkillId;
  echo: EchoType;
  /** Not known yet (learned), else one more star. */
  learn: boolean;
}

/**
 * What a skill gift offers (docs/design/33): up to two type skills of the habits that ran highest, one to choose.
 * The first is the highest not known yet (else the highest that can still gain a star); the second is the other
 * way round — a star on a known one beside a new one — so there is a real choice between new and stronger. At `cap`
 * stars (five, more with Bond) a skill is left out. Empty when everything is maxed.
 */
export function giftSkills(ranking: EchoType[], known: SkillId[], stars: Partial<Record<string, number>>, cap: number = STAR_MAX): SkillOption[] {
  const fresh: SkillOption[] = [];
  const grow: SkillOption[] = [];
  for (const echo of ranking) {
    const skill = TYPE_SKILL[echo];
    if (!known.includes(skill)) fresh.push({ skill, echo, learn: true });
    else if ((stars[skill] ?? 0) < cap) grow.push({ skill, echo, learn: false });
  }
  const first = fresh[0] ?? grow[0];
  if (!first) return [];
  const second = first.learn ? (grow[0] ?? fresh[1]) : grow[1];
  return second ? [first, second] : [first];
}

/** The skill a skill gift gives when nobody chooses: the first option. `null` when everything is maxed. */
export const giftSkill = (ranking: EchoType[], known: SkillId[], stars: Partial<Record<string, number>>, cap: number = STAR_MAX): SkillOption | null =>
  giftSkills(ranking, known, stars, cap)[0] ?? null;
