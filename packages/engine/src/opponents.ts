import { prepEffects, type ChargeKey, type PrepCharges } from "./prep";
import { BOSS_LEVEL_SHIFT, levelStats, WILD_LEVEL_SHIFT } from "./level";
import { CHARGE_MAX_BONUS } from "./friends";
import { simulateBattle, type Signature, type BattleResult } from "./battle";
import type { EngineConfig } from "./config";
import type { WildSpecies } from "./encounter";
import { getSkill, TYPE_SKILL, ULTIMATE, type SkillId } from "./skills";
import { petCombatant, petStats, petTypes, type Combatant, type StatBlock, type Tactic } from "./species";
import { effectiveness } from "./typechart";
import { weaknessMultiplier } from "./weakness";
import { STATS, type EchoType, type ElementType, type PetState } from "./types";

const meanStat = (s: StatBlock) => STATS.reduce((a, k) => a + s[k], 0) / STATS.length;

/** Scale a 250-point stat shape so its average matches `reference × strength`. */
function scaled(shape: StatBlock, reference: StatBlock, strength: number): StatBlock {
  const target = meanStat(reference) * strength;
  const out = {} as StatBlock;
  for (const s of STATS) out[s] = (shape[s] / 50) * target;
  return out;
}

export function averageStats(blocks: StatBlock[]): StatBlock {
  const out = {} as StatBlock;
  for (const s of STATS) out[s] = blocks.reduce((a, b) => a + b[s], 0) / Math.max(1, blocks.length);
  return out;
}

/** Wild opponents scale with your own pet so the daily trial stays winnable but not free. */
export function wildCombatant(species: WildSpecies, reference: StatBlock, cfg: EngineConfig): Combatant {
  return {
    name: species.id,
    types: [species.type],
    stats: scaled(species.base, reference, cfg.opponents.wildStrength[species.rarity]),
    skills: (["tackle", species.teaches, "guard", "rest"] as SkillId[]).map(getSkill),
    tactic: "balanced",
  };
}

export function trainingCombatant(reference: StatBlock, cfg: EngineConfig): Combatant {
  const flat = { hp: 50, recovery: 50, attack: 50, speed: 50, defense: 50 };
  return {
    name: "training-dummy",
    types: [],
    stats: scaled(flat, reference, cfg.opponents.trainingStrength),
    skills: (["tackle", "guard"] as SkillId[]).map(getSkill),
    tactic: "balanced",
  };
}

export type Matchup = keyof EngineConfig["opponents"]["bossStrength"];

export function bossMatchup(bossType: EchoType, petTypes: ElementType[]): Matchup {
  if (effectiveness(bossType, petTypes) > 1) return "bossAdvantage";
  if (petTypes.some((t) => effectiveness(t, [bossType]) > 1)) return "petAdvantage";
  return "neutral";
}

/**
 * Weekly boss, scaled from your pet's current stats (before the condition bonus) and softened or hardened by
 * the type matchup. Beat it by having a better week than usual and bringing a skill that counters its type.
 * (Scaling from a 4-week average made it far too easy: pets grow, and evolving jumps their stats.)
 */
export function bossCombatant(type: EchoType, reference: StatBlock, petTypes: ElementType[], cfg: EngineConfig): Combatant {
  const flat = { hp: 50, recovery: 50, attack: 50, speed: 50, defense: 50 };
  return {
    name: `boss-${type}`,
    types: [type],
    stats: scaled(flat, reference, cfg.opponents.bossStrength[bossMatchup(type, petTypes)]),
    skills: (["tackle", TYPE_SKILL[type], "guard", ULTIMATE[type]] as SkillId[]).map(getSkill),
    tactic: "balanced",
  };
}

export interface PetBattleOptions {
  signature?: Signature;
  loadout?: SkillId[];
  tactic?: Tactic;
  recentQualities?: number[];
  /** 0–1 accuracy of the pre-battle tap on the watch; adds up to CHARGE_MAX_BONUS damage, never less. */
  charge?: number;
  /** The three charges from the days before (prep.ts), in place of the condition bonus. */
  prep?: PrepCharges;
  /** The boss only: the charge it's weak to (counts WEAK_CHARGE times). */
  weak?: ChargeKey;
}

/** The charges' effects on a fighter, and the battle options they need. */
function withPrep(me: Combatant, prep: PrepCharges | undefined, weak?: ChargeKey) {
  if (!prep) return {};
  const fx = prepEffects(prep, weak);
  me.damageBonus = fx.damage;
  return { reserve: { side: "a" as const, heal: fx.heal }, ...(fx.lead ? { lead: { side: "a" as const, turns: fx.lead } } : {}) };
}

/** Daily trial against today's wild monster (or a training dummy). Winning a wild one captures it. */
export function runDailyTrial(
  pet: PetState,
  input: { userId: string; date: string; wild: WildSpecies | null; /** Foes' level (docs/design/49 §B); without it they match the pet. */ foeLevel?: number } & PetBattleOptions,
  cfg: EngineConfig,
): { opponent: Combatant; result: BattleResult; captured: boolean } {
  const me = petCombatant(pet, input.prep ? { ...input, recentQualities: [] } : input, cfg);
  const opts = withPrep(me, input.prep);
  const at = (shift: number) => (input.foeLevel === undefined ? petStats(pet) : levelStats(Math.max(1, input.foeLevel + shift), cfg));
  const opponent = input.wild ? wildCombatant(input.wild, at(WILD_LEVEL_SHIFT[input.wild.rarity]), cfg) : trainingCombatant(at(0), cfg);
  const result = simulateBattle(me, opponent, `${input.userId}:${input.date}:trial`, { ...opts, signature: input.signature });
  return { opponent, result, captured: input.wild !== null && result.winner === "a" };
}

export function runWeeklyBoss(
  pet: PetState,
  input: { userId: string; date: string; type: EchoType; /** 0–1 weakness gauge (weakness.ts). */ weakness?: number; foeLevel?: number } & PetBattleOptions,
  cfg: EngineConfig,
): { opponent: Combatant; result: BattleResult } {
  const reference = input.foeLevel === undefined ? petStats(pet) : levelStats(input.foeLevel + BOSS_LEVEL_SHIFT, cfg);
  const opponent = bossCombatant(input.type, reference, petTypes(pet), cfg);
  const me = petCombatant(pet, input.prep ? { ...input, recentQualities: [] } : input, cfg);
  const opts = withPrep(me, input.prep, input.weak);
  // With the charges, the weakness is one of them (counted more); the old gauge only without.
  me.damageBonus = (me.damageBonus ?? 1) * (1 + CHARGE_MAX_BONUS * Math.max(0, Math.min(1, input.charge ?? 0))) * (input.prep ? 1 : weaknessMultiplier(input.weakness ?? 0));
  const result = simulateBattle(me, opponent, `${input.userId}:${input.date}:boss`, { ...opts, signature: input.signature });
  return { opponent, result };
}
