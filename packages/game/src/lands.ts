/**
 * The four places a trip goes to, to walk around in (docs/design/35, boards ㊲–㊸). The first trip that arrives
 * opens its place; after that the boat at the dock goes there any time, for nothing. Each has three residents: met
 * there, a heart for each day you greet one, three befriend it (in the dex, its skill learned) — the same as a visitor
 * at home. And each has one thing to pick up a day: the same keepsake the trip brought back.
 */
import { DESTS, destOf, type Dest } from "./trip";
import type { GameState } from "./state";

export const LANDS: Dest[] = DESTS.map((d) => d.id);

export const LAND_RESIDENTS: Record<Dest, readonly string[]> = {
  meadow: ["leafcat", "sproutbug", "tit"],
  forest: ["capybara", "startapir", "squirrel"],
  seaside: ["dolphin", "emberrat", "wavedolphin"],
  mountain: ["frostdeer", "snowfox", "moth"],
};

export const landOf = (species: string): Dest | undefined => LANDS.find((l) => LAND_RESIDENTS[l].includes(species));

/** The places open, oldest first. Saves from before them: as many as trips finished, in the order they're offered. */
export function openLands(s: GameState): Dest[] {
  return s.world.lands ?? LANDS.slice(0, Math.min(LANDS.length, s.world.trips ?? 0));
}

export const landOpen = (s: GameState, land: string) => openLands(s).includes(land as Dest);

/** A trip arrived: its place opens. */
export function openLand(s: GameState, land: Dest) {
  const open = openLands(s);
  s.world.lands = open.includes(land) ? open : [...open, land];
}

/** Greeted today. */
export const greetedToday = (s: GameState, species: string) => s.world.greeted?.date === s.today && s.world.greeted.ids.includes(species);

/** Today's keepsake from a place picked up. */
export const gatheredToday = (s: GameState, land: string) => s.world.gathered?.date === s.today && s.world.gathered.lands.includes(land);

/** The keepsake each place gives: the trip's souvenir. */
export const landItem = (land: Dest) => destOf(land)!.souvenir;

/** Residents befriended (three hearts): they drop in at home now and then. */
export const residentFriends = (s: GameState) =>
  LANDS.flatMap((l) => LAND_RESIDENTS[l]).filter((sp) => (s.world.hearts[sp] ?? 0) >= 3 && s.dex[sp]?.captured);

/** Each open place's keepsake → who might come home for it: its residents not yet befriended, or all of them once
 * they are (engine lure.ts). The phone builds the same from the view's lands. */
export function keepsakeGuests(s: GameState): Record<string, string[]> {
  const out: Record<string, string[]> = {};
  for (const l of LANDS) {
    if (!landOpen(s, l)) continue;
    const all = LAND_RESIDENTS[l];
    const left = all.filter((sp) => !s.dex[sp]?.captured);
    out[landItem(l)] = [...(left.length ? left : all)];
  }
  return out;
}
