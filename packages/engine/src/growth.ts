import type { EngineConfig } from "./config";
import { STATS, type EchoScores, type EchoType, type Stat } from "./types";
import { clamp, mean } from "./util";

const ACTIVITY_TYPES: EchoType[] = ["grass", "fire", "fighting", "flying", "electric"];

export interface DayGrowth {
  gain: number;
  statGains: Record<Stat, number>;
  /** 0–1: how good the day was (sleep + activity), drives the condition bonus. */
  quality: number;
}

const zeroStats = (): Record<Stat, number> => Object.fromEntries(STATS.map((s) => [s, 0])) as Record<Stat, number>;

const bestOf = (echoes: EchoScores, types: EchoType[]) =>
  Math.max(0, ...types.map((t) => echoes[t] ?? 0));

/**
 * Most people charge the watch overnight, so a missing night must not cost growth. For growth, stats and condition the
 * water (rest) echo counts as at least "an ordinary night": no sleep data scores as ordinary, and a poor night recorded
 * by the watch never scores below it, so wearing the watch to bed can only help. Encounters still see the raw echoes.
 */
export function restFloored(echoes: EchoScores, cfg: EngineConfig): EchoScores {
  const n = cfg.growth.ordinaryNightEcho;
  return { ...echoes, water: Math.max(echoes.water ?? n, n) };
}

/** Growth earned on one day with data. Having data alone earns the base amount; doing better than usual in several areas up to doubles it. */
export function dayGrowth(raw: EchoScores, cfg: EngineConfig): DayGrowth {
  const g = cfg.growth;
  const echoes = restFloored(raw, cfg);
  const top = Object.values(echoes)
    .map((v) => Math.max(0, v))
    .sort((a, b) => b - a)
    .slice(0, g.topEchoes);
  const best = top.length ? top.reduce((s, v) => s + v, 0) / g.topEchoes : 0;

  const statGains = zeroStats();
  for (const stat of STATS) statGains[stat] = g.statBase + g.statBonus * bestOf(echoes, cfg.statSources[stat]);

  const quality = clamp(0.5 * Math.max(0, echoes.water ?? 0) + 0.5 * bestOf(echoes, ACTIVITY_TYPES), 0, 1);
  return { gain: g.base + g.bonus * best, statGains, quality };
}

/**
 * What the day itself did, not only how it compared (docs/design/49 §C2): walking up to 10,000 steps, a night of 7 hours
 * or more, up to 30 minutes of workout. Capped, so more than enough never gives more.
 */
export const BODY_GROWTH = { steps: 4, stepsFull: 10000, sleep: 3, sleepFull: 420, workout: 3, workoutFull: 30 } as const;

export function bodyGrowth(day: { steps?: number; sleepMinutes?: number; cardioMinutes?: number; strengthMinutes?: number }): { gain: number; stats: Partial<Record<Stat, number>> } {
  const b = BODY_GROWTH;
  const walk = b.steps * Math.min(1, (day.steps ?? 0) / b.stepsFull);
  const sleep = (day.sleepMinutes ?? 0) >= b.sleepFull ? b.sleep : 0;
  const work = b.workout * Math.min(1, ((day.cardioMinutes ?? 0) + (day.strengthMinutes ?? 0)) / b.workoutFull);
  return { gain: walk + sleep + work, stats: { hp: walk / 2, speed: walk / 2, recovery: sleep / 2, defense: sleep / 2, attack: work } };
}

export const noGrowth = (): DayGrowth => ({ gain: 0, statGains: zeroStats(), quality: 0 });

/** Condition multiplier in [1, 1 + max] from the last few worn days. Never below 1: slacking off only means no bonus. */
export function conditionMultiplier(recentQualities: number[], cfg: EngineConfig): number {
  const q = mean(recentQualities.slice(-cfg.condition.days)) ?? 0;
  return 1 + cfg.condition.max * clamp(q, 0, 1);
}

/** Base stat with diminishing returns, so a 3-month pet is stronger than a 1-month pet but not 10× stronger. */
export function statValue(speciesBase: number, growth: number): number {
  return speciesBase * (1 + 0.5 * Math.log2(1 + growth / 300));
}
