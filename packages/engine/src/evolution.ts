import { ADULT_FORMS, isAdultForm } from "./forms";
import { affinityFromParts, lifestyleAffinity, lifestyleParts, type Affinity, type AffinityFeed, type AffinityParts } from "./affinity";
import type { EngineConfig } from "./config";
import { nextEarnedRarity, upgradeRarity } from "./rarity";
import type { AdultVariant, DailyHealth, EchoType, PetState, Stage } from "./types";
import { daysBetween, lastDays } from "./util";

export type EvolutionGap =
  | { kind: "below"; type: EchoType; current: number; required: number }
  | { kind: "dragon"; strongTypes: EchoType[]; requiredTypes: number; strongExercise: number; requiredExercise: number };

export interface EvolutionOption {
  variant: AdultVariant;
  met: boolean;
  gaps: EvolutionGap[];
  /** Evolving into this form raises rarity one tier. Pure is the free fallback, so it doesn't. */
  earnsRarityUpgrade: boolean;
  /**
   * 0–1 toward this path's conditions, 1 exactly when met. Rises with the driving habits and never jumps to 1 early.
   * Branches: affinity / required. Dragon: the best qualifying set of types (enough strong ones, enough of them
   * exercise), each capped at the bar, averaged.
   */
  progress: number;
  /** The health inputs behind this path over its window, each 0–1 toward its guideline. Empty for pure (always open). */
  feeds: { key: AffinityFeed; progress: number }[];
}

export interface EvolutionStatus {
  stage: Stage;
  nextStage: Exclude<Stage, "baby"> | null;
  progress: number;
  threshold: number;
  daysInStage: number;
  minDays: number;
  barFull: boolean;
  /** Bar full and minimum days reached. */
  ready: boolean;
  /** Adult branches with their conditions; empty before the juvenile stage. */
  options: EvolutionOption[];
  /** What happens automatically today, if anything: a baby grows into a juvenile; a juvenile waits for the player to pick. */
  auto: "juvenile" | AdultVariant | null;
  /** For the first evolution: whether a real habit was kept, which raises rarity one tier. */
  earnsRarityUpgrade: boolean;
  /**
   * 0–1 toward the rarity tier this evolution could still earn, 1 exactly when it would be earned; null when no
   * evolution is left or the pet is at the earned cap. Baby: the best exercise habit toward its bar. Juvenile: the
   * nearest non-pure form.
   */
  rarityProgress: number | null;
}

export function stageThreshold(stage: Stage, cfg: EngineConfig): { threshold: number; minDays: number } | null {
  if (stage === "baby") return cfg.evolution.juvenile;
  if (stage === "juvenile") return cfg.evolution.adult;
  return null;
}

/** Below 1 unless met, so a ring never reads as done while a float rounds up. */
const pathProgress = (x: number, met: boolean) => (met ? 1 : Math.max(0, Math.min(0.999, x)));

/**
 * `parts`, when given, fills each option's `feeds`: `main` over the branch window, `dragon` over the dragon window.
 * Without it options still carry `progress` and `feeds` stays empty.
 */
export function adultOptions(
  affinity: Affinity,
  dragonAffinity: Affinity,
  cfg: EngineConfig,
  parts?: { main: AffinityParts; dragon: AffinityParts },
): EvolutionOption[] {
  const e = cfg.evolution;
  const feedsOf = (ps: AffinityParts | undefined, types: EchoType[]) =>
    ps ? types.flatMap((t) => ps[t].map((p) => ({ key: p.key, progress: p.progress }))) : [];
  const options: EvolutionOption[] = [{ variant: "pure", met: true, gaps: [], earnsRarityUpgrade: false, progress: 1, feeds: [] }];

  for (const type of e.secondTypes) {
    const gaps: EvolutionGap[] = [];
    if (affinity[type] < e.minAffinity) gaps.push({ kind: "below", type, current: affinity[type], required: e.minAffinity });
    const met = gaps.length === 0;
    options.push({
      variant: type,
      met,
      gaps,
      earnsRarityUpgrade: met,
      progress: pathProgress(affinity[type] / e.minAffinity, met),
      feeds: feedsOf(parts?.main, [type]),
    });
  }

  const d = e.dragon;
  const strongTypes = (Object.keys(dragonAffinity) as EchoType[]).filter((t) => dragonAffinity[t] >= d.minAffinity);
  const strongExercise = strongTypes.filter((t) => d.exerciseTypes.includes(t)).length;
  const dragonMet = strongTypes.length >= d.minTypes && strongExercise >= d.minExerciseTypes;
  // The closest qualifying set: the strongest exercise types for the exercise slots, then the strongest of the rest.
  const capped = (t: EchoType) => Math.min(1, dragonAffinity[t] / d.minAffinity);
  const byStrength = (ts: EchoType[]) => [...ts].sort((a, b) => capped(b) - capped(a));
  const exercise = byStrength(d.exerciseTypes).slice(0, d.minExerciseTypes);
  const rest = byStrength((Object.keys(dragonAffinity) as EchoType[]).filter((t) => !exercise.includes(t))).slice(0, d.minTypes - exercise.length);
  const chosen = [...exercise, ...rest];
  options.push({
    variant: "dragon",
    met: dragonMet,
    earnsRarityUpgrade: dragonMet,
    gaps: dragonMet
      ? []
      : [{ kind: "dragon", strongTypes, requiredTypes: d.minTypes, strongExercise, requiredExercise: d.minExerciseTypes }],
    progress: pathProgress(chosen.reduce((s, t) => s + capped(t), 0) / d.minTypes, dragonMet),
    feeds: feedsOf(parts?.dragon, byStrength(chosen)),
  });
  return options;
}

