import type { DailyHealth } from "@pulseling/engine";

/**
 * Expeditions (docs/design/07, 探险：运动完，它出门): a day with a workout of 10 minutes or more, the pet goes out that
 * night and comes back in the morning with a postcard and a keepsake from the place. Where depends on the kind of
 * workout, how rare the keepsake is on how long (10 / 30 / 60 minutes; 60 is the cap, so there's no reason to
 * overdo it). Collecting only: never battle power.
 *
 * The day's row only keeps cardio, strength and interval minutes (DayRules), so there are three places for now.
 */
export type Place = "wind-hill" | "rock-camp" | "thunder-peak";

export const PLACES: Place[] = ["wind-hill", "rock-camp", "thunder-peak"];

/** Keepsakes by place, common to rare (tier 1–3). */
export const PLACE_ITEMS: Record<Place, [string, string, string]> = {
  "wind-hill": ["hill-flower", "kite-string", "cloud-wisp"],
  "rock-camp": ["campfire-stone", "climbing-rope", "crystal-chunk"],
  "thunder-peak": ["static-fluff", "thunder-bead", "lightning-feather"],
};

/** The element each place is drawn in. */
export const PLACE_TYPE: Record<Place, string> = { "wind-hill": "flying", "rock-camp": "ground", "thunder-peak": "electric" };

export const EXPEDITION_MIN_MINUTES = 10;

export interface Expedition {
  place: Place;
  tier: 1 | 2 | 3;
  item: string;
  minutes: number;
}

/** The night's expedition after this day, or null if there was no workout long enough. Longest kind wins. */
export function expeditionFor(day: DailyHealth): Expedition | null {
  if (!day.worn) return null;
  const options: [number, Place][] = [
    [day.cardioMinutes ?? 0, "wind-hill"],
    [day.strengthMinutes ?? 0, "rock-camp"],
    [day.intervalMinutes ?? 0, "thunder-peak"],
  ];
  const [minutes, place] = options.sort((a, b) => b[0] - a[0])[0]!;
  if (minutes < EXPEDITION_MIN_MINUTES) return null;
  const tier: 1 | 2 | 3 = minutes >= 60 ? 3 : minutes >= 30 ? 2 : 1;
  return { place, tier, item: PLACE_ITEMS[place][tier - 1], minutes: Math.round(minutes) };
}
