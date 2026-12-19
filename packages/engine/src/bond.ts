import { ADULT_FORMS } from "./forms";
import { STAR_LIMIT, STAR_MAX } from "./gift";
import type { AdultVariant } from "./types";

/**
 * Bond (默契, docs/design/55): after it grows up, growth keeps counting as a ladder. The first level takes
 * BOND_FIRST growth, every later one BOND_STEP. The first levels each open one written-down thing (BOND_REWARDS);
 * after them every level is BOND_BEANS beans and the number keeps going. Only growth counts, so only health data.
 */
export const BOND_FIRST = 60;
export const BOND_STEP = 100;
export const BOND_REWARDS = ["form", "stars", "rarity", "form", "stars", "title", "stars"] as const;
export const BOND_BEANS = 20;

export type BondRewardKind = (typeof BOND_REWARDS)[number] | "beans";
/** What a level opens. `n`: which look (2, 3) for a form, the new star cap for stars, beans for beans, else 1. */
export interface BondReward {
  kind: BondRewardKind;
  n: number;
}

/** Bond level for `since` growth after becoming adult (0 until the first). */
export function bondLevel(since: number): number {
  const g = Math.max(0, since);
  return g < BOND_FIRST ? 0 : 1 + Math.floor((g - BOND_FIRST) / BOND_STEP);
}

/** The level, how far into the next one, and how much the next one takes. */
export function bondProgress(since: number): { level: number; into: number; need: number } {
  const g = Math.max(0, since);
  const level = bondLevel(g);
  if (level === 0) return { level, into: Math.floor(g), need: BOND_FIRST };
  return { level, into: Math.floor(g - BOND_FIRST - BOND_STEP * (level - 1)), need: BOND_STEP };
}

const countOf = (kind: BondRewardKind, upTo: number) => BOND_REWARDS.slice(0, Math.max(0, upTo)).filter((k) => k === kind).length;

/** What reaching `level` (1 and up) gives. */
export function bondReward(level: number): BondReward {
  const kind = BOND_REWARDS[level - 1];
  if (level < 1 || !kind) return { kind: "beans", n: BOND_BEANS };
  if (kind === "form") return { kind, n: 1 + countOf("form", level) };
  if (kind === "stars") return { kind, n: starCap(level) };
  return { kind, n: 1 };
}

/** How many stars a skill can have at Bond `seen` (5, then 6, 7, 8 at Bond 2, 5, 7). */
export const starCap = (seen: number): number => Math.min(STAR_LIMIT, STAR_MAX + countOf("stars", Math.floor(seen)));

/** How many of its path's looks are open at Bond `seen` (1, then 2 at Bond 1, 3 at Bond 4). */
export const openLooks = (seen: number): number => 1 + countOf("form", Math.floor(seen));

/**
 * The adult's looks it can wear at Bond `seen`, in the order they opened: `first` (the one picked when it grew up;
 * the path's default if that isn't one of its looks) and then the rest of the path's looks in their usual order.
 */
export function openForms(variant: AdultVariant, first: string | null | undefined, seen: number): string[] {
  return pathForms(variant, first).slice(0, openLooks(seen));
}

/** All the path's looks in the order Bond opens them (see openForms). */
export function pathForms(variant: AdultVariant, first: string | null | undefined): string[] {
  const forms = ADULT_FORMS[variant] ?? ADULT_FORMS.pure;
  const head = first && forms.includes(first) ? first : forms[0]!;
  return [head, ...forms.filter((f) => f !== head)];
}

/** The Bond level at which the i-th look (0-based, in pathForms order) opens; 0 for the first. */
export function formOpensAt(i: number): number {
  if (i <= 0) return 0;
  let seen = 0;
  for (let level = 1; level <= BOND_REWARDS.length; level++) if (BOND_REWARDS[level - 1] === "form" && ++seen === i) return level;
  return Infinity;
}
