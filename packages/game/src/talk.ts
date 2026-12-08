import { goodNight, type DailyHealth, type EchoType, type Personality } from "@pulseling/engine";
import { typeMsg } from "./text";
import { cat, lines, msg, type Msg } from "./i18n";
import { zh } from "./copy/zh";

export type ReplyId = "pet" | "cheer" | "sleep-early" | "move" | "tired";

const REPLY_IDS: ReplyId[] = ["pet", "cheer", "sleep-early", "move", "tired"];
/** The quick replies, with Chinese labels for the prototype; the server sends replyLabel() in the request's language. */
export const REPLIES: { id: ReplyId; label: string }[] = REPLY_IDS.map((id) => ({ id, label: zh[`reply.${id}`]! }));
export const replyLabel = (id: ReplyId): Msg => msg(`reply.${id}`);

export const CHATS_PER_DAY = 3;

export const replyLine = (p: Personality, id: ReplyId): Msg => msg(`reply.${id}.${p}`);

export type PromiseKind = "sleep" | "move";

export function promiseKept(kind: PromiseKind, day: DailyHealth, usual?: number): boolean {
  if (!day.worn) return false;
  if (kind === "sleep") return goodNight(day.sleepMinutes, usual);
  return (day.cardioMinutes ?? 0) + (day.strengthMinutes ?? 0) + (day.highIntensityMinutes ?? 0) >= 20 || (day.steps ?? 0) >= 10000;
}

export function promiseLine(p: Personality, kind: PromiseKind, kept: boolean): Msg {
  return msg(`promise.${kept ? "kept" : "missed"}.${p}`, { did: msg(`promise.did.${kind}`), do: msg(`promise.do.${kind}`) });
}

const weekday = (date: string): Msg => msg(`weekday.${new Date(`${date}T00:00:00Z`).getUTCDay()}`);

export interface LetterInput {
  personality: Personality;
  days: DailyHealth[];
  growth: number;
  /** Species ids caught this week. */
  captures: string[];
  bossType: EchoType;
  bossWon: boolean;
  bossAdvantage: "bossAdvantage" | "neutral" | "petAdvantage";
  nextBossType: EchoType;
  /** A known skill that beats the boss type. */
  counterHint: string | null;
  /** Expedition places it went to this week. */
  places?: string[];
  /** Spars won this week. */
  sparWins?: number;
  /** This week's challenge, if its chest opened. */
  challengeDone?: string;
  /** The squad beat the big boss this week. */
  squadWon?: boolean;
}

/** Days together that bring a "remember?" letter (docs/design/12, 时光胶囊来信). */
export const CAPSULE_DAYS = [30, 100, 365, 730, 1000];

export interface CapsuleInput {
  personality: Personality;
  /** Days together. */
  n: number;
  /** Every day so far. */
  days: (DailyHealth & { date: string })[];
  captured: number;
  /** The oldest thing it remembers, if any. */
  firstMemory: Msg | null;
}

/** Looking back over everything so far: the day you met, all the steps, the biggest day, friends caught, a memory. */
export function capsuleLetter(x: CapsuleInput): Msg {
  const worn = x.days.filter((d) => d.worn);
  const steps = worn.reduce((a, d) => a + (d.steps ?? 0), 0);
  const workouts = worn.filter((d) => (d.cardioMinutes ?? 0) + (d.strengthMinutes ?? 0) + (d.highIntensityMinutes ?? 0) >= 20).length;
  const best = [...worn].sort((a, b) => (b.steps ?? 0) - (a.steps ?? 0))[0];
  const body: Msg[] = [msg("letter.capsule.intro", { n: x.n }), msg("letter.capsule.steps", { n: x.n, steps: Math.round(steps).toLocaleString("en-US"), workouts })];
  if (best && (best.steps ?? 0) > 0) {
    const [, m, d] = best.date.split("-").map(Number);
    body.push(msg("letter.capsule.best", { m: m!, d: d!, steps: Math.round(best.steps ?? 0).toLocaleString("en-US") }));
  }
  if (x.captured > 0) body.push(msg("letter.capsule.dex", { n: x.captured }));
  if (x.firstMemory) body.push(msg("letter.capsule.memory", { memory: x.firstMemory }));
  return lines(msg(`letter.open.${x.personality}`), "", cat(...body), "", msg(`letter.close.${x.personality}`));
}

export interface MondayInput {
  personality: Personality;
  /** Last week's days, Monday to Sunday (only days since install). */
  days: (DailyHealth & { date: string })[];
  /** Growth earned over those days. */
  growth: number;
  /** Species ids caught last week. */
  captures: string[];
  /** Keepsakes found last week (surprise finds, expedition keepsakes). */
  found: number;
}

/** A night counted as a good one in the Monday letter. */
export const GOOD_NIGHT_MIN = 420;

/**
 * Monday morning's short look back at last week (Mon–Sun), in its own voice: days worn, the best day, good nights,
 * what it caught and found, how much it grew, and a warm line about the week ahead. Only adds: nothing that didn't
 * happen is mentioned. Null when no day last week was worn.
 */
