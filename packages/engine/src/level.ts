import { statValue } from "./growth";
import type { EngineConfig } from "./config";
import { STATS, type Rarity, type Stat } from "./types";

/**
 * Level (docs/design/49 §A): total growth read as Lv 1–100. Growth for level L is K·(L−1)², so the first levels come a
 * day or two apart and later ones slow down (about Lv 10 after a week, Lv 14 at the first evolution, Lv 28 at adult).
 */
export const LEVEL_K = 1.1;
export const MAX_LEVEL = 100;

export const growthForLevel = (level: number) => Math.round(LEVEL_K * (Math.min(MAX_LEVEL, Math.max(1, level)) - 1) ** 2);

export function levelOf(totalGrowth: number): number {
  let level = Math.min(MAX_LEVEL, Math.floor(Math.sqrt(Math.max(0, totalGrowth) / LEVEL_K)) + 1);
  // Exactly the levels growthForLevel names (it rounds).
  if (level < MAX_LEVEL && growthForLevel(level + 1) <= totalGrowth) level++;
  while (level > 1 && growthForLevel(level) > totalGrowth) level--;
  return level;
}

/** The level, how far into it, and how much it takes (0 at the top). */
export function levelProgress(totalGrowth: number): { level: number; into: number; need: number } {
  const level = levelOf(totalGrowth);
  if (level >= MAX_LEVEL) return { level, into: 0, need: 0 };
  const start = growthForLevel(level);
  return { level, into: Math.round(totalGrowth - start), need: growthForLevel(level + 1) - start };
}

/**
 * A typical pet's stats at a level (docs/design/49 §B): what an average day gives, added up to that level. Foes are
 * built on this instead of on the player's own stats, so getting stronger shows: last week's foes get easier.
 */
export function levelStats(level: number, cfg: EngineConfig): Record<Stat, number> {
  const g = cfg.growth;
  const share = (g.statBase + g.statBonus / 2) / (g.base + g.bonus / 2);
  const v = LEVEL_EDGE * statValue(50, share * growthForLevel(level));
  const out = {} as Record<Stat, number>;
  for (const s of STATS) out[s] = v;
  return out;
}

/** A real pet also has skill stars and its evolution's shape: about this much above the bare curve. */
export const LEVEL_EDGE = 1.1;
/** An ordinary day's growth (7,000 steps, a usual night): the level an ordinary player has after n days is levelOf(n × this). */
export const TYPICAL_DAY_GROWTH = 22;

/** A wild one's level against the foe level (rarer ones a little higher). */
export const WILD_LEVEL_SHIFT: Record<Rarity, number> = { common: -2, uncommon: -1, rare: 0, epic: 1, legendary: 3 };
/** The weekly boss stands this many levels above the foe level. */
export const BOSS_LEVEL_SHIFT = 0;
