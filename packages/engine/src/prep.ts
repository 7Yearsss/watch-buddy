/**
 * The days before the weekly boss (board ㊿): three charges in place of the one condition bonus. Sleep fills a rest held
 * back for when it's low, working out fills its attack, walking lets it move first. Each is 0…1, from the last three
 * worn days' echoes against your usual.
 */
import type { EchoScores } from "./types";

export interface PrepCharges {
  rest: number;
  power: number;
  walk: number;
}

/** What full charges give: up to PREP.damage more damage, PREP.heal of max HP back once, PREP.lead turns first. */
export const PREP = { damage: 0.12, heal: 0.18, lead: 2, days: 3, ordinaryNight: 0.5 };

const clamp01 = (v: number) => Math.max(0, Math.min(1, v));
const mean = (v: number[]) => (v.length ? v.reduce((a, b) => a + b, 0) / v.length : 0);

/** From the last few worn days' echoes (oldest first). A night with no data counts as an ordinary one. */
export function prepCharges(days: EchoScores[]): PrepCharges {
  const last = days.slice(-PREP.days);
  const e = (d: EchoScores, k: keyof EchoScores) => d[k] ?? 0;
  return {
    rest: mean(last.map((d) => clamp01(Math.max(d.water ?? PREP.ordinaryNight, PREP.ordinaryNight * 0.6, e(d, "shadow"))))),
    power: mean(last.map((d) => clamp01(Math.max(e(d, "fire"), e(d, "fighting"), e(d, "flying"), e(d, "electric"))))),
    walk: mean(last.map((d) => clamp01(e(d, "grass")))),
  };
}

export function prepEffects(c: PrepCharges) {
  return {
    damage: 1 + PREP.damage * clamp01(c.power),
    heal: PREP.heal * clamp01(c.rest),
    lead: c.walk >= 0.75 ? PREP.lead : c.walk >= 0.4 ? 1 : 0,
  };
}
