/**
 * Things set out in the world bring wild visitors (docs/design/18, "A 摆东西引野怪"). Deterministic per user and day,
 * so the phone (during the day, from today so far) and the server (settling the day the next morning) agree.
 */
import { WILD_ROSTER, type WildSpecies } from "./encounter";
import { goodNight } from "./night";
import { createRng, type Rng } from "./rng";
import type { EchoScores, ElementType } from "./types";

/** The four places to set things out: by the fire, by the pond, by the garden, on the big rock. */
export const LURE_SPOTS = ["fire", "pond", "garden", "rock"] as const;
export type LureSpot = (typeof LURE_SPOTS)[number];

/** What each place leans to, and the world stage it opens at (the garden at 20k steps, the rock at 50k). */
export const SPOT_TYPES: Record<LureSpot, ElementType[]> = {
  fire: ["fire", "fighting"],
  pond: ["water", "shadow"],
  garden: ["grass", "ground"],
  rock: ["flying", "electric"],
};
export const SPOT_STAGE: Record<LureSpot, number> = { fire: 0, pond: 0, garden: 1, rock: 2 };
/** Things per place. */
export const SPOT_ITEMS = 2;

export interface LureItem {
  id: string;
  /** Food is eaten (one per visitor); furniture, toys and treasure stay; a keepsake is taken home by a resident of
   * the place it comes from. */
  kind: "food" | "furniture" | "toy" | "treasure" | "keepsake";
  tags: ElementType[];
  /** In heartbeat beans; none: not sold (found, given, or won). */
  price?: number;
}

export const LURE_ITEMS: LureItem[] = [
  { id: "onigiri", kind: "food", tags: ["grass", "fighting"], price: 4 },
  { id: "berry", kind: "food", tags: ["grass", "flying"], price: 3 },
  { id: "carrot", kind: "food", tags: ["ground", "grass"] },
  // the garden's other two crops (docs/design/46): not sold, grown
  { id: "radish", kind: "food", tags: ["grass", "water"] },
  { id: "beet", kind: "food", tags: ["ground", "fire"] },
  { id: "acorn", kind: "food", tags: ["ground", "shadow"], price: 3 },
  { id: "fish", kind: "food", tags: ["water", "fire"], price: 5 },
  { id: "honey", kind: "food", tags: ["flying", "electric"], price: 5 },
  { id: "blanket", kind: "furniture", tags: ["grass", "water"] },
  { id: "stool", kind: "furniture", tags: ["ground", "fighting"], price: 40 },
  { id: "pot", kind: "furniture", tags: ["fire", "fighting"], price: 50 },
  { id: "flute", kind: "toy", tags: ["flying", "electric"], price: 70 },
  { id: "mirror", kind: "toy", tags: ["shadow", "electric"] },
  { id: "cup", kind: "treasure", tags: ["dragon"] },
  // Keepsakes from the places (the acorn above is the forest's): set one out and someone from there may come for it.
  { id: "clover", kind: "keepsake", tags: ["grass"] },
  { id: "shell", kind: "keepsake", tags: ["water"] },
  { id: "star", kind: "keepsake", tags: ["electric"] },
];
export const lureItem = (id: string) => LURE_ITEMS.find((i) => i.id === id);

/** When in the day a visitor comes (hours, local). */
type Window = "day" | "evening" | "night" | "any" | "morning";
const WINDOWS: Record<Window, [number, number]> = { day: [9, 17], evening: [17, 21], night: [21, 24], any: [8, 22], morning: [6, 10] };

export interface Likes {
  /** Any one (common) or one placed at `spot` (rare); epic needs every one, at `spot`. */
  items: string[];
  /** null: anywhere. */
  spot: LureSpot | null;
  when: Window;
}

/** Each species' favourite things and place (docs/design/18, "18 只野怪喜欢什么"). */
export const LIKES: Record<string, Likes> = {
  // the garden's three each love one of its crops (docs/design/46): radish, carrot, beet
  sprout: { items: ["onigiri", "radish"], spot: "garden", when: "day" },
  puddle: { items: ["fish"], spot: "pond", when: "any" },
  spark: { items: ["pot"], spot: "fire", when: "evening" },
  zap: { items: ["honey"], spot: "rock", when: "any" },
  pebble: { items: ["acorn"], spot: "rock", when: "any" },
  knuckle: { items: ["stool"], spot: "fire", when: "day" },
  feather: { items: ["berry"], spot: "rock", when: "day" },
  murk: { items: ["mirror"], spot: "pond", when: "night" },
  wyrmling: { items: ["cup"], spot: null, when: "any" },
  thornback: { items: ["carrot"], spot: "garden", when: "day" },
  coralis: { items: ["blanket"], spot: "pond", when: "morning" },
  cinderfox: { items: ["pot"], spot: "fire", when: "night" },
  voltail: { items: ["flute"], spot: "rock", when: "evening" },
  dunemole: { items: ["acorn", "beet"], spot: "garden", when: "any" },
  brawlbit: { items: ["stool", "onigiri"], spot: "fire", when: "day" },
  skylark: { items: ["flute", "berry"], spot: "rock", when: "morning" },
  umbra: { items: ["mirror"], spot: "pond", when: "night" },
  elderwyrm: { items: ["cup", "honey", "fish"], spot: null, when: "any" },
};

