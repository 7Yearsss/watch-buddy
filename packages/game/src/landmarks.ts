import { addDays, type DailyHealth } from "@pulseling/engine";

/**
 * Landmarks (docs/design/39 §3): built with beans, lit by the body. Each lit day pays a few beans the next morning;
 * the vane pays once a month when heart-rate recovery got quicker.
 */
export const LANDMARKS = [
  { id: "sunflower", price: 120 },
  { id: "lantern", price: 150 },
  { id: "vane", price: 180 },
] as const;
export type LandmarkId = (typeof LANDMARKS)[number]["id"];
export const LANDMARK_BEANS = 3;
export const VANE_BEANS = 15;
export const DAYLIGHT_AT = 30;
export const MINDFUL_AT = 1;

export const landmarkOf = (item: string) => LANDMARKS.find((l) => `landmark-${l.id}` === item);

/** Whether a day lit a landmark. */
export function lit(id: LandmarkId, d: Pick<DailyHealth, "daylightMinutes" | "mindfulMinutes" | "moodLogged" | "hrRecovery">): boolean {
  switch (id) {
    case "sunflower":
      return (d.daylightMinutes ?? 0) >= DAYLIGHT_AT;
    case "lantern":
      return (d.mindfulMinutes ?? 0) >= MINDFUL_AT || d.moodLogged === true;
    case "vane":
      return typeof d.hrRecovery === "number" && d.hrRecovery > 0;
  }
}

/** Mean recovery over 30 days ending the day before `to` (needs three readings). */
function recoveryMean(history: DailyHealth[], to: string): number | undefined {
  const v = history.filter((d) => d.date < to && d.date >= addDays(to, -30) && typeof d.hrRecovery === "number").map((d) => d.hrRecovery!);
  return v.length >= 3 ? v.reduce((a, x) => a + x, 0) / v.length : undefined;
}

/** On the first of a month: this month's recovery against the month before, the gain in bpm (null: can't tell). */
export function vaneGain(history: DailyHealth[], date: string): number | null {
  if (!date.endsWith("-01")) return null;
  const now = recoveryMean(history, date);
  const before = recoveryMean(history, addDays(date, -30));
  return now === undefined || before === undefined ? null : now - before;
}
