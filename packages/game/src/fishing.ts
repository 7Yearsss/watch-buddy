/**
 * Night fishing (board ㊽): the rod goes down at the pond while it sleeps and the morning tap reels it in. The night's
 * sleep sets what bites: seven hours or more than usual, one tier up; more deep sleep than usual, one more; to bed at
 * the usual time, twice the chance of the rare one. No sleep data (no watch): a small fish all the same. The first of
 * each kind goes into the tank in the room; the rest come out as fish, to eat or set out.
 */
import { createRng, type DailyHealth } from "@pulseling/engine";
import type { GameState } from "./state";

export const FISH: { id: string; tier: number }[] = [
  { id: "minnow", tier: 0 },
  { id: "carp", tier: 0 },
  { id: "perch", tier: 1 },
  { id: "trout", tier: 1 },
  { id: "koi", tier: 2 },
  { id: "puffer", tier: 2 },
  { id: "eel", tier: 2 },
  { id: "moonfish", tier: 3 },
];
const RARE = 0.04;
const median = (v: number[]) => {
  if (!v.length) return undefined;
  const a = [...v].sort((x, y) => x - y);
  const m = a.length >> 1;
  return a.length % 2 ? a[m]! : (a[m - 1]! + a[m]!) / 2;
};
const BED_WINDOW = 30;

export interface Rod {
  /** The morning it can be reeled in. */
  date: string;
  tier: number;
  fish: string;
  reeled?: boolean;
  /** Reeled, and the first of its kind. */
  first?: boolean;
}

/** What last night's sleep put on the hook. `history`: the days before, for what's usual. */
export function nightCatch(userId: string, morning: string, night: DailyHealth, history: DailyHealth[]): Pick<Rod, "tier" | "fish"> {
  const recent = history.filter((d) => d.worn).slice(-28);
  const usual = (k: "sleepMinutes" | "deepSleepRatio" | "bedtimeMinutes") => median(recent.map((d) => d[k]).filter((v): v is number => typeof v === "number"));
  let tier = 0;
  const sleep = night.sleepMinutes;
  if (typeof sleep === "number" && sleep > 0) {
    const us = usual("sleepMinutes");
    if (sleep >= 420 || (us !== undefined && sleep > us + 15)) tier++;
    const deep = night.deepSleepRatio;
    const ud = usual("deepSleepRatio");
    if (typeof deep === "number" && ud !== undefined && deep > ud * 1.05) tier++;
  }
  const roll = (k: string) => createRng(`${userId}:${morning}:fish:${k}`)();
  const ub = usual("bedtimeMinutes");
  const onTime = typeof night.bedtimeMinutes === "number" && ub !== undefined && Math.abs(night.bedtimeMinutes - ub) <= BED_WINDOW;
  if (tier >= 1 && roll("rare") < RARE * (onTime ? 2 : 1)) return { tier: 3, fish: "moonfish" };
  const pool = FISH.filter((f) => f.tier === tier);
  return { tier, fish: pool[Math.floor(roll("which") * pool.length)]!.id };
}

/** Into the tank if it's the first of its kind, otherwise a fish in the pocket. */
export function reel(s: GameState) {
  const rod = s.world.rod;
  if (!rod || rod.reeled) return;
  const tank = (s.world.tank ??= []);
  rod.reeled = true;
  rod.first = !tank.includes(rod.fish);
  if (rod.first) tank.push(rod.fish);
  else s.world.pocket.fish = (s.world.pocket.fish ?? 0) + 1;
}
