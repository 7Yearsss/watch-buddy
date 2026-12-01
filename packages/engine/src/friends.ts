import { simulateBattle, type BattleResult } from "./battle";
import type { EngineConfig } from "./config";
import { petCombatant, type Combatant, type Tactic } from "./species";
import type { SkillId } from "./skills";
import type { PetState } from "./types";

/**
 * Friend battles are asynchronous: you fight a snapshot of your friend's pet (stats, loadout, tactic and condition
 * as of their last sync), like auto-battlers' "ghost" opponents. No one needs to be online, and the server can
 * replay it from the seed. Nothing is lost on a loss.
 */
export interface FriendSnapshot {
  friendId: string;
  /** Snapshot date; one snapshot per friend per day. */
  date: string;
  combatant: Combatant;
}

/** Each friend can be challenged once per day. */
export const FRIEND_BATTLES_PER_FRIEND_PER_DAY = 1;
/**
 * Friend battles level both pets toward each other, like Pokémon's "everyone is level 50" rule, but only partly:
 * this share of the power gap is kept, so a healthier, longer-raised pet still has an edge, just not an unbeatable one.
 * Type matchup, loadout, tactic, charge and the condition bonus (recent effort relative to yourself) decide the rest.
 */
export const FRIEND_GAP_KEPT = 0.25;

const total = (c: Combatant) => Object.values(c.stats).reduce((a, b) => a + b, 0);

/** Scale both sides' stats toward their geometric mean, keeping `kept` of the gap in log space. */
export function levelPair(a: Combatant, b: Combatant, kept = FRIEND_GAP_KEPT): [Combatant, Combatant] {
  const ta = total(a), tb = total(b);
  const mid = Math.sqrt(ta * tb);
  const scale = (c: Combatant, t: number): Combatant => {
    const k = (mid * Math.pow(t / mid, kept)) / t;
    return { ...c, stats: Object.fromEntries(Object.entries(c.stats).map(([s, v]) => [s, v * k])) as Combatant["stats"] };
  };
  return [scale(a, ta), scale(b, tb)];
}

/** Friend battles use a softer type chart (1.6× → ~1.18×, 0.625× → ~0.85×) so a fixed pairing isn't decided by type alone. */
export const FRIEND_TYPE_SCALE = 0.35;

/** The charge-up tap adds at most this much damage, so timing is fun but can't beat a much stronger pet. */
export const CHARGE_MAX_BONUS = 0.06;

export function friendSnapshot(friendId: string, date: string, pet: PetState, opts: { loadout?: SkillId[]; tactic?: Tactic; recentQualities?: number[] }, cfg: EngineConfig): FriendSnapshot {
  return { friendId, date, combatant: petCombatant(pet, opts, cfg) };
}

/**
 * `charge` is the 0–1 accuracy of the pre-battle tap on the watch. It only ever adds (never below 0), in line with
 * "only add, never subtract".
 */
export function runFriendBattle(
  pet: PetState,
  opts: { userId: string; date: string; loadout?: SkillId[]; tactic?: Tactic; recentQualities?: number[]; charge?: number; gapKept?: number; typeScale?: number },
  friend: FriendSnapshot,
  cfg: EngineConfig,
): BattleResult {
  const me = petCombatant(pet, opts, cfg);
  const charge = Math.max(0, Math.min(1, opts.charge ?? 0));
  me.damageBonus = (me.damageBonus ?? 1) * (1 + CHARGE_MAX_BONUS * charge);
  const [a, b] = levelPair(me, friend.combatant, opts.gapKept ?? FRIEND_GAP_KEPT);
  return simulateBattle(a, b, `${opts.userId}:${opts.date}:friend:${friend.friendId}`, { typeScale: opts.typeScale ?? FRIEND_TYPE_SCALE });
}

// ── Spar v2 (docs/design/04, 切磋：比风格，不比体格) ───────────────────────────────────────────────────────────────
// Build is equalised (both totals pulled to the same height; each pet keeps its own spread), and what decides the
// rest is a tactic guess: each player keeps a standing defence tactic, the challenger picks an attack tactic, and
// assault beats ambush beats guard beats assault. The side that guessed right moves first for 3 turns with +10%
// damage. Losing to the same friend builds a grudge (+5% each, up to 3) that a win clears.

export type SparTactic = "assault" | "ambush" | "guard";
export const SPAR_TACTICS: SparTactic[] = ["assault", "ambush", "guard"];
const BEATS: Record<SparTactic, SparTactic> = { assault: "ambush", ambush: "guard", guard: "assault" };
export const SPAR_GUESS_BONUS = 0.1;
/** The friend-battle type chart (1.6× → ~1.18×). */
export const SPAR_TYPE_SCALE = 0.35;
/**
 * How much of each pet's stat spread a spar keeps (1 = all of it). Tried 0.5 (2026-12-01 sim, 150 players): the
 * lifter-vs-walker skew moved elsewhere (walker 30–36% against most) rather than closing, since by day 90 forms and
 * skills matter more than the spread; so it stays at 1, and grudge stacks narrow a lopsided pairing over time.
 */