export interface LureInput {
  userId: string;
  date: string;
  /** What's set out at each open place. */
  spots: Partial<Record<LureSpot, string[]>>;
  /** The day's echoes so far (or the settled day's). */
  echoes: EchoScores;
  /** 0…1: how well this week has gone (the weekly energy), for the rare and epic ones. */
  weekly: number;
  /** One in this many is shiny (64; less while a shiny event runs). */
  shinyOdds?: number;
  /** Residents of the places you've befriended: now and then one drops in at home, nothing set out needed. */
  friends?: string[];
  /** A place's keepsake → who lives there (open places only; those not yet befriended, or all once they are): one of
   * them may come for it when it's set out, and takes it home. */
  keepsakes?: Record<string, string[]>;
}

export interface Visit {
  species: string;
  spot: LureSpot;
  /** Hour it turns up (local, fractional). */
  hour: number;
  shiny: boolean;
  /** The food it ate, if any was out. */
  ate?: string;
  /** The keepsake from its home it came for, and took. */
  took?: string;
  /** What it left: beans or an item. */
  gift?: { beans: number } | { item: string };
}

const ABOVE = 0.15;
const WELL_ABOVE = 0.4;
const MAX_VISITS = 4;

const weighted = <T>(rng: Rng, items: T[], weight: (t: T) => number): T | undefined => {
  const total = items.reduce((s, t) => s + weight(t), 0);
  if (total <= 0) return undefined;
  let r = rng() * total;
  for (const t of items) {
    r -= weight(t);
    if (r < 0) return t;
  }
  return items.at(-1);
};

/** Dragons need the body all round: two types above usual (common), three well above (epic). */
function bodyFits(sp: WildSpecies, echoes: EchoScores): boolean {
  const e = (t: ElementType) => echoes[t as keyof EchoScores] ?? 0;
  if (sp.type === "dragon") {
    const vals = Object.values(echoes).filter((v): v is number => typeof v === "number");
    return sp.rarity === "epic" ? vals.filter((v) => v > WELL_ABOVE).length >= 3 : vals.filter((v) => v > ABOVE).length >= 2;
  }
  return e(sp.type) > (sp.rarity === "epic" ? WELL_ABOVE : sp.rarity === "rare" ? ABOVE : -1);
}

/** Who could come to `spot` given what's there: common if a favourite thing *or* the favourite place matches;
 * rare when a favourite thing is at the favourite place; epic when all of them are, the body fits and the week is good. */
function eligible(sp: WildSpecies, spot: LureSpot, items: string[], input: LureInput): boolean {
  const likes = LIKES[sp.id];
  if (!likes) return false;
  const atPlace = likes.spot === null || likes.spot === spot;
  const has = likes.items.filter((i) => items.includes(i));
  switch (sp.rarity) {
    case "common":
      return sp.type === "dragon" ? has.length > 0 && bodyFits(sp, input.echoes) : has.length > 0 || likes.spot === spot;
    case "rare":
      return atPlace && has.length > 0 && bodyFits(sp, input.echoes);
    default:
      return atPlace && has.length === likes.items.length && bodyFits(sp, input.echoes) && input.weekly >= 0.5;
  }
}

/**
 * The day's visitors. Each place with something out gets a chance or two (two when its types are above your usual
 * today); a visitor is drawn from those it suits, leaning to the types your day has been high in; food out is
 * eaten, one per visitor, in the order it was set out.
 */
