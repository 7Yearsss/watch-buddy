/**
 * The engine's entry for the phone (docs/design/18, "数据规则"): bundled by scripts/engine-phone.mjs into
 * apps/apple/iOS/Engine/engine.js and run in JavaScriptCore, so during the day the phone works things out with the
 * very rules the server settles with the next morning. Strings in and out: JSON is the only thing that crosses.
 */
import { defaultConfig } from "./config";
import { dayEchoes } from "./echo";
import { dayBeans, dayVisits, type LureInput } from "./lure";
import type { DailyHealth } from "./types";

/** Today so far against your usual: one echo per type in [-1, 1] (0 is your usual). `history`: the days before. */
export function todayEchoes(todayJSON: string, historyJSON: string): string {
  const today = JSON.parse(todayJSON) as DailyHealth;
  const history = JSON.parse(historyJSON) as DailyHealth[];
  return JSON.stringify(dayEchoes(today, history, defaultConfig));
}

/** The day's visitors from what's set out (LureInput as JSON), the same draw the server settles. */
export function visits(inputJSON: string): string {
  return JSON.stringify(dayVisits(JSON.parse(inputJSON) as LureInput));
}

/** Heartbeat beans today has earned so far (`rest`: a low-readiness morning, when resting earns the workout beans). */
export function beans(todayJSON: string, usualSleep?: number, rest?: boolean): number {
  return dayBeans(JSON.parse(todayJSON) as DailyHealth, typeof usualSleep === "number" && usualSleep > 0 ? usualSleep : undefined, rest === true);
}