export const SPAR_STYLE_KEPT = 1;
/** Spars weigh defence and recovery more than wild and boss fights do (see docs/design/04, 再查). */
export const SPAR_DEFENSE_OFFSET = 50;
export const SPAR_REGEN_SCALE = 1;
/** Share of the speed gap a spar keeps (docs/design/04, 再查). */
export const SPAR_SPEED_KEPT = 0.6;
/** Luck in who moves first in a spar (wild and boss fights use BATTLE.speedJitter). */
export const SPAR_SPEED_JITTER = 0.5;

/** Pull each stat toward the combatant's own mean, keeping `kept` of its distance (total unchanged). */
export function softenStyle(c: Combatant, kept: number): Combatant {
  const values = Object.values(c.stats);
  const mean = values.reduce((x, y) => x + y, 0) / values.length;
  return { ...c, stats: Object.fromEntries(Object.entries(c.stats).map(([k, v]) => [k, mean + (v - mean) * kept])) as Combatant["stats"] };
}
export const SPAR_LEAD_TURNS = 3;
export const SPAR_GRUDGE_STEP = 0.05;
export const SPAR_GRUDGE_MAX = 3;
/** Spars per friend per day, and in all per day. */
export const SPARS_PER_FRIEND_PER_DAY = 1;
export const SPARS_PER_DAY = 3;

/** Who wins the guess: "a" (the challenger), "b" (the defender) or null for the same tactic. */
export function sparGuess(attack: SparTactic, defence: SparTactic): "a" | "b" | null {
  if (attack === defence) return null;
  return BEATS[attack] === defence ? "a" : "b";
}

export interface SparResult extends BattleResult {
  guess: "a" | "b" | null;
}

export function runSpar(
  pet: PetState,
  opts: { userId: string; date: string; loadout?: SkillId[]; tactic?: Tactic; recentQualities?: number[]; charge?: number; attack: SparTactic; grudge?: number },
  friend: FriendSnapshot & { defence: SparTactic },
  cfg: EngineConfig,
): SparResult {
  const me = petCombatant(pet, opts, cfg);
  const them: Combatant = { ...friend.combatant };
  const charge = Math.max(0, Math.min(1, opts.charge ?? 0));
  const grudge = Math.max(0, Math.min(SPAR_GRUDGE_MAX, opts.grudge ?? 0));
  me.damageBonus = (me.damageBonus ?? 1) * (1 + CHARGE_MAX_BONUS * charge) * (1 + SPAR_GRUDGE_STEP * grudge);
  const guess = sparGuess(opts.attack, friend.defence);
  if (guess === "a") me.damageBonus *= 1 + SPAR_GUESS_BONUS;
  if (guess === "b") them.damageBonus = (them.damageBonus ?? 1) * (1 + SPAR_GUESS_BONUS);
  let [a, b] = levelPair(me, them, 0).map((c) => softenStyle(c, Number(globalThis.process?.env?.SPAR_STYLE_KEPT ?? SPAR_STYLE_KEPT))) as [Combatant, Combatant];
  // Speed decides who moves first every turn and who dodges, so in a spar it would decide too much (lifter vs walker
  // ~80% on speed alone): keep only part of the gap.
  const kept = Number(globalThis.process?.env?.SPAR_SPEED_KEPT ?? SPAR_SPEED_KEPT);
  const mid = (a.stats.speed + b.stats.speed) / 2;
  a = { ...a, stats: { ...a.stats, speed: mid + (a.stats.speed - mid) * kept } };
  b = { ...b, stats: { ...b.stats, speed: mid + (b.stats.speed - mid) * kept } };
  const result = simulateBattle(a, b, `${opts.userId}:${opts.date}:spar:${friend.friendId}`, {
    typeScale: Number(globalThis.process?.env?.SPAR_TYPE_SCALE ?? SPAR_TYPE_SCALE),
    lead: guess ? { side: guess, turns: SPAR_LEAD_TURNS } : undefined,
    defenseOffset: Number(globalThis.process?.env?.SPAR_DEF_OFFSET ?? SPAR_DEFENSE_OFFSET),
    regenScale: Number(globalThis.process?.env?.SPAR_REGEN ?? SPAR_REGEN_SCALE),
    speedJitter: Number(globalThis.process?.env?.SPAR_JITTER ?? SPAR_SPEED_JITTER),
  });
  return { ...result, guess };
}
