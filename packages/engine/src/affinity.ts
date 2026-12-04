import type { EngineConfig } from "./config";
import { isActiveDay } from "./echo";
import { ECHO_TYPES, type DailyHealth, type EchoType } from "./types";
import { mean, median } from "./util";

export type Affinity = Record<EchoType, number>;

const ratio = (v: number | undefined, ref: number) => Math.min(1, (v ?? 0) / ref);

/** Stable keys for the health inputs behind each lifestyle type, so clients can show what drives a path. */
export const AFFINITY_FEEDS = [
  "steps",
  "stand",
  "sleep",
  "bedtime",
  "deepSleep",
  "activeEnergy",
  "vigorous",
  "strength",
  "cardio",
  "distance",
  "highHeartRate",
  "activeDays",
  "floors",
] as const;
export type AffinityFeed = (typeof AFFINITY_FEEDS)[number];

/** One input to a type's affinity: its own progress toward the guideline (0–1) and its weight in the type's score. */
export interface AffinityPart {
  key: AffinityFeed;
  weight: number;
  progress: number;
}

export type AffinityParts = Record<EchoType, AffinityPart[]>;

/**
 * The weighted inputs behind each type's lifestyle affinity, measured against absolute health guidelines rather than
 * the personal baseline. `lifestyleAffinity` is the weighted sum of these.
 */
export function lifestyleParts(days: DailyHealth[], cfg: EngineConfig): AffinityParts {
  const worn = days.filter((d) => d.worn);
  const a = cfg.affinity;
  const avg = (k: keyof DailyHealth) =>
    mean(worn.map((d) => d[k]).filter((v): v is number => typeof v === "number"));
  const perWeek = (k: keyof DailyHealth) =>
    worn.length ? (worn.reduce((s, d) => s + ((d[k] as number | undefined) ?? 0), 0) / worn.length) * 7 : 0;

  const beds = worn.map((d) => d.bedtimeMinutes).filter((v): v is number => typeof v === "number");
  const bedMedian = median(beds);
  const regular =
    bedMedian === undefined ? 0 : beds.filter((b) => Math.abs(b - bedMedian) <= a.bedtimeRegularWithin).length / beds.length;
  const activePerWeek = worn.length ? (worn.filter((d) => isActiveDay(d, cfg)).length / worn.length) * 7 : 0;
  const sleep = avg("sleepMinutes");
  const sleepPart =
    sleep === undefined ? 0 : Math.max(0, Math.min(1, (sleep - a.sleepFloorMinutes) / (a.sleepMinutesPerNight - a.sleepFloorMinutes)));

  const p = (key: AffinityFeed, weight: number, progress: number): AffinityPart => ({ key, weight, progress: worn.length ? progress : 0 });
  return {
    grass: [p("steps", 0.7, ratio(avg("steps"), a.stepsPerDay)), p("stand", 0.3, ratio(avg("standHours"), a.standHoursPerDay))],
    water: [p("sleep", 0.6, sleepPart), p("bedtime", 0.4, regular)],
    shadow: [p("deepSleep", 1, ratio(avg("deepSleepRatio"), a.deepSleepRatio))],
    fire: [
      p("activeEnergy", 0.6, ratio(avg("activeEnergyKcal"), a.activeEnergyPerDay)),
      p("vigorous", 0.4, ratio(perWeek("highIntensityMinutes"), a.vigorousMinutesPerWeek)),
    ],
    fighting: [p("strength", 1, ratio(perWeek("strengthMinutes"), a.strengthMinutesPerWeek))],
    flying: [p("cardio", 0.7, ratio(perWeek("cardioMinutes"), a.cardioMinutesPerWeek)), p("distance", 0.3, ratio(perWeek("distanceKm"), a.distanceKmPerWeek))],
    electric: [p("highHeartRate", 1, ratio(perWeek("highHrZoneMinutes"), a.highHrMinutesPerWeek))],
    ground: [p("activeDays", 0.6, ratio(activePerWeek, a.activeDaysPerWeek)), p("floors", 0.4, ratio(avg("flightsClimbed"), a.flightsPerDay))],
  };
}

export function affinityFromParts(parts: AffinityParts): Affinity {
  const out = Object.fromEntries(ECHO_TYPES.map((t) => [t, 0])) as Affinity;
  for (const t of ECHO_TYPES) out[t] = parts[t].reduce((s, x) => s + x.weight * x.progress, 0);
  return out;
}

/**
 * How much a lifestyle each type represents over a window, in [0, 1], measured against absolute health
 * guidelines rather than the personal baseline. A runner who has run 3×/week for years should count as a
 * runner, even though they are not improving on themselves. Used for evolution branches and wild encounters.
 */
export function lifestyleAffinity(days: DailyHealth[], cfg: EngineConfig): Affinity {
  return affinityFromParts(lifestyleParts(days, cfg));
}

export function topAffinity(aff: Affinity, min = 0): EchoType | null {
  let best: EchoType | null = null;
  for (const t of ECHO_TYPES) if (aff[t] >= min && (best === null || aff[t] > aff[best])) best = t;
  return best;
}