/** `history` should include `today`. */
export function evolutionStatus(pet: PetState, history: DailyHealth[], today: string, cfg: EngineConfig): EvolutionStatus {
  const t = stageThreshold(pet.stage, cfg);
  const daysInStage = daysBetween(pet.stageStartedOn, today);
  if (!t) {
    return { stage: pet.stage, nextStage: null, progress: 0, threshold: 0, daysInStage, minDays: 0, barFull: false, ready: false, options: [], auto: null, earnsRarityUpgrade: false, rarityProgress: null };
  }

  const barFull = pet.progress >= t.threshold;
  const ready = barFull && daysInStage >= t.minDays;

  if (pet.stage === "baby") {
    const recent = lifestyleAffinity(lastDays(history, today, cfg.evolution.juvenileUpgrade.windowDays), cfg);
    const earnsRarityUpgrade = cfg.evolution.juvenileUpgrade.types.some((t) => recent[t] >= cfg.evolution.minAffinity);
    const canRise = nextEarnedRarity(pet.rarity, pet.hatchRarity) !== null;
    const rarityProgress = !canRise ? null : earnsRarityUpgrade ? 1 : Math.max(0, Math.min(0.999, Math.max(...cfg.evolution.juvenileUpgrade.types.map((t) => recent[t] / cfg.evolution.minAffinity))));
    return { stage: "baby", nextStage: "juvenile", progress: pet.progress, threshold: t.threshold, daysInStage, minDays: t.minDays, barFull, ready, options: [], auto: ready ? "juvenile" : null, earnsRarityUpgrade, rarityProgress };
  }

  const main = lifestyleParts(lastDays(history, today, cfg.evolution.windowDays), cfg);
  const dragon = lifestyleParts(lastDays(history, today, cfg.evolution.dragon.windowDays), cfg);
  const options = adultOptions(affinityFromParts(main), affinityFromParts(dragon), cfg, { main, dragon });

  return {
    stage: "juvenile",
    nextStage: "adult",
    progress: pet.progress,
    threshold: t.threshold,
    daysInStage,
    minDays: t.minDays,
    barFull,
    ready,
    options,
    // Growing up is the player's pick of path and form (board ㊻), so it never happens on its own.
    auto: null,
    earnsRarityUpgrade: false,
    rarityProgress: nextEarnedRarity(pet.rarity, pet.hatchRarity) === null ? null : Math.max(...options.filter((o) => o.variant !== "pure").map((o) => o.progress)),
  };
}

/**
 * Apply an evolution the status allows. Pure is always allowed as the fallback once the bar is ready. Keeping a real
 * habit raises rarity one tier. `form` is who it grows into on that path (forms.ts); left out, the path's first.
 */
export function evolve(pet: PetState, status: EvolutionStatus, choice: "juvenile" | AdultVariant, today: string, form?: string): PetState {
  if (!status.ready) throw new Error("Evolution is not ready yet");
  if (status.nextStage === "juvenile") {
    if (choice !== "juvenile") throw new Error("A baby can only become a juvenile");
    const evolved: PetState = { ...pet, stage: "juvenile", stageStartedOn: today, progress: 0 };
    return status.earnsRarityUpgrade ? upgradeRarity(evolved, "juvenile") : evolved;
  }
  if (status.nextStage === "adult") {
    const option = status.options.find((o) => o.variant === choice);
    if (!option?.met) throw new Error(`Conditions for ${choice} are not met`);
    if (form !== undefined && !isAdultForm(option.variant, form)) throw new Error(`${form} is not on the ${choice} path`);
    const adultForm = form ?? ADULT_FORMS[option.variant][0];
    const evolved: PetState = { ...pet, stage: "adult", adultVariant: option.variant, adultForm, stageStartedOn: today, progress: 0, target: undefined };
    return option.earnsRarityUpgrade ? upgradeRarity(evolved, "adult") : evolved;
  }
  throw new Error("This pet cannot evolve further");
}

/**
 * About how many days until the next evolution (docs/design/39 §1.6): the points still missing at the recent daily
 * growth, or the days the stage still needs, whichever is longer; `by` says which. 0 when ready; null when there is
 * no next stage. `gains`: recent days' growth (any length; the last seven count), `fallback` when there are none.
 */
export function evolutionEta(st: Pick<EvolutionStatus, "nextStage" | "progress" | "threshold" | "daysInStage" | "minDays" | "ready">, gains: number[], fallback: number): { days: number; by: "points" | "days"; avgGain: number } | null {
  if (!st.nextStage) return null;
  const last = gains.slice(-7);
  const avgGain = last.length ? last.reduce((a, g) => a + g, 0) / last.length : fallback;
  if (st.ready) return { days: 0, by: "points", avgGain: Math.round(avgGain) };
  const byPoints = Math.ceil(Math.max(0, st.threshold - st.progress) / Math.max(1, avgGain));
  const byDays = Math.max(0, st.minDays - st.daysInStage);
  return byDays > byPoints ? { days: byDays, by: "days", avgGain: Math.round(avgGain) } : { days: Math.max(1, byPoints), by: "points", avgGain: Math.round(avgGain) };
}