export function dayVisits(input: LureInput, roster = WILD_ROSTER): Visit[] {
  const rng = createRng(`${input.userId}:${input.date}:lure`);
  const visits: Visit[] = [];
  const left: Partial<Record<LureSpot, string[]>> = {};
  for (const spot of LURE_SPOTS) left[spot] = [...(input.spots[spot] ?? [])];
  const echo = (t: ElementType) => Math.max(0, input.echoes[t as keyof EchoScores] ?? 0);

  for (const spot of LURE_SPOTS) {
    const items = input.spots[spot] ?? [];
    if (!items.length) continue;
    const lean = Math.max(...SPOT_TYPES[spot].map(echo));
    const chances = lean > ABOVE ? 2 : 1;
    for (let c = 0; c < chances && visits.length < MAX_VISITS; c++) {
      if (rng() >= 0.55 + 0.4 * Math.min(1, lean)) continue;
      // What's still there at this point in the day (food goes as it's eaten).
      const now = left[spot]!;
      const pool = roster.filter((sp) => eligible(sp, spot, now, input));
      const species = weighted(rng, pool, (sp) => {
        const tagged = now.some((i) => lureItem(i)?.tags.includes(sp.type)) ? 1.5 : 1;
        const rarity = sp.rarity === "common" ? 1 : sp.rarity === "rare" ? 0.5 : 0.25;
        return (1 + 2 * echo(sp.type)) * tagged * rarity;
      });
      if (!species) continue;
      const [from, to] = WINDOWS[LIKES[species.id]!.when];
      const hour = from + rng() * (to - from);
      const food = now.find((i) => lureItem(i)?.kind === "food");
      if (food) now.splice(now.indexOf(food), 1);
      const g = rng();
      const gift: Visit["gift"] = g < 0.3 ? { beans: 2 + Math.floor(rng() * 4) } : g < 0.38 ? { item: rng() < 0.15 ? "mirror" : rng() < 0.5 ? "seed" : "shell" } : undefined;
      visits.push({ species: species.id, spot, hour, shiny: rng() < 1 / (input.shinyOdds ?? 64), ...(food ? { ate: food } : {}), ...(gift ? { gift } : {}) });
    }
  }
  // Someone from a place comes for its keepsake: its own draw, so the rest of the day's is the same with or without.
  const k = createRng(`${input.userId}:${input.date}:keepsake`);
  for (const spot of LURE_SPOTS) {
    // What the day's visitors left (an acorn may have been eaten).
    for (const item of [...left[spot]!]) {
      const who = input.keepsakes?.[item] ?? [];
      if (!who.length || visits.length >= MAX_VISITS || k() >= KEEPSAKE_ODDS) continue;
      left[spot]!.splice(left[spot]!.indexOf(item), 1);
      const species = who[Math.floor(k() * who.length)]!;
      const [from, to] = WINDOWS.any;
      const hour = from + k() * (to - from);
      const gift: Visit["gift"] | undefined = k() < 0.5 ? { beans: 2 + Math.floor(k() * 3) } : undefined;
      visits.push({ species, spot, hour, shiny: false, took: item, ...(gift ? { gift } : {}) });
    }
  }
  // A befriended resident drops in, one some days: its own draw, so the rest of the day's is the same with or without.
  const friends = input.friends ?? [];
  if (friends.length && visits.length < MAX_VISITS) {
    const f = createRng(`${input.userId}:${input.date}:friend`);
    if (f() < FRIEND_ODDS) {
      const species = friends[Math.floor(f() * friends.length)]!;
      const spot: LureSpot = f() < 0.5 ? "fire" : "pond";
      const [from, to] = WINDOWS.any;
      const hour = from + f() * (to - from);
      const gift: Visit["gift"] | undefined = f() < 0.4 ? { beans: 1 + Math.floor(f() * 3) } : undefined;
      visits.push({ species, spot, hour, shiny: false, ...(gift ? { gift } : {}) });
    }
  }
  return visits.sort((a, b) => a.hour - b.hour);
}

/** How often someone from a place comes for its keepsake set out at home (each one, each day). */
export const KEEPSAKE_ODDS = 0.6;

/** How often a befriended resident drops in. */
export const FRIEND_ODDS = 0.35;

/** Heartbeat beans a day earns (docs/design/18, "货币和小店"): one per 1,000 steps (up to 15), five for a night's sleep
 * of seven hours or more, five for a workout of twenty minutes or more. */
/** How a day turns into beans; the app draws its tiles' bean bars from this too. */
export const BEAN_RULES = {
  stepsPer: 1000,
  stepsMax: 15,
  night: 5,
  workout: 5,
  workoutAt: 20,
  /** Training load (TRIMP) earns more than the flat workout beans, by tier; the best of the two counts. */
  loadTiers: [
    { at: 30, beans: 5 },
    { at: 90, beans: 8 },
    { at: 150, beans: 10 },
  ],
} as const;

/** The workout beans a day's training load earns on its own. */
export const loadBeans = (trimp?: number) => BEAN_RULES.loadTiers.reduce((b, t) => ((trimp ?? 0) >= t.at ? t.beans : b), 0 as number);

/** A day's workout minutes, the same sum everywhere (the usual day is measured the same way). */
export const workoutMinutes = (day: { cardioMinutes?: number; strengthMinutes?: number }) => (day.cardioMinutes ?? 0) + (day.strengthMinutes ?? 0);

/** `rest`: the morning's readiness was low (fitness.ts), so resting earns the workout beans too. */
export function dayBeans(day: { steps?: number; sleepMinutes?: number; cardioMinutes?: number; strengthMinutes?: number; trimp?: number }, usualSleep?: number, rest = false): number {
  const steps = Math.min(BEAN_RULES.stepsMax, Math.floor((day.steps ?? 0) / BEAN_RULES.stepsPer));
  const sleep = goodNight(day.sleepMinutes, usualSleep) ? BEAN_RULES.night : 0;
  const flat = rest || workoutMinutes(day) >= BEAN_RULES.workoutAt ? BEAN_RULES.workout : 0;
  const workout = Math.max(flat, loadBeans(day.trimp));
  return steps + sleep + workout;
}

/** Hearts to befriend a species for good (captured: in the dex, its skill learned). */
export const HEARTS_TO_CAPTURE = 3;