export function mondayLetter(x: MondayInput): Msg | null {
  const worn = x.days.filter((d) => d.worn);
  if (!worn.length) return null;
  const best = [...worn].sort((a, b) => (b.steps ?? 0) - (a.steps ?? 0))[0]!;
  const steps = Math.round(best.steps ?? 0);
  const week = cat(
    worn.length >= 7 ? msg("letter.monday.worn.all") : msg("letter.monday.worn", { n: worn.length }),
    steps > 0 ? msg("letter.monday.best", { day: weekday(best.date), steps }) : "",
  );
  const nights = worn.filter((d) => (d.sleepMinutes ?? 0) >= GOOD_NIGHT_MIN).length;
  const g = Math.round(x.growth);
  const haul = cat(
    g > 0 ? msg("letter.monday.growth", { g }) : "",
    x.captures.length ? msg("letter.monday.caught", { list: x.captures.slice(0, 3).map((id) => msg(`species.${id}`)) }) : "",
    x.found > 0 ? msg("letter.monday.found", { n: x.found }) : "",
  );
  const body: Msg[] = [week];
  if (nights > 0) body.push(msg("letter.monday.sleep", { n: nights }));
  if (g > 0 || x.captures.length || x.found > 0) body.push(haul);
  return lines(msg(`letter.monday.open.${x.personality}`), ...body, msg(`letter.monday.close.${x.personality}`));
}

/** A weekly letter that tells the causal story: what you did → how I grew → how the boss went → what to do next. */
export function weeklyLetter(x: LetterInput): Msg {
  const worn = x.days.filter((d) => d.worn);
  const avg = (k: keyof DailyHealth) => {
    const v = worn.map((d) => d[k]).filter((n): n is number => typeof n === "number");
    return v.length ? v.reduce((a, b) => a + b, 0) / v.length : 0;
  };
  const sleep = Math.round(avg("sleepMinutes"));
  // Most people charge the watch at night; with only a night or two of sleep data, say nothing about sleep rather than guess.
  const knowsSleep = worn.filter((d) => typeof d.sleepMinutes === "number").length >= 3;
  const shortSleep = knowsSleep && sleep < 420;
  const steps = Math.round(avg("steps") / 100) * 100;
  const workouts = worn.filter((d) => (d.cardioMinutes ?? 0) + (d.strengthMinutes ?? 0) + (d.highIntensityMinutes ?? 0) >= 20);
  const best = [...worn].sort(
    (a, b) => (b.cardioMinutes ?? 0) + (b.strengthMinutes ?? 0) + (b.highIntensityMinutes ?? 0) - ((a.cardioMinutes ?? 0) + (a.strengthMinutes ?? 0) + (a.highIntensityMinutes ?? 0)),
  )[0];
  const bestSleep = [...worn].sort((a, b) => (b.sleepMinutes ?? 0) - (a.sleepMinutes ?? 0))[0];

  const week = knowsSleep
    ? msg("letter.week.sleep", { h: Math.floor(sleep / 60), m: sleep % 60, steps, workouts: workouts.length })
    : msg("letter.week", { steps, workouts: workouts.length });
  const g = Math.round(x.growth);
  let growth = x.captures.length ? msg("letter.growth.captures", { g, list: x.captures.map((id) => msg(`species.${id}`)) }) : msg("letter.growth", { g });
  // The week's adventures: where it went after your workouts, and spars won.
  if (x.places?.length) growth = cat(growth, msg("letter.places", { list: x.places.map((p) => msg(`place.${p}`)) }));
  if (x.sparWins) growth = cat(growth, msg("letter.spars", { n: x.sparWins }));
  if (x.challengeDone) growth = cat(growth, msg("letter.challenge", { name: msg(`challenge.${x.challengeDone}`) }));
  if (x.squadWon) growth = cat(growth, msg("letter.squad"));

  const type = typeMsg(x.bossType);
  let boss: Msg;
  if (x.bossWon) {
    let why: Msg | string = "";
    if (workouts.length && best) why = msg("letter.why.workout", { day: weekday(best.date) });
    else if (bestSleep && (bestSleep.sleepMinutes ?? 0) >= 450) why = msg("letter.why.sleep", { day: weekday(bestSleep.date) });
    boss = msg("letter.won", { type, why });
  } else {
    const why =
      x.bossAdvantage === "bossAdvantage"
        ? x.counterHint ? msg("letter.why.counter", { skill: msg(`skill.${x.counterHint}`) }) : msg("letter.why.counterNone")
        : shortSleep ? msg("letter.why.shortSleep") : msg("letter.why.strong");
    boss = msg("letter.lost", { type, why });
  }
  const tip = msg(shortSleep ? "letter.tip.sleep" : workouts.length < 2 ? "letter.tip.move" : "letter.tip.keep");
  return lines(msg(`letter.open.${x.personality}`), "", cat(week, growth), boss, msg("letter.next", { type: typeMsg(x.nextBossType), tip }), "", msg(`letter.close.${x.personality}`));
}
