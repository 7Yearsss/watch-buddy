import {
  addDays,
  adultOptions,
  bossMatchup,
  bossTypeForWeek,
  levelOf,
  TYPICAL_DAY_GROWTH,
  conditionMultiplier,
  daysBetween,
  effectiveness,
  getSkill,
  stageThreshold,
  SUPER,
  defaultLoadout,
  dayBeans,
  dayVisits,
  HEARTS_TO_CAPTURE,
  LURE_ITEMS,
  LURE_SPOTS,
  lureItem,
  SPOT_ITEMS,
  SPOT_STAGE,
  type LureSpot,
  type Stat,
  type Visit,
  evolutionStatus,
  evolve,
  hatch,
  isBossDay,
  knownSkills,
  lifestyleAffinity,
  petTypes,
  processDay,
  friendSnapshot,
  runFriendBattle,
  runSpar,
  type SparTactic,
  rollEncounter,
  runDailyTrial,
  runWeeklyBoss,
  prepCharges,
  usualSleep,
  goodNight,
  readiness,
  REST_BELOW,
  VO2_STEP,
  VO2_BEANS,
  guideOf,
  guideMet,
  weekKept,
  GUIDE_BEANS,
  isSunday,
  chargeOf,
  DUPLICATE_BEANS,
  echoRanking,
  giftKind,
  giftSkills,
  adultForm,
  bondLevel,
  bondReward,
  openForms,
  starCap,
  upgradeRarity,
  nextEarnedRarity,
  type BondReward,
  stepsOf,
  type GiftKind,
  pickWeakness,
  weaknessFill,
  weekStart,
  validateLoadout,
  weeklyEnergy,
  weeklyEnergyFraction,
  WILD_ROSTER,
  wildSpecies,
  type AdultVariant,
  type BattleResult,
  type DailyHealth,
  type DayResult,
  type EchoScores,
  type EchoType,
  type ElementType,
  type HatchFacts,
  type Matchup,
  type PetState,
  type Rarity,
  type SkillId,
  type Starter,
  type Tactic,
} from "@pulseling/engine";
import { activeConfig, eventsOn, flag } from "./config";
import { speciesMsg, stageAsName, typeMsg } from "./text";
import { itemIdFromName, itemMsg, ITEMS, pickSurprise, TREASURE_ITEMS, type IdleMove, type Surprise } from "./surprise";
import { expeditionFor, PLACE_ITEMS, type Expedition } from "./expedition";
import { collectMail, endTrip, startTrip, type Dest, type Mail, type Trip } from "./trip";
import { nightCatch, reel as reelIn, type Rod } from "./fishing";
import { gatheredToday, greetedToday, keepsakeGuests, LAND_RESIDENTS, landItem, landOpen, residentFriends } from "./lands";
import { bump as bumpNeeds, CATCH_MOOD, comeHome, FOOD_FULL, goOut, OutingRefusal, stroke, type Needs, type Outing, type Return } from "./outing";
import { CHALLENGE_GROWTH, CHALLENGE_ITEMS, stepChallenge, type Challenge } from "./challenge";
import { badges } from "./badges";
import { landmarkOf, LANDMARKS, LANDMARK_BEANS, lit as landmarkLit, vaneGain, VANE_BEANS } from "./landmarks";
import { checkMilestones, FREEZE_MAX, FREEZE_PRICE, seedMilestones, type Milestone } from "./streak";
import { restDay, restingOn, restTouches, type Rest } from "./rest";
import { beaconDay, snowDay } from "./season";
import { plusMonth } from "./plus";
import { fits, furnitureOf, FURNITURE_EACH_MAX, roomCare, roomSlots, STARTER_ROOM } from "./room";
import { firstWish, pickWish, wishKept, wishResultLine, wishReward, WISH_GROWTH, type Wish } from "./wish";
import { CAPSULE_DAYS, capsuleLetter, CHATS_PER_DAY, mondayLetter, promiseKept, promiseLine, replyLabel, replyLine, weeklyLetter, type PromiseKind, type ReplyId } from "./talk";
import { asMsg, asMsgOrNull, LOCALES, lines, msg, raw, t, type Msg } from "./i18n";
import { markPower, powerMark, type PowerMark } from "./power";


/** Two quiet mornings, then the third has something (docs/design/56 §2). */
export const QUIET_MORNINGS = 2;
/** Surprises that change tomorrow (or are a first), so they count as news on their own. */
const TOMORROW_KINDS = new Set<Surprise["kind"]>(["guest", "treasure", "meteor", "weather", "move"]);

export interface BattleReport {
  date: string;
  opponentName: string;
  opponentType: string | null;
  opponentRarity?: Rarity;
  shiny?: boolean;
  result: BattleResult;
}

export interface MorningReport {
  date: string;
  sleepMinutes?: number;
  trial: BattleReport;
  encounter: boolean;
  captured: boolean;
  newSpecies: boolean;
  newSkill?: SkillId;
  /** Mornings without a wild monster get one small surprise. */
  surprise?: Surprise;
  /** Today's optional wish, if the pet has one. */
  wish?: Wish;
  /** Yesterday's wish, checked against yesterday's data. */
  wishResult?: Wish;
  /** A treasure chest that opened this morning (item id). */
  treasure?: { item: string; growth: number };
  /** Back from last night's expedition (after a workout): where, and the keepsake. */
  expedition?: Expedition;
  /** The week's challenge chest opened this morning (its keepsake). */
  challengeChest?: { item: string; growth: number };
  /** Why this morning's encounter was different (meteor, kept wish, guest, weather, an event). */
  boosts: Msg[];
}

/** One gift from a growth step (docs/design/33): what it was, and the habit it followed. */
export interface GiftReport {
  date: string;
  kind: GiftKind;
  /** The habit that ran highest in the days before it. */
  echo: EchoType;
  /** skill: the skill, its stars after this gift, and whether it was new. */
  skill?: SkillId;
  stars?: number;
  learned?: boolean;
  /** item: the item, and the beans it became when the book already had it. */
  item?: string;
  beans?: number;
  /** skill gift still to choose: the options (one is taken when the next morning comes and none was chosen). Gone once chosen. */
  options?: { skill: SkillId; echo: EchoType; learn: boolean }[];
}

/** This week's weakness (docs/design/31): the habit that makes the boss easier, and how full its gauge is. */
export interface WeaknessReport {
  echo: EchoType;
  /** 0–1 */
  fill: number;
}

export interface BossReport extends BattleReport {
  matchup: Matchup;
  weakness?: WeaknessReport;
}

export interface DexEntry {
  seen: string;
  captured?: string;
  shiny?: boolean;
  /** How it joined: beaten in the morning trial, a visitor at home, greeted out in a place, or hatched from a trip egg. */
  how?: "beat" | "visit" | "greet" | "egg";
}

export interface GameState {
  version: 1;
  userId: string;
  /** Prototype only: which simulated persona generates the data. The server ignores it. */
  persona?: string;
  installDate: string;
  /** The next calendar day to be lived. */
  today: string;
  history: DailyHealth[];
  pet: PetState;
  facts: HatchFacts;
  results: DayResult[];
  qualities: number[];
  dex: Record<string, DexEntry>;
  learned: SkillId[];
  daysSinceEncounter: number;
  /** Mornings in a row with nothing new and nothing that changes tomorrow (docs/design/56 §2): at two, the next surprise is a guest or a chest. */
  quietMornings?: number;
  lastEchoes: EchoScores;
  morning: MorningReport | null;
  boss: BossReport | null;
  bosses: BossReport[];
  loadout: SkillId[] | null;
  tactic: Tactic;
  /** All game text is stored as copy keys + params (i18n.ts), never as finished sentences. */
  feed: { date: string; text: Msg; kind: "evolve" | "rarity" | "capture" | "boss" | "info" }[];
  /** Pulseling Plus trial. Free players get everything that matters for growth; Plus adds AI talk and letters (06). */
  trial: "none" | "active";
  letters: { date: string; text: Msg; read: boolean }[];
  chat: { date: string; used: number; log: { from: "me" | "pet"; text: Msg; date: string }[] };
  promises: { kind: PromiseKind; due: string; kept?: boolean }[];
  /** Things the pet remembers, newest first. */
  memories: { date: string; text: Msg }[];
  /** Only in saves from before freemium (decision 68), when the pet hibernated without a trial. Paid back as a gift. */
  hibernatedDays: number;
  /** A line the pet wants to say first thing (e.g. about a kept promise). */
  pendingLine: Msg | null;
  /** Watch-sized version of pendingLine. */
  pendingShort: Msg | null;
  surprises: Surprise[];
  /** Collection book: item id → count. */
  collection: Record<string, number>;
  moves: IdleMove[];
  friendBattles: { date: string; friendId: string; won: boolean; charge: number; attack?: SparTactic }[];
  /** This week's challenge (one theme for everyone; four days beating your usual open a chest). */
  challenge: Challenge | null;
  /** Weeks (Mondays) whose squad boss reward this player has taken. */
  raidClaims: string[];
  /** The second companion (docs/design/02, 第二只伙伴): grows on the same days; `pet` is whichever is out front. */
  partner: PetState | null;
  /** An earned badge worn as a title (friends see it). */
  title: string | null;
  /** The little pixel thing it wears on its head (null: nothing). */
  topper: string | null;
  /** Bond (docs/design/55) of the pet out front: null before it grows up. */
  bond: Bond | null;
  /** The Bond of the companion behind (swapped with `bond` when they change places). */
  partnerBond?: Bond | null;
  /** Each form it has had and the day it got there, oldest first (the pet page's album). */
  album: { stage: string; variant: string | null; form?: string | null; date: string }[];
  /** Fruit saved from the watch game, to feed on the phone; and today's feeds. */
  snacks: number;
  fed: { date: string; n: number };
  /** Friends' news this player has cheered (keys), and cheers this pet has had. */
  cheered: string[];
  cheers: number;
  /** Friends who waved at this pet (newest first, one per friend per day): their pets come to the hill, waving. */
  waves: { from: string; date: string }[];
  /** Weeks (their Mondays) already checked against the guidelines, newest first. */
  guideWeeks?: string[];
  /** Weeks (Mondays) kept: KEEP_DAYS days that helped a ring, or saved by a freeze; newest first (docs/design/39 §2.1). */
  guideKept?: string[];
  /** How many weeks ever closed all four rings. */
  guideMet?: number;
  /** Freezes held (bought in the shop): one keeps a missed week from breaking the run. */
  freezes?: number;
  /** Milestones reached, oldest first: each gets a balloon on its morning (§2.2). */
  milestones?: Milestone[];
  /** Resting (ill or away, §5.1): the run and the boss wait; null or absent when not. */
  rest?: Rest | null;
  /** Rests that ended, newest first: their weeks stay skipped by the run. */
  restSpans?: { from: string; to: string }[];
  /** The day it last came back from a rest (the welcome). */
  restBack?: string;
  /** The month Plus last gave its gift (docs/design/40 §3). */
  plusMonth?: string;
  /** Whether the player allowed the pet's words to be written by a third-party AI (App Review 5.1.2(i)): absent = not asked yet. */
  aiOk?: boolean;
  /** This winter's snowballs (docs/design/39 §6.1). */
  snow?: { winter: string; balls: number };
  /** The week this player last added lights to the shared lighthouse, and how many (§6.3). */
  beacon?: { week: string; mine: number };
  /** Best cardio fitness (VO2max) seen so far; beating it by VO2_STEP earns VO2_BEANS. */
  vo2Best?: number;
  /** Friends who came to look round the island (newest first; one a day each). */
  callers?: { from: string; date: string }[];
  /** "friendId:date" for each wave this player sent, so it's once per friend per day. */
  waved: string[];
  /** "friendId:monday" for each week's walk-together ring this player has taken the reward from. */
  togetherClaims: string[];
  /** The real sky where the player is, sent by the phone for the coming morning (no location, just the kind). */
  sky: { date: string; kind: SkyKind } | null;
  /** The day of the last fruit-catching game (once a day, on the watch) and the most ever caught. */
  played: string | null;
  bestCatch: number;
  /** Fruit fed to the pet, ever (the Fruit Lover badge). */
  fruitEaten?: number;
  /** The standing tactic friends meet when they spar with this pet (set on the phone; stays until changed). */
  defence: SparTactic;
  /** What its owner calls it; friends see this. Null until named (then the stage name stands in). */
  petName: string | null;
  /** The weekly boss waits all day for a tap on the watch; unfought by night, it resolves on its own (no charge). */
  bossPending: { date: string; type: EchoType } | null;
  /** Growth steps (docs/design/33): steps already opened, whether the last gift was an item (the next is then never one), and this morning's gifts. */
  steps: { done: number; pity: boolean };
  gifts: GiftReport[];
  /** Daily wishes, newest first. */
  wishes: Wish[];
  /** Effects queued for one specific morning's encounter roll. */
  tomorrow: { date: string; luck?: "wish" | "meteor"; guest?: string; weather?: EchoType } | null;
  /** Treasure maps waiting to open. */
  treasures: { opensOn: string }[];
  /** Which config version settled which days: one entry each time the version changes, so a replay can use the same one. */
  configLog: { from: string; version: string }[];
  /** The small world's things (docs/design/14): the pocket, what's put down, the garden, today's dug mounds. */
  world: WorldState;
  /** Where this week's 战力 count started (power.ts). */
  powerMark?: PowerMark;
}

export type DayInput = Omit<DailyHealth, "date">;

/**
 * Bond (默契, docs/design/55): growth after it grew up, read as a ladder (engine bond.ts). `from` is its total growth
 * when it became adult; `seen` the levels reached so far (one a morning at most, so a big day or an old save still
 * celebrates them one by one); `look` the look picked when it grew up, which opens first.
 */
export interface Bond {
  from: number;
  seen: number;
  look: string;
}

/** The engine numbers of the config this call runs under (see withConfig). */
const E = () => activeConfig().engine;

/** A new game from the Health history read at install (28 days, possibly all unworn if access was denied). */
export function createGame(input: { userId: string; starter: Starter; installDate: string; history: DailyHealth[]; persona?: string }): GameState {
  const { userId, starter, installDate, history, persona } = input;
  const { pet, facts } = hatch({ id: userId, starter, date: installDate, history }, E());
  return {
    version: 1,
    userId,
    persona,
    installDate,
    today: installDate,
    history,
    pet,
    facts,
    results: [],
    qualities: [],
    dex: {},
    learned: [],
    // The first morning after hatching always meets a wild creature (decision 70).
    daysSinceEncounter: E().encounter.pityDays,
    lastEchoes: {},
    morning: null,
    boss: null,
    bosses: [],
    loadout: null,
    tactic: "balanced",
    feed: [{ date: installDate, text: msg("feed.hatched"), kind: "info" }],
    trial: "none",
    letters: [],
    chat: { date: installDate, used: 0, log: [] },
    promises: [],
    memories: [],
    hibernatedDays: 0,
    pendingLine: null,
    pendingShort: null,
    surprises: [],
    collection: {},
    moves: [],
    friendBattles: [],
    defence: "guard",
    petName: null,
    challenge: null,
    raidClaims: [],
    partner: null,
    title: null,
    played: null,
    bestCatch: 0,
    sky: null,
    togetherClaims: [],
    cheered: [],
    cheers: 0,
    waves: [],
    waved: [],
    snacks: 0,
    fed: { date: installDate, n: 0 },
    album: [{ stage: "baby", variant: null, date: installDate }],
    topper: null,
    bond: null,
    partnerBond: null,
    bossPending: null,
    steps: { done: 0, pity: false },
    gifts: [],
    wishes: [firstWish(installDate)],
    tomorrow: null,
    treasures: [],
    configLog: [{ from: installDate, version: activeConfig().version }],
    world: newWorld(),
  };
}

export const dayNumber = (s: GameState) => daysBetween(s.installDate, s.today);

/** Days together worth celebrating. */
export const MILESTONES = [7, 30, 100, 200, 365, 500, 730, 1000];

export function status(s: GameState) {
  return evolutionStatus(s.pet, s.history, addDays(s.today, -1), E());
}

export function currentLoadout(s: GameState): SkillId[] {
  if (s.loadout && validateLoadout(s.pet, s.loadout, knownSkills(s.pet, s.learned)) === null) return s.loadout;
  return defaultLoadout(s.pet);
}

export const condition = (s: GameState) => conditionMultiplier(s.qualities.slice(-3), E());

function bump(s: GameState, before: PetState) {
  if (s.pet.stage === "adult" && before.stage !== "adult") s.bond = { from: s.pet.totalGrowth, seen: 0, look: adultForm(s.pet)! };
  if (s.pet.stage !== before.stage) s.album = [...(s.album ?? []), { stage: s.pet.stage, variant: s.pet.adultVariant ?? null, form: s.pet.adultForm ?? null, date: s.today }];
  if (s.pet.stage !== before.stage)
    s.feed.unshift({ date: s.today, text: s.pet.stage === "juvenile" ? msg("feed.evolve.juvenile") : msg("feed.evolve.adult", { variant: msg(`variant.${s.pet.adultVariant ?? "pure"}`) }), kind: "evolve" });
  if (s.pet.rarity !== before.rarity) s.feed.unshift({ date: s.today, text: msg("feed.rarity", { rarity: msg(`rarity.${s.pet.rarity}`) }), kind: "rarity" });
}

/** Live one day with the given data, then run the next morning: encounter, daily trial and (on boss days) the weekly boss. */
/** Foes stand at the pet's level of a week ago (docs/design/49 §B): a week of living well shows as easier fights. */
export function foeLevel(s: GameState): number {
  const week = s.results.slice(-7).reduce((n, r) => n + r.gain, 0);
  return levelOf(s.pet.totalGrowth - week);
}

/**
 * The weekly boss stands where an ordinary player would be this many days after hatching (docs/design/49 §C3): above
 * that it's easier, below it harder. Losing costs nothing.
 */
export function bossLevel(s: GameState, date: string): number {
  return levelOf(TYPICAL_DAY_GROWTH * Math.max(0, daysBetween(s.installDate, date)));
}

export function liveDay(prev: GameState, input: DayInput): GameState {
  const s: GameState = structuredClone(prev);
  const date = s.today;
  const day: DailyHealth = { ...input, date };
  const version = activeConfig().version;
  if (s.configLog.at(-1)?.version !== version) s.configLog.push({ from: date, version });
  const before = s.pet;
  markPower(s);

  if (s.bossPending) resolveBoss(s, 0);
  const settled = processDay(s.pet, day, s.history, { active: true }, E());
  // The companion lives the same day (same data, its own growth), before the day joins the history.
  if (s.partner) s.partner = processDay(s.partner, day, s.history, { active: true }, E()).pet;
  const step = stepChallenge(s.challenge, day, s.history);
  s.challenge = step.challenge;
  s.history.push(day);
  shakeFruit(s, day, addDays(date, 1));
  s.pendingLine = null;
  s.pendingShort = null;
  for (const p of s.promises) {
    if (p.due !== date || p.kept !== undefined) continue;
    p.kept = promiseKept(p.kind, day, usualSleep(s.history, date));
    s.pendingLine = promiseLine(s.pet.personality, p.kind, p.kept);
    s.pendingShort = msg(p.kept ? "promise.kept.short" : "promise.missed.short");
    if (p.kept) {
      remember(s, msg(`memory.${p.kind}`));
      addGrowth(s, PROMISE_GROWTH);
    }
  }
  s.pet = settled.pet;
  s.results.push(settled.result);
  if (settled.result.worn) s.qualities.push(settled.result.quality);

  // Yesterday's wish: optional, so only keeping it changes anything.
  const wish = s.wishes.find((w) => w.date === date && w.kept === undefined);
  if (wish) {
    wish.kept = wishKept(wish, day);
    if (wish.kept) {
      wish.reward = wishReward(s.userId, wish);
      addGrowth(s, WISH_GROWTH);
      if (wish.reward === "luck") queueFor(s, addDays(date, 1), { luck: "wish" });
      const line = wishResultLine(wish);
      s.pendingShort ??= line.short;
      s.feed.unshift({ date: addDays(date, 1), text: line.text, kind: "info" });
    }
  }

  const st = evolutionStatus(s.pet, s.history, date, E());
  if (st.auto) s.pet = evolve(s.pet, st, st.auto, date);
  bump(s, before);

  const morning = addDays(date, 1);
  s.today = morning;

  const recent7 = s.history.slice(-7);
  const aff7 = lifestyleAffinity(recent7, E());
  const aff14 = lifestyleAffinity(s.history.slice(-14), E());
  // Effects queued by yesterday's events: a lucky morning (meteor / kept wish), a guest, or weather.
  const fx = s.tomorrow?.date === morning ? s.tomorrow : null;
  if (s.tomorrow && s.tomorrow.date <= morning) s.tomorrow = null;
  const boosts: Msg[] = [];
  const guest = fx?.guest ? WILD_ROSTER.find((sp) => sp.id === fx.guest) : undefined;
  const events = eventsOn(morning);
  const chanceBoost = (fx?.luck ? 2 : 1) * events.reduce((m, e) => m * (e.effect.encounterChance ?? 1), 1);
  const shinyBoost = events.reduce((m, e) => m * Math.max(1, e.effect.shinyBoost ?? 1), 1);
  const rollCfg =
    chanceBoost !== 1 || shinyBoost !== 1
      ? { ...E(), encounter: { ...E().encounter, chance: Math.min(0.9, E().encounter.chance * chanceBoost), shinyOdds: Math.max(4, E().encounter.shinyOdds / shinyBoost) } }
      : E();
  const affinity = { ...aff7 };
  for (const t of [fx?.weather, ...events.map((e) => e.effect.weather)]) if (t) affinity[t] = (affinity[t] ?? 0) + 1.5;
  const rolled = guest
    ? { species: guest, shiny: false }
    : rollEncounter(
        {
          userId: s.userId,
          date: morning,
          daysSinceLastEncounter: s.daysSinceEncounter,
          affinity,
          echoes: settled.result.echoes,
          weeklyEnergyFraction: weeklyEnergyFraction(weeklyEnergy(s.results, date), E()),
          dragonEligible: adultOptions(aff7, aff14, E()).find((o) => o.variant === "dragon")!.met,
        },
        rollCfg,
      );
  // The morning guarantee (docs/design/56 §2): after two quiet mornings an old face steps aside for a surprise.
  const encounter = rolled && !guest && (s.quietMornings ?? 0) >= QUIET_MORNINGS && s.dex[rolled.species.id]?.seen && !rolled.shiny ? null : rolled;
  if (guest) boosts.push(msg("boost.guest"));
  else if (fx?.luck) boosts.push(msg("boost.luck", { why: msg(`luck.${fx.luck}`) }));
  if (!guest && fx?.weather) boosts.push(msg("boost.weather", { type: typeMsg(fx.weather) }));
  if (!guest) for (const e of events) boosts.push(raw(e.text));
  s.daysSinceEncounter = encounter ? 0 : s.daysSinceEncounter + 1;
  s.lastEchoes = settled.result.echoes;

  const trial = runDailyTrial(s.pet, { userId: s.userId, date: morning, wild: encounter?.species ?? null, foeLevel: foeLevel(s), recentQualities: s.qualities.slice(-3), loadout: currentLoadout(s), tactic: s.tactic, prep: bossPrep(s, morning) }, E());
  let newSpecies = false;
  let newSkill: SkillId | undefined;
  if (encounter) {
    const id = encounter.species.id;
    const entry = (s.dex[id] ??= { seen: morning });
    if (trial.captured) {
      if (!entry.captured) {
        entry.captured = morning;
        entry.how = "beat";
        newSpecies = true;
        if (!s.learned.includes(encounter.species.teaches)) {
          s.learned.push(encounter.species.teaches);
          newSkill = encounter.species.teaches;
        }
        s.feed.unshift({ date: morning, text: msg("feed.capture", { name: speciesMsg(id) }), kind: "capture" });
      }
      if (encounter.shiny) entry.shiny = true;
    }
  }
  // The day's visitors to what was set out, and the beans the day earned (docs/design/18).
  settleVisits(s, dayVisits({ userId: s.userId, date, spots: s.world.spots, echoes: settled.result.echoes, weekly: weeklyEnergyFraction(weeklyEnergy(s.results, date), E()), shinyOdds: rollCfg.encounter.shinyOdds, friends: residentFriends(s), keepsakes: keepsakeGuests(s) }), date, morning);
  // A low-readiness morning (engine fitness.ts): resting that day earns the workout beans too.
  const ready = readiness(s.history.filter((d) => d.date < date));
  s.world.beans += dayBeans(day, usualSleep(s.history, date), !!ready && ready.score < REST_BELOW);
  restDay(s);
  closeGuideWeeks(s, date);
  vo2Record(s, day.vo2Max);
  landmarkDay(s, day);
  gardenDay(s, day, date, morning);
  if (day.worn) {
    snowDay(s, day, date, usualSleep(s.history, date));
    beaconDay(s, day, date, usualSleep(s.history, date));
  }
  plusMonth(s, worldStage(s), roomOf(s.world));
  settleBond(s);
  checkMilestones(s);
  // Last night's rod: one left unreeled is brought in now, and tonight's goes down.
  if (s.world.rod && !s.world.rod.reeled) reelIn(s);
  s.world.rod = { date: morning, ...nightCatch(s.userId, morning, day, s.history.filter((d) => d.date < date)) };

  let surprise: Surprise | undefined;
  let newItem = false;
  if (!encounter) {
    const uncapturedTypes = [...new Set(WILD_ROSTER.filter((sp) => !s.dex[sp.id]?.captured).map((sp) => sp.type as EchoType))].filter((t) => t !== ("dragon" as string));
    const guestCandidates = WILD_ROSTER.filter((sp) => sp.type !== "dragon" && !s.dex[sp.id]?.captured).map((sp) => sp.id);
    surprise = pickSurprise({ userId: s.userId, date: morning, pet: s.pet, echoes: settled.result.echoes, history: s.history, uncapturedTypes, recent: s.surprises.slice(0, 3), moves: s.moves, lastMoveDate: s.surprises.find((x) => x.kind === "move")?.date, guestCandidates, treasurePending: s.treasures.length > 0, due: (s.quietMornings ?? 0) >= QUIET_MORNINGS });
    newItem = !!surprise.item && !s.collection[surprise.item];
    s.surprises.unshift(surprise);
    s.surprises = s.surprises.slice(0, 30);
    if (surprise.item) s.collection[surprise.item] = (s.collection[surprise.item] ?? 0) + 1;
    if (surprise.move) {
      s.moves.push(surprise.move);
      s.feed.unshift({ date: morning, text: msg("surprise.move.feed", { move: msg(`move.${surprise.move}`) }), kind: "info" });
    }
    const next = addDays(morning, 1);
    if (surprise.kind === "meteor") queueFor(s, next, { luck: "meteor" });
    if (surprise.guest) queueFor(s, next, { guest: surprise.guest });
    if (surprise.weather) queueFor(s, next, { weather: surprise.weather });
    if (surprise.opensOn) s.treasures.push({ opensOn: surprise.opensOn });
  }

  let treasure: MorningReport["treasure"];
  const chest = s.treasures.find((t) => t.opensOn <= morning);
  if (chest) {
    s.treasures = s.treasures.filter((t) => t !== chest);
    const item = TREASURE_ITEMS[hashStr(`${s.userId}:${morning}:treasure`) % TREASURE_ITEMS.length]!;
    s.collection[item] = (s.collection[item] ?? 0) + 1;
    addGrowth(s, TREASURE_GROWTH);
    treasure = { item, growth: TREASURE_GROWTH };
    s.feed.unshift({ date: morning, text: msg("feed.treasure", { item: itemMsg(item), n: TREASURE_GROWTH }), kind: "info" });
  }

  // Four days of the week beat its usual: the chest opens this morning.
  let challengeChest: MorningReport["challengeChest"];
  if (step.finished) {
    const item = CHALLENGE_ITEMS[step.challenge.kind];
    s.collection[item] = (s.collection[item] ?? 0) + 1;
    addGrowth(s, CHALLENGE_GROWTH);
    challengeChest = { item, growth: CHALLENGE_GROWTH };
    s.feed.unshift({ date: morning, text: msg("feed.challenge", { name: msg(`challenge.${step.challenge.kind}`), item: itemMsg(item) }), kind: "info" });
  }

  // After a workout it went out for the night; back now with a keepsake.
  const expedition = expeditionFor(day) ?? undefined;
  if (expedition) {
    const first = !Object.keys(s.collection).some((id) => PLACE_ITEMS_FLAT.has(id) && placeOf(id) === expedition.place);
    s.collection[expedition.item] = (s.collection[expedition.item] ?? 0) + 1;
    s.feed.unshift({ date: morning, text: msg("feed.expedition", { place: msg(`place.${expedition.place}`), item: itemMsg(expedition.item) }), kind: "info" });
    if (first) remember(s, msg("memory.expedition", { place: msg(`place.${expedition.place}`) }));
  }

  const todayWish = pickWish(s.userId, morning, s.history, s.wishes);
  if (todayWish) {
    s.wishes.unshift(todayWish);
    s.wishes = s.wishes.slice(0, 30);
  }
  // Days together: a few round numbers become memories and something it says first thing.
  const together = daysBetween(s.installDate, morning);
  if (MILESTONES.includes(together)) {
    remember(s, msg("memory.together", { n: together }));
    s.pendingLine = msg("line.together", { n: together });
    s.pendingShort = msg("short.together", { n: together });
  }
  // A few of them also bring a letter looking back over everything so far.
  if (CAPSULE_DAYS.includes(together)) {
    addLetter(s, morning, capsuleLetter({
        personality: s.pet.personality,
        n: together,
        days: s.history.filter((d) => d.date >= s.installDate),
        captured: Object.values(s.dex).filter((e) => e.captured).length,
        firstMemory: s.memories.at(-1)?.text ?? null,
      }));
  } else if (isMonday(morning) && together >= 7) {
    // Every Monday a short look back at last week (Mon–Sun), once a full week has been lived together and some day of
    // it was worn. A capsule letter that morning already looks back, so it takes the day (one letter a day).
    const from = addDays(morning, -7);
    const days = s.history.filter((d) => d.date >= from && d.date < morning);
    const letter = mondayLetter({
      personality: s.pet.personality,
      days,
      growth: s.results.filter((r) => r.date >= from && r.date < morning).reduce((a, r) => a + r.gain, 0),
      captures: Object.entries(s.dex).filter(([, e]) => e.captured && e.captured >= from && e.captured < morning).map(([id]) => id),
      found: s.surprises.filter((x) => x.item && x.date >= from && x.date < morning).length + days.filter((d) => expeditionFor(d)).length,
    });
    if (letter) addLetter(s, morning, letter);
  }

  // The morning guarantee (docs/design/56 §2): something you've never seen, or something that changes tomorrow.
  const somethingNew = newSpecies || (!!encounter && s.dex[encounter.species.id]?.seen === morning) || newItem || !!treasure || !!challengeChest || s.bossPending?.date === morning || (!!surprise && TOMORROW_KINDS.has(surprise.kind));
  s.quietMornings = somethingNew ? 0 : (s.quietMornings ?? 0) + 1;

  s.morning = {
    surprise,
    expedition,
    challengeChest,
    wish: todayWish ?? undefined,
    wishResult: wish,
    treasure,
    boosts,
    date: morning,
    sleepMinutes: day.sleepMinutes,
    encounter: !!encounter,
    captured: trial.captured,
    newSpecies,
    newSkill,
    trial: {
      date: morning,
      opponentName: trial.opponent.name,
      opponentType: trial.opponent.types[0] ?? null,
      opponentRarity: encounter?.species.rarity,
      shiny: encounter?.shiny,
      result: trial.result,
    },
  };

  if (isBossDay(morning, s.pet.hatchedOn) && !restingOn(s, morning)) {
    const type = bossTypeForWeek(s.userId, morning);
    s.bossPending = { date: morning, type };
    s.feed.unshift({ date: morning, text: msg("feed.boss.arrived", { type: typeMsg(type) }), kind: "boss" });
  }

  settleSteps(s, morning);
  return s;
}

/**
 * Every 30 growth is a step and each step opens a gift (docs/design/33): a skill (new, or one more star) or an item
 * for the book. What it is follows the last seven days; only the kind is
 * luck. After an item the next one is never an item. Idempotent: it only opens steps not opened yet.
 */
function settleSteps(s: GameState, date: string) {
  // A skill gift nobody chose from yesterday takes its first option.
  for (const g of s.gifts) if (g.options) applySkill(s, g, g.options[0]!);
  s.gifts = [];
  const due = Math.min(3, stepsOf(s.pet.totalGrowth) - s.steps.done);
  s.steps.done = stepsOf(s.pet.totalGrowth);
  const days = s.results.slice(-7).map((r) => r.echoes);
  const ranking = echoRanking(days);
  for (let i = 0; i < due; i++) {
    const roll = (hashStr(`${s.userId}:${date}:step:${s.steps.done - due + i}`) % 10000) / 10000;
    let kind = giftKind(roll, s.steps.pity);
    const echo = ranking[0]!;
    const gift: GiftReport = { date, kind, echo };
    if (kind === "skill") {
      const options = giftSkills(ranking, knownSkills(s.pet, s.learned), s.pet.skillStars ?? {}, starCap(s.bond?.seen ?? 0));
      if (!options.length) {
        kind = "item";
        gift.kind = "item";
      } else if (options.length > 1 && !s.gifts.some((g) => g.options)) {
        // One choice a morning; a second skill gift the same morning takes its first option.
        gift.options = options;
        gift.echo = options[0]!.echo;
      } else {
        applySkill(s, gift, options[0]!);
      }
    }
    if (kind === "item") {
      const pool = ITEMS[echo];
      const fresh = pool.filter((id) => !s.collection[id]);
      if (fresh.length) {
        gift.item = fresh[hashStr(`${s.userId}:${date}:item:${i}`) % fresh.length]!;
      } else {
        gift.item = pool[hashStr(`${s.userId}:${date}:item:${i}`) % pool.length]!;
        gift.beans = DUPLICATE_BEANS;
        s.world.beans += DUPLICATE_BEANS;
      }
      s.collection[gift.item] = (s.collection[gift.item] ?? 0) + 1;
    }
    s.steps.pity = kind === "item";
    s.gifts.push(gift);
  }
}

/** A skill gift lands: the skill is learned, or gains a star when it is known by now. */
function applySkill(s: GameState, gift: GiftReport, pick: { skill: SkillId; echo: EchoType }) {
  delete gift.options;
  gift.skill = pick.skill;
  gift.echo = pick.echo;
  if (!knownSkills(s.pet, s.learned).includes(pick.skill)) {
    s.learned.push(pick.skill);
    gift.learned = true;
    gift.stars = 0;
  } else {
    const stars = Math.min(starCap(s.bond?.seen ?? 0), (s.pet.skillStars?.[pick.skill] ?? 0) + 1);
    s.pet = { ...s.pet, skillStars: { ...s.pet.skillStars, [pick.skill]: stars } };
    gift.learned = false;
    gift.stars = stars;
  }
}

/** Beans a Bond rarity step gives instead when rarity can't go any higher. */
export const BOND_TOP_BEANS = 30;

/** What reaching Bond `level` gives this pet: a rarity step that can't happen (at the top, or had) is beans instead. */
export function bondRewardFor(s: Pick<GameState, "pet">, level: number): BondReward {
  const reward = bondReward(level);
  if (reward.kind !== "rarity") return reward;
  const p = s.pet;
  return p.rarityUpgrades.includes("bond") || !nextEarnedRarity(p.rarity, p.hatchRarity) ? { kind: "beans", n: BOND_TOP_BEANS } : reward;
}

/** What a Bond reward is called (bond.reward.*). */
export function bondRewardMsg(r: BondReward): Msg {
  return r.kind === "rarity" || r.kind === "title" ? msg(`bond.reward.${r.kind}`) : msg(`bond.reward.${r.kind}`, { n: r.n });
}

/**
 * Bond (docs/design/55): one level a morning at most, each giving what bondReward says. Looks and stars are read from
 * `seen` (formsOpen, starCap) and the title from the badge, so only rarity and beans change anything here.
 */
function settleBond(s: GameState) {
  const b = s.bond;
  if (!b || s.pet.stage !== "adult" || bondLevel(s.pet.totalGrowth - b.from) <= b.seen) return;
  const level = ++b.seen;
  const reward = bondRewardFor(s, level);
  if (reward.kind === "rarity") s.pet = upgradeRarity(s.pet, "bond");
  if (reward.kind === "beans") s.world.beans += reward.n;
  s.feed.unshift({ date: s.today, text: msg("feed.bond", { n: level, reward: bondRewardMsg(reward) }), kind: "evolve" });
}

/** The adult looks it can wear now (the one it wears among them), in the order they opened; empty before adult. */
export const formsOpen = (s: GameState): string[] =>
  s.bond && s.pet.stage === "adult" ? openForms(s.pet.adultVariant ?? "pure", s.bond.look, s.bond.seen) : [];

/** Wear another of its open looks (docs/design/55). Anything not open changes nothing. */
export function setForm(prev: GameState, form: string): GameState {
  if (!formsOpen(prev).includes(form) || prev.pet.adultForm === form) return prev;
  return { ...prev, pet: { ...prev.pet, adultForm: form } };
}

/** Choose one of this morning's skill gift options. Anything else (no such option, already chosen) changes nothing. */
export function pickGift(prev: GameState, skill: string): GameState {
  const i = prev.gifts.findIndex((g) => g.options?.some((o) => o.skill === skill));
  if (i < 0) return prev;
  const s: GameState = structuredClone(prev);
  const gift = s.gifts[i]!;
  applySkill(s, gift, gift.options!.find((o) => o.skill === skill)!);
  return s;
}

const PLACE_ITEMS_FLAT =new Set(Object.values(PLACE_ITEMS).flat());
const placeOf = (item: string) => (Object.entries(PLACE_ITEMS) as [string, string[]][]).find(([, items]) => items.includes(item))?.[0];

const WAKE_GIFT = 15;
const TREASURE_GROWTH = 10;

/** Extra growth from gifts (wake-up, wishes, treasure); never pushes past the current evolution threshold. */
function addGrowth(s: GameState, n: number) {
  const t = stageThreshold(s.pet.stage, E());
  s.pet.progress = t ? Math.min(t.threshold, s.pet.progress + n) : s.pet.progress;
  s.pet.totalGrowth += n;
}

/** Queue an effect for one morning's encounter roll, merging with anything already queued for that morning. */
function queueFor(s: GameState, date: string, fx: Omit<NonNullable<GameState["tomorrow"]>, "date">) {
  s.tomorrow = { ...(s.tomorrow?.date === date ? s.tomorrow : {}), ...fx, date };
}

function hashStr(str: string): number {
  let h = 2166136261;
  for (let i = 0; i < str.length; i++) h = Math.imul(h ^ str.charCodeAt(i), 16777619);
  return h >>> 0;
}

export type TrialInvite = "talk" | "letter" | "evolve";

/**
 * When to gently invite a free player to try Plus (06): the first time it "wants to talk" (day 3), the first weekly
 * letter, and the day of the first evolution. Never a wall: free play goes on either way. Clients show it as a card
 * the player can put away, at most once every 3 days.
 */
export function trialInvite(s: GameState): TrialInvite | null {
  if (s.trial === "active") return null;
  const yesterday = addDays(s.today, -1);
  if (s.pet.stage === "juvenile" && s.feed.some((f) => f.kind === "evolve" && f.date >= yesterday)) return "evolve";
  if (s.letters.length === 1 && s.letters[0]!.date >= yesterday) return "letter";
  // A/B (06): first invitation on day 3 or day 6. Flag "firstInviteDay", built-in day 3.
  if (dayNumber(s) === flag("firstInviteDay", s.userId, 3)) return "talk";
  return null;
}

/** Start the Plus trial. A save from the hibernation era gets the days it slept back as a small gift. */
export function startTrial(prev: GameState): GameState {
  const s: GameState = structuredClone(prev);
  s.trial = "active";
  if (s.hibernatedDays > 0) {
    addGrowth(s, WAKE_GIFT);
    s.pendingLine = msg("line.wake", { n: s.hibernatedDays });
    s.pendingShort = msg("short.wake");
    s.feed.unshift({ date: s.today, text: msg("feed.wake", { n: WAKE_GIFT }), kind: "info" });
    s.hibernatedDays = 0;
  }
  return s;
}

const isMonday = (date: string) => new Date(`${date}T00:00:00Z`).getUTCDay() === 1;

function remember(s: GameState, text: Msg) {
  s.memories.unshift({ date: s.today, text });
  s.memories = s.memories.slice(0, 12);
}

export const chatsLeft = (s: GameState) => (s.chat.date === s.today ? CHATS_PER_DAY - s.chat.used : CHATS_PER_DAY);

/** One of the day's three short exchanges. Promises are checked against the data of the day they were made for. */
export function chat(prev: GameState, reply: ReplyId): GameState {
  if (chatsLeft(prev) <= 0) return prev;
  const s: GameState = structuredClone(prev);
  if (s.chat.date !== s.today) s.chat = { date: s.today, used: 0, log: s.chat.log };
  s.chat.used++;
  s.chat.log.push({ from: "me", text: replyLabel(reply), date: s.today }, { from: "pet", text: replyLine(s.pet.personality, reply), date: s.today });
  s.chat.log = s.chat.log.slice(-30);
  if (reply === "sleep-early") s.promises.push({ kind: "sleep", due: s.today });
  if (reply === "move") s.promises.push({ kind: "move", due: addDays(s.today, 1) });
  if (reply === "tired") remember(s, msg("memory.tired"));
  s.promises = s.promises.slice(-10);
  return s;
}

export function readLetter(prev: GameState, date: string): GameState {
  return { ...prev, letters: prev.letters.map((l) => (l.date === date ? { ...l, read: true } : l)) };
}

export function setTarget(prev: GameState, target: AdultVariant | undefined): GameState {
  return { ...prev, pet: { ...prev.pet, target } };
}

export function chooseEvolution(prev: GameState, variant: AdultVariant, form?: string): GameState {
  const s = structuredClone(prev);
  const before = s.pet;
  const date = addDays(s.today, -1);
  s.pet = evolve(s.pet, evolutionStatus(s.pet, s.history, date, E()), variant, date, form);
  bump(s, before);
  return s;
}

export function setLoadout(prev: GameState, loadout: SkillId[], tactic: Tactic): GameState {
  return { ...prev, loadout, tactic };
}

export function nextBossType(s: GameState): EchoType {
  return bossTypeForWeek(s.userId, s.today);
}

/**
 * The weakness for the boss of `type` on `date`: picked from the week before this one (so it stays fixed all week),
 * filled by the seven days up to yesterday. Derived from the settled results, so nothing needs storing.
 */
export function weaknessOn(s: GameState, type: EchoType, date: string): WeaknessReport & { days: number[] } {
  const ws = weekStart(date);
  const between = (from: string, to: string) => s.results.filter((r) => r.date >= from && r.date < to);
  const echo = pickWeakness(type, between(addDays(ws, -7), ws));
  const week = between(addDays(date, -7), date);
  const fill = weaknessFill(echo, week);
  const days = Array.from({ length: 7 }, (_, i) => {
    const d = addDays(date, i - 7);
    return Math.max(0, Math.min(1, s.results.find((r) => r.date === d)?.echoes[echo] ?? 0));
  });
  return { echo, fill, days };
}

export const ROSTER = WILD_ROSTER;

/** Friend battles auto-bring a counter skill when you know one (there's no loadout screen on the watch). */
export function counterLoadout(s: GameState, foe: ElementType[]): SkillId[] {
  const base = currentLoadout(s);
  if (petTypes(s.pet).some((t) => effectiveness(t, foe) > 1)) return base;
  const counter = s.learned.find((id) => effectiveness(getSkill(id).type, foe) >= SUPER);
  if (!counter || base.includes(counter)) return base;
  const loadout = base.map((id, i) => (i === base.length - 1 ? counter : id));
  return validateLoadout(s.pet, loadout, knownSkills(s.pet, s.learned)) === null ? loadout : base;
}

/** Fight the weekly boss now. `charge` is the watch tap (0–1). Also writes the weekly letter, which talks about the result. */
export function fightBoss(prev: GameState, charge: number): GameState {
  const s: GameState = structuredClone(prev);
  resolveBoss(s, charge);
  return s;
}

/** The three charges for a boss on `date` (board ㊿), from the worn days before it. */
export const bossPrep = (s: GameState, date: string) => prepCharges(s.results.filter((r) => r.worn && r.date < date).map((r) => r.echoes));

/** Beans every weekly boss win brings (about a day and a half of walking, docs/design/18). */
export const BOSS_BEANS = 30;

function resolveBoss(s: GameState, charge: number) {
  const pending = s.bossPending;
  if (!pending) return;
  const { date, type } = pending;
  s.bossPending = null;
  // The weakness is one of the three charges now (counted more against this boss), not a gauge of its own.
  const { echo } = weaknessOn(s, type, date);
  const { opponent, result } = runWeeklyBoss(s.pet, { userId: s.userId, date, type, foeLevel: bossLevel(s, date), recentQualities: s.qualities.slice(-3), loadout: currentLoadout(s), tactic: s.tactic, charge, prep: bossPrep(s, date), weak: chargeOf(echo) }, E());
  s.boss = { date, opponentName: opponent.name, opponentType: type, result, matchup: bossMatchup(type, petTypes(s.pet)), weakness: { echo, fill: 0 } };
  s.bosses.unshift(s.boss);
  const won = result.winner === "a";
  // The gold cup (it brings dragons, docs/design/18) is only ever won from a weekly boss: one, if there isn't one yet.
  const cups = (s.world.pocket.cup ?? 0) + Object.values(s.world.spots).flat().filter((i) => i === "cup").length + s.world.placed.filter((p) => p.item === "cup").length;
  if (won && cups === 0) s.world.pocket.cup = 1;
  // Every win pays, not just the first: the beans go to the island (furniture, landmarks).
  if (won) s.world.beans += BOSS_BEANS;
  s.feed.unshift({ date, text: won ? msg("feed.boss.won", { type: typeMsg(type), n: BOSS_BEANS }) : msg("feed.boss.lost", { type: typeMsg(type) }), kind: "boss" });
  if (s.today === date) s.pendingShort = msg(won ? "short.boss.won" : "short.boss.lost");
  const weekStart = addDays(date, -7);
  const counter = s.learned.find((id) => effectiveness(getSkill(id).type, [type]) >= SUPER);
  addLetter(s, date, weeklyLetter({
      personality: s.pet.personality,
      days: s.history.filter((d) => d.date >= weekStart && d.date < date),
      growth: s.results.filter((r) => r.date >= weekStart && r.date < date).reduce((a, r) => a + r.gain, 0),
      captures: Object.entries(s.dex).filter(([, e]) => e.captured && e.captured > weekStart).map(([id]) => id),
      bossType: type,
      bossWon: won,
      bossAdvantage: s.boss.matchup,
      nextBossType: bossTypeForWeek(s.userId, addDays(date, 1)),
      counterHint: counter ?? null,
      places: [...new Set(s.history.filter((d) => d.date >= weekStart && d.date < date).map((d) => expeditionFor(d)?.place).filter((p): p is NonNullable<typeof p> => !!p))],
      sparWins: s.friendBattles.filter((b) => b.won && b.date >= weekStart && b.date < date).length,
      challengeDone: s.challenge?.done && s.challenge.week >= weekStart ? s.challenge.kind : undefined,
      squadWon: s.raidClaims.some((w) => w >= weekStart),
    }));
}

/** Letters are known by their date, so a second one the same day joins the first as one unread letter. */
function addLetter(s: GameState, date: string, text: Msg) {
  const same = s.letters.findIndex((l) => l.date === date);
  if (same >= 0) {
    const [old] = s.letters.splice(same, 1);
    s.letters.unshift({ date, read: false, text: lines(old!.text, "", text) });
    return;
  }
  s.letters.unshift({ date, read: false, text });
  s.feed.unshift({ date, text: msg("feed.letter"), kind: "info" });
}

/** What a friend's pet looks like to the server: saved after each settled day, read when someone challenges it. */
export interface FriendPetSnapshot {
  pet: PetState;
  learned: SkillId[];
  loadout: SkillId[] | null;
  tactic: Tactic;
  qualities: number[];
}

export const snapshotOf = (s: GameState): FriendPetSnapshot => ({ pet: s.pet, learned: s.learned, loadout: s.loadout, tactic: s.tactic, qualities: s.qualities.slice(-3) });

export const foughtFriendToday = (s: GameState, id: string) => s.friendBattles.some((b) => b.friendId === id && b.date === s.today);

/** Challenge a friend's snapshot. Both sides auto-bring a counter skill (there's no loadout screen on the watch). */
export function fightFriend(prev: GameState, friend: { id: string; name: string }, other: FriendPetSnapshot, charge: number): { state: GameState; report: BattleReport } {
  const s: GameState = structuredClone(prev);
  const theirs = { ...prev, pet: other.pet, learned: other.learned, loadout: other.loadout, tactic: other.tactic } as GameState;
  const snap = friendSnapshot(friend.id, s.today, other.pet, { loadout: counterLoadout(theirs, petTypes(s.pet)), tactic: other.tactic, recentQualities: other.qualities }, E());
  const result = runFriendBattle(s.pet, { userId: s.userId, date: s.today, loadout: counterLoadout(s, petTypes(other.pet)), tactic: s.tactic, recentQualities: s.qualities.slice(-3), charge }, snap, E());
  const won = result.winner === "a";
  s.friendBattles.unshift({ date: s.today, friendId: friend.id, won, charge });
  s.friendBattles = s.friendBattles.slice(0, 60);
  // A friend's name is their own text: passed through as is, never translated.
  s.feed.unshift({ date: s.today, text: msg(won ? "feed.friend.won" : "feed.friend.lost", { name: friend.name }), kind: "info" });
  s.pendingShort = msg(won ? "short.friend.won" : "short.friend.lost", { name: friend.name });
  return { state: s, report: { date: s.today, opponentName: friend.name, opponentType: petTypes(other.pet)[0] ?? null, result } };
}

/** Spar v2 against a friend's snapshot: tactic guess, equalised build, grudge. Both sides auto-bring a counter skill. */
export function sparFriend(
  prev: GameState,
  /** Their pet's name: one string (the owner's own name for it), or the same name in every language (its stage name). */
  friend: { id: string; name: Parameters<typeof raw>[0] },
  other: FriendPetSnapshot & { defence: SparTactic },
  attack: SparTactic,
  charge: number,
  grudge: number,
): { state: GameState; report: BattleReport & { guess: "a" | "b" | null } } {
  const s: GameState = structuredClone(prev);
  const theirs = { ...prev, pet: other.pet, learned: other.learned, loadout: other.loadout, tactic: other.tactic } as GameState;
  const snap = { ...friendSnapshot(friend.id, s.today, other.pet, { loadout: counterLoadout(theirs, petTypes(s.pet)), tactic: other.tactic, recentQualities: other.qualities }, E()), defence: other.defence };
  const result = runSpar(s.pet, { userId: s.userId, date: s.today, loadout: counterLoadout(s, petTypes(other.pet)), tactic: s.tactic, recentQualities: s.qualities.slice(-3), charge, attack, grudge }, snap, E());
  const won = result.winner === "a";
  s.friendBattles.unshift({ date: s.today, friendId: friend.id, won, charge, attack });
  s.friendBattles = s.friendBattles.slice(0, 60);
  // kept as a message, so the feed says the name in whichever language it's read in
  const name = raw(friend.name);
  s.feed.unshift({ date: s.today, text: msg(won ? "feed.friend.won" : "feed.friend.lost", { name }), kind: "info" });
  s.pendingShort = msg(won ? "short.friend.won" : "short.friend.lost", { name });
  const { guess, ...battle } = result;
  return { state: s, report: { date: s.today, opponentName: t(name), opponentType: petTypes(other.pet)[0] ?? null, result: battle, guess } };
}

export const setDefence = (prev: GameState, defence: SparTactic): GameState => ({ ...prev, defence });

/** Wear an earned badge as a title, or null to take it off. Unearned badges are ignored. */
export function setTitle(prev: GameState, id: string | null): GameState {
  if (id !== null && !badges(prev).some((b) => b.id === id && b.progress >= 1)) return prev;
  return { ...prev, title: id };
}

/** Head toppers, unlocked one per earned badge in this order. Looks only. New ones only ever go on the end, so the
 * ones a player already has never change. */
export const TOPPERS = ["leaf", "flower", "bow", "star", "party", "crown", "halo", "antenna", "sun-visor", "nightcap", "flower-crown", "detective"];
export const toppersUnlocked = (s: GameState) => TOPPERS.slice(0, badges(s).filter((b) => b.progress >= 1).length);

/** Wear an unlocked topper, or none (null). */
export function setTopper(prev: GameState, id: string | null): GameState {
  if (id !== null && !toppersUnlocked(prev).includes(id)) return prev;
  return { ...prev, topper: id };
}

/** Active days (in total, never reset) before a second companion can be adopted. */
export const PARTNER_ACTIVE_DAYS = 30;

/** Starters the second companion can be: the two the player didn't pick. Empty once there's a partner or too early. */
export function partnerChoices(s: GameState): Starter[] {
  if (s.partner || s.pet.activeDays < PARTNER_ACTIVE_DAYS) return [];
  return (["grass", "water", "fire"] as Starter[]).filter((x) => x !== s.pet.starter);
}

/** Adopt the second companion: it hatches today and grows on the same days from now on. */
export function adoptPartner(prev: GameState, starter: Starter): GameState {
  if (!partnerChoices(prev).includes(starter)) return prev;
  const s: GameState = structuredClone(prev);
  s.partner = hatch({ id: `${s.userId}:partner`, starter, date: s.today, history: s.history }, E()).pet;
  s.feed.unshift({ date: s.today, text: msg("feed.partner"), kind: "evolve" });
  remember(s, msg("memory.partner"));
  return s;
}

/** Swap which companion is out front (on the watch, in fights). Its own skills are used, so the loadout resets. */
export function swapPartner(prev: GameState): GameState {
  if (!prev.partner) return prev;
  const s: GameState = structuredClone(prev);
  [s.pet, s.partner] = [s.partner!, s.pet];
  [s.bond, s.partnerBond] = [s.partnerBond ?? null, s.bond];
  s.loadout = null;
  s.powerMark = powerMark(s);
  return s;
}

export const RAID_GROWTH = 25;
/** Keepsakes from squad bosses, one per boss type. */
export const RAID_ITEM = "squad-banner";

/** The squad beat this week's boss: everyone takes the reward once (a banner and growth). */
export function claimRaid(prev: GameState, week: string): GameState {
  if (prev.raidClaims.includes(week)) return prev;
  const s: GameState = structuredClone(prev);
  s.raidClaims = [week, ...s.raidClaims].slice(0, 20);
  s.collection[RAID_ITEM] = (s.collection[RAID_ITEM] ?? 0) + 1;
  addGrowth(s, RAID_GROWTH);
  s.feed.unshift({ date: s.today, text: msg("feed.raid"), kind: "boss" });
  remember(s, msg("memory.raid"));
  return s;
}

/** One friend gift a day per friend; about one in GIFT_RARE_ODDS is a treasure instead of an everyday find. */
export const GIFT_RARE_ODDS = 16;

/** What `sender` gives `receiverId` on `date`: a find of the sender's own type, sometimes a treasure. Fixed per day. */
export function giftFor(sender: GameState, receiverId: string, date: string): { item: string; rare: boolean } {
  const h = hashStr(`${sender.userId}:${receiverId}:${date}:gift`);
  if (h % GIFT_RARE_ODDS === 0) return { item: TREASURE_ITEMS[(h >>> 8) % TREASURE_ITEMS.length]!, rare: true };
  const type = (petTypes(sender.pet)[0] ?? sender.pet.starter) as keyof typeof ITEMS;
  const list = ITEMS[type] ?? ITEMS.grass;
  return { item: list[(h >>> 8) % list.length]!, rare: false };
}

/** What can be given to a friend from the pocket instead of the day's gift: food (crops, fish, berries…), seeds and
 * the places' keepsakes. It arrives in their pocket, to eat, plant or set out. */
export const POCKET_GIFTS: { has(item: string): boolean } = { has: (item) => WORLD_FOODS.includes(item) || ["seed", "acorn", "clover", "shell", "star"].includes(item) };

/** Give a friend something from the pocket (the gift itself is stored by the server). */
export function giveFromPocket(prev: GameState, item: string): GameState {
  if (!POCKET_GIFTS.has(item)) throw new WorldRefusal("unknown_item");
  if (!prev.world.pocket[item]) throw new WorldRefusal("not_in_pocket");
  const s: GameState = structuredClone(prev);
  s.world.pocket[item] -= 1;
  if (!s.world.pocket[item]) delete s.world.pocket[item];
  return s;
}

/** A friend's gift unwrapped: into the collection book, and a line in the feed; a thing for the world goes into the
 * pocket too, to use. */
export function openGift(prev: GameState, gift: { item: string; from: Parameters<typeof raw>[0] }): GameState {
  const s: GameState = structuredClone(prev);
  s.collection[gift.item] = (s.collection[gift.item] ?? 0) + 1;
  if (POCKET_GIFTS.has(gift.item)) s.world.pocket[gift.item] = (s.world.pocket[gift.item] ?? 0) + 1;
  s.feed.unshift({ date: s.today, text: msg("feed.gift", { name: raw(gift.from), item: itemMsg(gift.item) }), kind: "info" });
  return s;
}

/** Remember a cheer this player sent, so each piece of news is cheered once. */
export function noteCheer(prev: GameState, key: string): GameState {
  if (prev.cheered.includes(key)) return prev;
  return { ...prev, cheered: [key, ...prev.cheered].slice(0, 100) };
}

/** A friend cheered this pet's news: counted, and a line in the feed. */
export function receiveCheer(prev: GameState, from: Parameters<typeof raw>[0]): GameState {
  const s: GameState = structuredClone(prev);
  s.cheers = (s.cheers ?? 0) + 1;
  s.feed.unshift({ date: s.today, text: msg("feed.cheer", { name: raw(from) }), kind: "info" });
  s.feed = s.feed.slice(0, 200);
  return s;
}

/** Waves stay on the hill for today and yesterday. */
export const WAVE_DAYS = 2;

/** This player waved at a friend (once per friend per day); waving back also sends their wave off the hill. */
export function sendWave(prev: GameState, friendId: string): GameState {
  const key = `${friendId}:${prev.today}`;
  const s: GameState = structuredClone(prev);
  if (!s.waved.includes(key)) s.waved = [key, ...s.waved].slice(0, 100);
  s.waves = s.waves.filter((w) => w.from !== friendId);
  return s;
}

/** A friend waved at this pet: they come to visit the hill (one per friend per day). */
export function receiveWave(prev: GameState, fromId: string, name: Parameters<typeof raw>[0]): GameState {
  if (prev.waves.some((w) => w.from === fromId && w.date === prev.today)) return prev;
  const s: GameState = structuredClone(prev);
  s.waves = [{ from: fromId, date: s.today }, ...s.waves.filter((w) => w.from !== fromId)].slice(0, 30);
  s.feed.unshift({ date: s.today, text: msg("feed.wave", { name: raw(name) }), kind: "info" });
  s.feed = s.feed.slice(0, 200);
  return s;
}

/** A friend came to look round the island: a line in the feed, once a day each. */
export function receiveCaller(prev: GameState, fromId: string, name: Parameters<typeof raw>[0]): GameState {
  if ((prev.callers ?? []).some((c) => c.from === fromId && c.date === prev.today)) return prev;
  const s: GameState = structuredClone(prev);
  s.callers = [{ from: fromId, date: s.today }, ...(s.callers ?? []).filter((c) => c.from !== fromId)].slice(0, 30);
  s.feed.unshift({ date: s.today, text: msg("feed.caller", { name: raw(name) }), kind: "info" });
  s.feed = s.feed.slice(0, 200);
  return s;
}

/** Waves still on the hill today (from today or yesterday). */
export const wavesNow = (s: GameState, since: string) => s.waves.filter((w) => w.date >= since);

/** The keepsake for closing a walk-together ring with a friend. */
export const TOGETHER_ITEM = "friend-band";
export const TOGETHER_GROWTH = 10;

/** Take this week's walk-together reward with one friend (once per friend per week): a band and some growth. */
export function claimTogether(prev: GameState, key: string, friendName: Parameters<typeof raw>[0]): GameState {
  if (prev.togetherClaims.includes(key)) return prev;
  const s: GameState = structuredClone(prev);
  s.togetherClaims = [key, ...s.togetherClaims].slice(0, 60);
  s.collection[TOGETHER_ITEM] = (s.collection[TOGETHER_ITEM] ?? 0) + 1;
  addGrowth(s, TOGETHER_GROWTH);
  s.feed.unshift({ date: s.today, text: msg("feed.together", { name: raw(friendName) }), kind: "info" });
  return s;
}

/** Real weather (docs/design/12, 真实天气): the phone sends only what kind of sky it is. */
export type SkyKind = "clear" | "cloudy" | "rain" | "snow" | "storm";
export const SKY_KINDS: SkyKind[] = ["clear", "cloudy", "rain", "snow", "storm"];
/** Which wild type the sky brings out, like the weather surprise. */
export const SKY_TYPE: Record<SkyKind, EchoType> = { clear: "fire", cloudy: "flying", rain: "water", snow: "shadow", storm: "electric" };

/** The sky for the coming morning (the one the next settled day opens). A weather surprise already queued wins. */
export function setSky(prev: GameState, kind: SkyKind): GameState {
  const s: GameState = structuredClone(prev);
  const morning = addDays(s.today, 1);
  s.sky = { date: morning, kind };
  if (!(s.tomorrow?.date === morning && s.tomorrow.weather)) queueFor(s, morning, { weather: SKY_TYPE[kind] });
  return s;
}

/** A kept promise (sleep early, move tomorrow) is worth a little growth. */
export const PROMISE_GROWTH = 2;

/** Said goodnight tonight: a promise to sleep well, checked against tonight's data like the chat one. */
export const saidGoodnight = (s: GameState) => s.promises.some((p) => p.kind === "sleep" && p.due === s.today);

export function goodnight(prev: GameState): GameState {
  if (saidGoodnight(prev)) return prev;
  const s: GameState = structuredClone(prev);
  s.promises = [...s.promises, { kind: "sleep" as const, due: s.today }].slice(-10);
  return s;
}

export const SNACKS_PER_ROUND = 5;
/** Walking shakes fruit down: one for every FRUIT_STEPS of a worn day, at most a day's feeds, kept for the next morning. */
export const FRUIT_STEPS = 3000;

function shakeFruit(s: GameState, day: DailyHealth, morning: string) {
  const n = day.worn ? Math.min(FEEDS_PER_DAY, Math.floor((day.steps ?? 0) / FRUIT_STEPS), SNACKS_MAX - (s.snacks ?? 0)) : 0;
  if (n <= 0) return;
  s.snacks = (s.snacks ?? 0) + n;
  s.feed.unshift({ date: morning, text: msg("feed.fruit", { n }), kind: "info" });
}
export const SNACKS_MAX = 15;
export const FEEDS_PER_DAY = 3;
export const SNACK_GROWTH = 1;

/** Feeds left today (each takes a snack). */
export const feedsLeft = (s: GameState) => (s.snacks > 0 ? Math.min(s.snacks, FEEDS_PER_DAY - (s.fed?.date === s.today ? s.fed.n : 0)) : 0);

/** Feed it one snack: a bite of growth, a few times a day. */
export function feedSnack(prev: GameState, now = Date.now()): GameState {
  if (feedsLeft(prev) <= 0) return prev;
  const s: GameState = structuredClone(prev);
  s.snacks -= 1;
  s.fed = { date: s.today, n: (s.fed?.date === s.today ? s.fed.n : 0) + 1 };
  s.fruitEaten = (s.fruitEaten ?? 0) + 1;
  addGrowth(s, SNACK_GROWTH);
  bumpNeeds(s, now, { full: FOOD_FULL });
  return s;
}

/** The fruit game: one 10-second round a day. Catch at least CATCH_GOAL for a find of its type. */
export const CATCH_GOAL = 8;
/** More than a 10-second round can drop. */
export const CATCH_MAX = 20;

export interface CatchResult {
  item: string | null;
  growth: number;
  best: boolean;
}

/** Score today's round: a little growth for every two caught, a find at the goal, a new best remembered. */
export function playCatch(prev: GameState, caught: number, now = Date.now()): { state: GameState; result: CatchResult } {
  if (prev.played === prev.today) return { state: prev, result: { item: null, growth: 0, best: false } };
  const s: GameState = structuredClone(prev);
  const n = Math.max(0, Math.min(CATCH_MAX, Math.round(caught)));
  s.played = s.today;
  bumpNeeds(s, now, { mood: CATCH_MOOD });
  const best = n > s.bestCatch;
  if (best) s.bestCatch = n;
  const growth = Math.floor(n / 2);
  if (growth) addGrowth(s, growth);
  // Some of the catch is kept as snacks for the phone.
  s.snacks = Math.min(SNACKS_MAX, (s.snacks ?? 0) + Math.min(SNACKS_PER_ROUND, n));
  let item: string | null = null;
  if (n >= CATCH_GOAL) {
    const type = (petTypes(s.pet)[0] ?? s.pet.starter) as keyof typeof ITEMS;
    const list = ITEMS[type] ?? ITEMS.grass;
    item = list[hashStr(`${s.userId}:${s.today}:catch`) % list.length]!;
    s.collection[item] = (s.collection[item] ?? 0) + 1;
  }
  s.feed.unshift({ date: s.today, text: item ? msg("feed.catch.item", { n, item: itemMsg(item) }) : msg("feed.catch", { n }), kind: "info" });
  return { state: s, result: { item, growth, best } };
}

/** 1–12 characters, trimmed; the owner's own text, shown to friends as is. */
export function setPetName(prev: GameState, name: string): GameState {
  const clean = name.trim().replace(/\s+/g, " ").slice(0, 12);
  return { ...prev, petName: clean.length ? clean : null };
}

/** Fill fields added after a save was written, so old saves keep loading. */
export function migrate(s: GameState): GameState {
  s.world ??= newWorld();
  // Bond (docs/design/55): an adult from before it counts from the day it grew up (the growth of the days since), not
  // from zero; the levels it is owed then come one a morning.
  const bondOf = (pet: PetState | null): Bond | null => {
    if (pet?.stage !== "adult") return null;
    const since = s.results.filter((r) => r.date > pet.stageStartedOn).reduce((a, r) => a + r.gain, 0);
    return { from: pet.totalGrowth - since, seen: 0, look: adultForm(pet)! };
  };
  if (s.bond === undefined) s.bond = bondOf(s.pet);
  if (s.partnerBond === undefined) s.partnerBond = bondOf(s.partner ?? null);
  markPower(s);
  if (!s.world.spots) {
    // The picnic blanket is there from the start, by the pond.
    s.world.spots = { pond: ["blanket"] };
    s.world.beans = 0;
    s.world.hearts = {};
    s.world.visits = { date: "", list: [] };
  }
  s.letters ??= [];
  s.chat ??= { date: s.today, used: 0, log: [] };
  s.promises ??= [];
  s.memories ??= [];
  s.hibernatedDays ??= 0;
  if ((s.trial as string) === "offered") s.trial = "none"; // the old paywall state
  s.pendingLine ??= null;
  s.pendingShort ??= null;
  s.surprises ??= [];
  s.collection ??= {};
  s.played ??= null;
  s.sky ??= null;
  s.togetherClaims ??= [];
  s.cheered ??= [];
  s.cheers ??= 0;
  s.waves ??= [];
  s.waved ??= [];
  s.snacks ??= 0;
  s.topper ??= null;
  // Saves from before the album: rebuilt from the hatch day and the evolutions still in the feed.
  s.album ??= [
    { stage: "baby", variant: null, date: s.installDate },
    ...s.feed
      .filter((f) => f.kind === "evolve")
      .reverse()
      .map((f) => {
        const m = f.text as { k?: string; p?: { variant?: { k?: string } } };
        const adult = m.k === "feed.evolve.adult";
        return { stage: adult ? "adult" : "juvenile", variant: adult ? (m.p?.variant?.k?.replace("variant.", "") ?? null) : null, date: f.date };
      }),
  ];
  s.fed ??= { date: s.today, n: 0 };
  s.milestones ??= seedMilestones(s);
  s.bestCatch ??= 0;
  s.moves ??= [];
  s.friendBattles ??= [];
  s.defence ??= "guard";
  s.challenge ??= null;
  s.raidClaims ??= [];
  s.partner ??= null;
  s.title ??= null;
  s.petName ??= null;
  s.bossPending ??= null;
  s.steps ??= { done: stepsOf(s.pet.totalGrowth), pity: false };
  s.gifts ??= [];
  s.wishes ??= [];
  s.tomorrow ??= null;
  s.treasures ??= [];
  s.configLog ??= [{ from: s.installDate, version: "builtin" }];
  if (s.morning) s.morning.boosts ??= [];
  // Saves from before copy keys hold finished Chinese sentences: keep them as raw text, and map item names to ids.
  for (const f of s.feed) f.text = asMsg(f.text);
  for (const l of s.letters) l.text = asMsg(l.text);
  for (const l of s.chat.log) l.text = asMsg(l.text);
  for (const m of s.memories) m.text = asMsg(m.text);
  s.pendingLine = asMsgOrNull(s.pendingLine);
  s.pendingShort = asMsgOrNull(s.pendingShort);
  // Spars before names were kept per language stored an unnamed friend's stage name in Chinese: said in every one now.
  const sparName = (m: Msg | null) => {
    const name = m?.p?.name;
    if (!m || !/^(feed|short)\.friend\.(won|lost)$/.test(m.k) || typeof name !== "string") return;
    const stage = (["baby", "juvenile", "adult"] as const).find((st) => t(msg(`stage.${st}`), "zh") === name);
    if (stage) m.p!.name = raw(Object.fromEntries(LOCALES.map((l) => [l, stageAsName(stage, l)])));
  };
  for (const f of s.feed) sparName(f.text as Msg);
  sparName(s.pendingShort as Msg | null);
  const oldSurprise = (x: Surprise) => {
    x.text = asMsg(x.text);
    x.short = asMsg(x.short);
    if (x.item) x.item = itemIdFromName(x.item);
  };
  s.surprises.forEach(oldSurprise);
  for (const w of s.wishes) { w.text = asMsg(w.text); w.short = asMsg(w.short); }
  s.collection = Object.fromEntries(Object.entries(s.collection).map(([k, n]) => [itemIdFromName(k), n]));
  if (s.tomorrow?.luck && s.tomorrow.luck !== "wish" && s.tomorrow.luck !== "meteor") s.tomorrow.luck = (s.tomorrow.luck as string) === "流星雨" ? "meteor" : "wish";
  if (s.morning) {
    s.morning.boosts = s.morning.boosts.map(asMsg);
    if (s.morning.surprise) oldSurprise(s.morning.surprise);
    for (const w of [s.morning.wish, s.morning.wishResult]) if (w) { w.text = asMsg(w.text); w.short = asMsg(w.short); }
    if (s.morning.treasure) s.morning.treasure.item = itemIdFromName(s.morning.treasure.item);
  }
  return s;
}

// ───── the small world's things (docs/design/14, "捡和摆", "菜园") ─────

export interface WorldState {
  /** Item id → how many. */
  pocket: Record<string, number>;
  /** Things put down in the world, in world pixels. */
  placed: { id: number; item: string; x: number; y: number }[];
  /** The vegetable patch: what's growing in each bed and the lifetime step count when it went in (moved back by a
   *  good night or rain, docs/design/46); `seed`: picking it brings a seed too. */
  plots: ({ crop: string; at: number; seed?: boolean } | null)[];
  /** The day the stall's crop order was last filled (docs/design/46). */
  sold?: string;
  /** The crop chosen to plant (docs/design/46); none chosen: each seed comes up as any of them. */
  sow?: string;
  /** Which of today's mounds are dug. */
  dug: { date: string; spots: number[] };
  nextId: number;
  /** What's set out at each of the four places to bring visitors (docs/design/18). */
  spots: Partial<Record<LureSpot, string[]>>;
  /** Heartbeat beans: earned by living (steps, sleep, workouts) and from visitors, spent in the shop. */
  /** Landmarks built (docs/design/39 §3). */
  landmarks?: string[];
  beans: number;
  /** Species id → hearts from visits; HEARTS_TO_CAPTURE befriends it for good. */
  hearts: Record<string, number>;
  /** The last settled day's visitors. */
  visits: { date: string; list: Visit[] };
  /** Full, clean, happy (docs/design/19); missing in saves from before them. */
  needs?: Needs;
  /** Out working or at class, and what the last outing brought back. */
  outing?: Outing | null;
  back?: Return | null;
  /** The trip it is on, the last card it sent, and how many trips it has finished (docs/design/25). */
  trip?: Trip | null;
  mail?: Mail | null;
  trips?: number;
  /** Classes taken, by stat; the day of the last one (one a day). */
  courses?: Partial<Record<Stat, number>>;
  studied?: string;
  /** The day a shift last set out (one a day). */
  worked?: string;
  /** The room (docs/design/28): the furniture bought (piece id → how many) and where each piece stands. Missing in saves from before it: the starter room. */
  furniture?: Record<string, number>;
  room?: { id: number; item: string; x: number; y: number }[];
  roomNext?: number;
  /** The places open to walk in (lands.ts), oldest first; missing in saves from before them. */
  lands?: Dest[];
  /** Residents greeted today, and places today's keepsake was picked up from. */
  greeted?: { date: string; ids: string[] };
  gathered?: { date: string; lands: string[] };
  /** Cups of water drunk with it today (docs/design/48, H): the time of the last one too. */
  drank?: { date: string; n: number; at: number };
  /** Last night's line at the pond (fishing.ts), and the fish caught so far, one of each, in the room's tank. */
  rod?: Rod | null;
  tank?: string[];
  /** Walking drops (docs/design/53): what it has picked up on the way today, in order. */
  foraged?: { date: string; finds: Find[] };
}

/** One walking drop: an item into the pocket, or beans (`item` "bean", `n` of them). */
export interface Find {
  item: string;
  n: number;
}

/** What mounds turn up (seeds twice as often: they're what the garden needs). */
export const WORLD_FINDS = ["seed", "seed", "star", "clover", "shell", "acorn", "berry"];
export const CROPS = ["carrot", "radish", "beet"];
/** What it can eat (and take for lunch): the garden's crops and the shop's meals (the meals also bring visitors). */
export const WORLD_FOODS = ["carrot", "radish", "beet", "berry", "onigiri", "fish", "honey"];
export const WORLD_ITEMS = ["seed", "star", "clover", "shell", "acorn", "berry", "carrot", "radish", "beet", ...LURE_ITEMS.map((i) => i.id).filter((i) => !["acorn", "berry", "carrot", "radish", "beet"].includes(i))];
/** What each crop does eaten (docs/design/46): a radish fills it most, a beet is sweet and cheers it up. Other food: FOOD_FULL. */
export const CROP_FOOD: Record<string, { full: number; mood?: number }> = { carrot: { full: FOOD_FULL }, radish: { full: 40 }, beet: { full: 20, mood: 15 } };
/** About one bed in SEED_BACK_ODDS gives a seed back with its crop (fixed when it's planted). */
export const SEED_BACK_ODDS = 3;
/** The stall on the board (docs/design/46): a day's order is ORDER_CROPS crops, any kind, for ORDER_BEANS. */
export const ORDER_CROPS = 3;
export const ORDER_BEANS = 10;
/** The shop: what beans buy (seeds, and the things that bring visitors that are sold). */
export const SHOP: { item: string; price: number }[] = [{ item: "seed", price: 2 }, ...LURE_ITEMS.filter((i) => i.price).map((i) => ({ item: i.id, price: i.price! }))];
/** Steps from seed to harvest; the crop changes look at a third and two thirds. */
export const GROW_STEPS = 1500;
/** Drinking water with it (docs/design/48, H). */
export const CUPS_MAX = 8;
export const CUP_MOOD = 4;
/** The first this many cups a day also water the garden, each worth this much walking to the crops. */
export const WATERINGS = 3;
export const WATER_STEPS = 150;
/** A befriended visitor waters the garden this far on. */
export const FRIEND_WATER_STEPS = 300;
export const cupsToday = (s: GameState) => (s.world.drank?.date === s.today ? s.world.drank.n : 0);
export const PLOTS = 6;
export const DIGS_PER_DAY = 3;
export const PLACED_MAX = 24;
/** The world map's size in pixels (the phone's WorldMap), for clamping where things are put. */
const WORLD_W = 260;
const WORLD_H = 560;
/** More than anyone walks in a day; today's count comes from the phone. */
const TODAY_STEPS_MAX = 100_000;

/**
 * Walking drops (docs/design/53): every FORAGE_EVERY steps today it picks something up on the way, up to FORAGE_MAX a
 * day. What each one is follows from the user, the day and its number (the same walk always finds the same things).
 * Mostly the mounds' little finds; now and then a few beans, rarely honey or a handful of beans.
 */
export const FORAGE_EVERY = 1000;
export const FORAGE_MAX = 10;
const FORAGE_TABLE: [string, number, number][] = [
  ["seed", 1, 24], ["berry", 1, 15], ["clover", 1, 12], ["shell", 1, 12], ["acorn", 1, 12], ["star", 1, 8],
  ["bean", 2, 13], ["honey", 1, 3], ["bean", 5, 1],
];
const FORAGE_WEIGHT = FORAGE_TABLE.reduce((n, [, , w]) => n + w, 0);
export function forageFind(s: GameState, i: number): Find {
  let roll = hashStr(`${s.userId}:${s.today}:forage:${i}`) % FORAGE_WEIGHT;
  for (const [item, n, w] of FORAGE_TABLE) {
    if (roll < w) return { item, n };
    roll -= w;
  }
  return { item: "seed", n: 1 };
}
export const foragedToday = (s: GameState): Find[] => (s.world.foraged?.date === s.today ? s.world.foraged.finds : []);
/** How many drops today's steps have earned so far. */
export const forageEarned = (todaySteps: number) => Math.min(FORAGE_MAX, Math.floor(Math.max(0, Math.min(TODAY_STEPS_MAX, todaySteps)) / FORAGE_EVERY));

export const newWorld = (): WorldState => ({ pocket: {}, placed: [], plots: Array.from({ length: PLOTS }, () => null), dug: { date: "", spots: [] }, nextId: 1, spots: { pond: ["blanket"] }, beans: 0, hearts: {}, visits: { date: "", list: [] }, outing: null, back: null, courses: {} });

/** The room's furniture and layout, the starter room for a save that never had one. Mutates nothing. */
export function roomOf(w: WorldState): { furniture: Record<string, number>; room: { id: number; item: string; x: number; y: number }[]; next: number } {
  if (w.room && w.furniture) return { furniture: w.furniture, room: w.room, next: w.roomNext ?? 1 };
  const room = STARTER_ROOM.map((p, i) => ({ id: i + 1, ...p }));
  const furniture: Record<string, number> = {};
  for (const p of STARTER_ROOM) furniture[p.item] = (furniture[p.item] ?? 0) + 1;
  return { furniture, room, next: room.length + 1 };
}

/** The world's stage before today (0 at hatching), from growth steps. */
export const worldStage = (s: GameState) => STAGE_STEPS.filter((n) => n <= grownBefore(s)).length - 1;

/**
 * A settled day's visitors: the food they ate goes, each brings a heart (three befriend it: in the dex, its skill
 * learned), and what they left lands in the pocket or with the beans.
 */
function settleVisits(s: GameState, list: Visit[], date: string, morning: string) {
  const w = s.world;
  for (const v of list) {
    for (const gone of [v.ate, v.took]) {
      if (!gone) continue;
      const at = w.spots[v.spot] ?? [];
      const i = at.indexOf(gone);
      if (i >= 0) at.splice(i, 1);
    }
    const entry = (s.dex[v.species] ??= { seen: date });
    // A friend already (docs/design/48 C): it comes to help, not only to eat. It waters the garden and leaves a seed.
    if (entry.captured) {
      for (const p of w.plots) if (p) p.at -= FRIEND_WATER_STEPS;
      w.pocket.seed = (w.pocket.seed ?? 0) + 1;
    }
    w.hearts[v.species] = Math.min(HEARTS_TO_CAPTURE + 2, (w.hearts[v.species] ?? 0) + 1);
    if (w.hearts[v.species]! >= HEARTS_TO_CAPTURE && !entry.captured) befriend(s, v.species, morning, "visit");
    if (v.shiny && entry.captured) entry.shiny = true;
    if (v.gift && "beans" in v.gift) w.beans += v.gift.beans;
    if (v.gift && "item" in v.gift) w.pocket[v.gift.item] = (w.pocket[v.gift.item] ?? 0) + 1;
  }
  w.visits = { date, list };
}

/** One arrival in EGG_ODDS brings an egg: a resident of that place not yet befriended, hatched and befriended. */
const EGG_ODDS = 0.4;
function tripEgg(s: GameState) {
  const m = s.world.mail;
  if (!m || m.stop < 3) return;
  const left = LAND_RESIDENTS[m.dest].filter((sp) => !s.dex[sp]?.captured);
  if (!left.length || (hashStr(`${s.userId}:${m.at}:egg`) % 1000) / 1000 >= EGG_ODDS) return;
  const sp = left[hashStr(`${s.userId}:${m.at}:egg:who`) % left.length]!;
  s.world.hearts[sp] = Math.max(HEARTS_TO_CAPTURE, s.world.hearts[sp] ?? 0);
  befriend(s, sp, s.today, "egg");
  m.egg = sp;
}

/**
 * The week against the guidelines (engine fitness.ts): when a week is over (its Sunday settled, or a later day if
 * Sunday never came in), KEEP_DAYS lit days keep it in the run (weekKept) and all four rings met bring GUIDE_BEANS and
 * a line in the feed. Each week is looked at once.
 */
function closeGuideWeeks(s: GameState, date: string) {
  const weeks = [weekStart(addDays(weekStart(date), -1))];
  if (isSunday(date)) weeks.push(weekStart(date));
  for (const wk of weeks) {
    if ((s.guideWeeks ?? []).includes(wk)) continue;
    s.guideWeeks = [wk, ...(s.guideWeeks ?? [])].slice(0, 8);
    // A week a rest touched is skipped: neither kept nor broken (guideStreak steps over it).
    if (restTouches(s, wk)) continue;
    const days = s.history.filter((d) => d.date >= wk && d.date <= addDays(wk, 6));
    const usual = usualSleep(s.history, wk);
    if (!weekKept(days, usual)) {
      // A freeze keeps the run going (used by itself, only when there's a run to keep).
      if ((s.freezes ?? 0) > 0 && (s.guideKept ?? []).includes(addDays(wk, -7))) {
        s.freezes = (s.freezes ?? 0) - 1;
        s.guideKept = [wk, ...(s.guideKept ?? [])].slice(0, 60);
        s.feed.unshift({ date: s.today, text: msg("feed.freeze"), kind: "info" });
      }
      continue;
    }
    s.guideKept = [wk, ...(s.guideKept ?? [])].slice(0, 60);
    if (!guideMet(guideOf(days, usual))) continue;
    s.guideMet = (s.guideMet ?? 0) + 1;
    s.world.beans += GUIDE_BEANS;
    s.feed.unshift({ date: s.today, text: msg("feed.guide", { n: GUIDE_BEANS }), kind: "info" });
  }
}

/** Landmarks lit by the day just settled pay their beans; on the first of a month a quicker recovery moves the vane. */
function landmarkDay(s: GameState, day: DailyHealth) {
  const built = s.world.landmarks ?? [];
  if (!built.length || !day.worn) return;
  for (const l of LANDMARKS) if (built.includes(l.id) && landmarkLit(l.id, day)) s.world.beans += LANDMARK_BEANS;
  if (built.includes("vane")) {
    const gain = vaneGain(s.history, s.today);
    if (gain !== null && gain >= 1) {
      s.world.beans += VANE_BEANS;
      s.feed.unshift({ date: s.today, text: msg("feed.vane", { v: Math.round(gain), n: VANE_BEANS }), kind: "info" });
    }
  }
}

/** A new best VO2max (engine fitness.ts): the first reading only sets the mark; beating it by VO2_STEP earns beans. */
function vo2Record(s: GameState, vo2?: number) {
  if (typeof vo2 !== "number" || vo2 <= 0) return;
  if (s.vo2Best === undefined) {
    s.vo2Best = vo2;
    return;
  }
  if (vo2 < s.vo2Best + VO2_STEP) return;
  s.vo2Best = vo2;
  s.world.beans += VO2_BEANS;
  s.feed.unshift({ date: s.today, text: msg("feed.vo2", { v: vo2.toFixed(1), n: VO2_BEANS }), kind: "info" });
  if (!(s.milestones ??= []).some((m) => m.id === "vo2")) s.milestones.push({ id: "vo2", n: Math.round(vo2), date: s.today });
}

/** Three hearts: in the dex for good, its skill learned, a line in the feed. */
function befriend(s: GameState, species: string, date: string, how: NonNullable<DexEntry["how"]>) {
  const entry = (s.dex[species] ??= { seen: date });
  entry.captured = date;
  entry.how = how;
  const sp = wildSpecies(species);
  if (sp && !s.learned.includes(sp.teaches)) s.learned.push(sp.teaches);
  s.feed.unshift({ date, text: msg("feed.capture", { name: speciesMsg(species) }), kind: "capture" });
}

export class WorldRefusal extends Error {
  constructor(readonly code: string) {
    super(code);
  }
}

/** Today's mounds: where along the path (`u`, 0 the bottom edge … 1 the camp), which side, and what's under each. */
export function digSpots(s: GameState): { i: number; u: number; side: 1 | -1; item: string; dug: boolean }[] {
  const dug = s.world.dug.date === s.today ? s.world.dug.spots : [];
  // Storage pieces in the room turn up one more each (docs/design/28, board ㉔).
  const n = DIGS_PER_DAY + roomCare(roomOf(s.world).room).find.length;
  return Array.from({ length: n }, (_, i) => {
    const h = hashStr(`${s.userId}:${s.today}:dig:${i}`);
    return { i, u: 0.06 + ((i + (h % 1000) / 1000) / n) * 0.86, side: (h >>> 10) & 1 ? 1 : -1, item: WORLD_FINDS[(h >>> 12) % WORLD_FINDS.length]!, dug: dug.includes(i) };
  });
}

/**
 * The world grows with steps (docs/design/14, "世界怎么长大"): stage n opens at STAGE_STEPS[n] growth steps. A day's
 * steps past 15,000 count half, so one huge day can't rush it.
 */
export const STAGE_STEPS = [0, 20_000, 50_000, 95_000, 160_000, 260_000, 410_000, 640_000];
const DAY_FULL = 15_000;
export const growthOf = (steps: number) => (steps <= DAY_FULL ? steps : DAY_FULL + (steps - DAY_FULL) / 2);
/** Growth steps since hatching, before today. */
export const grownBefore = (s: GameState) => Math.round(s.history.reduce((n, d) => (d.date >= s.installDate && d.worn ? n + growthOf(d.steps ?? 0) : n), 0));

/** Steps walked since hatching, before today. */
export const walkedBefore = (s: GameState) => s.history.reduce((n, d) => (d.date >= s.installDate && d.worn ? n + (d.steps ?? 0) : n), 0);
const walkedNow = (s: GameState, todaySteps: number) => walkedBefore(s) + Math.max(0, Math.min(TODAY_STEPS_MAX, Math.round(todaySteps)));

/** The garden opens at stage 1 (20,000 growth steps), today's steps counted. */
const gardenOpen = (s: GameState, todaySteps: number) => grownBefore(s) + growthOf(Math.max(0, Math.min(TODAY_STEPS_MAX, todaySteps))) >= STAGE_STEPS[1]!;

/** A settled day in the garden (docs/design/46): a good night, and rain on the morning it opens, each grow every bed
 *  still growing by a third (its planting point moves back). Ripe ones stay as they are. */
function gardenDay(s: GameState, day: DailyHealth, date: string, morning: string) {
  const slept = day.worn && goodNight(day.sleepMinutes, usualSleep(s.history, date));
  const rain = s.sky?.date === morning && (s.sky.kind === "rain" || s.sky.kind === "storm");
  const push = ((slept ? 1 : 0) + (rain ? 1 : 0)) * Math.round(GROW_STEPS / 3);
  if (!push) return;
  const walked = walkedBefore(s);
  for (const p of s.world.plots) if (p && cropStage(p, walked) < 3) p.at -= push;
}

/** Today's order at the stall, once the garden is open: how many crops, for how many beans, and whether it's filled. */
export function cropOrder(s: GameState): { need: number; beans: number; done: boolean } | null {
  if (grownBefore(s) < STAGE_STEPS[1]!) return null;
  return { need: ORDER_CROPS, beans: ORDER_BEANS, done: s.world.sold === s.today };
}

/** What talk may ask of the garden now (docs/design/46 §6): plant (open, a seed, an empty bed), harvest (something growing). */
export function gardenCan(s: GameState): { plant: boolean; harvest: boolean } {
  const w = s.world;
  return { plant: grownBefore(s) >= STAGE_STEPS[1]! && (w.pocket.seed ?? 0) > 0 && w.plots.some((p) => !p), harvest: w.plots.some((p) => !!p) };
}

/** 0 just planted … 3 ripe; -1 empty. */
export const cropStage = (plot: WorldState["plots"][number], walked: number) => {
  if (!plot) return -1;
  const g = (walked - plot.at) / GROW_STEPS;
  return g >= 1 ? 3 : g >= 2 / 3 ? 2 : g >= 1 / 3 ? 1 : 0;
};

const bitesToday = (s: GameState) => (s.fed?.date === s.today ? s.fed.n : 0);

export type WorldAction =
  | { action: "dig"; spot: number }
  | { action: "place"; item: string; x: number; y: number }
  | { action: "pickup"; id: number }
  | { action: "plant"; plot: number; todaySteps: number }
  | { action: "harvest"; plot: number; todaySteps: number }
  | { action: "eat"; item: string }
  | { action: "set"; spot: LureSpot; item: string }
  | { action: "unset"; spot: LureSpot; index: number }
  | { action: "buy"; item: string }
  | { action: "furnish"; item: string; x: number; y: number }
  | { action: "move"; id: number; x: number; y: number }
  | { action: "stow"; id: number }
  | { action: "pet" }
  | { action: "bathe" }
  | { action: "drink" }
  | { action: "go"; kind: "work" | "study"; id: string; hours: number; todaySteps: number; lunch?: string | null }
  | { action: "recall"; todaySteps: number }
  | { action: "claim"; todaySteps: number }
  | { action: "travel"; dest: string; todaySteps: number }
  | { action: "mail"; todaySteps: number }
  | { action: "home" }
  | { action: "greet"; land: string; species: string }
  | { action: "gather"; land: string }
  | { action: "reel" }
  | { action: "sell" }
  | { action: "sow"; item: string }
  | { action: "forage"; todaySteps: number };

/** One thing done in the world at `now` (ms). Throws WorldRefusal when it can't be (nothing there, pocket empty, not ripe…). */
export function worldAct(prev: GameState, a: WorldAction, now = Date.now()): GameState {
  const s: GameState = structuredClone(prev);
  const w = s.world;
  const take = (item: string) => {
    if (!w.pocket[item]) throw new WorldRefusal("not_in_pocket");
    w.pocket[item] -= 1;
    if (!w.pocket[item]) delete w.pocket[item];
  };
  const give = (item: string) => void (w.pocket[item] = (w.pocket[item] ?? 0) + 1);
  switch (a.action) {
    case "dig": {
      const spot = digSpots(s).find((d) => d.i === a.spot);
      if (!spot || spot.dug) throw new WorldRefusal("nothing_there");
      w.dug = { date: s.today, spots: [...(w.dug.date === s.today ? w.dug.spots : []), a.spot] };
      give(spot.item);
      break;
    }
    case "place": {
      if (!WORLD_ITEMS.includes(a.item)) throw new WorldRefusal("unknown_item");
      if (w.placed.length >= PLACED_MAX) throw new WorldRefusal("too_many");
      take(a.item);
      w.placed.push({ id: w.nextId++, item: a.item, x: Math.round(Math.max(8, Math.min(WORLD_W - 8, a.x))), y: Math.round(Math.max(8, Math.min(WORLD_H - 4, a.y))) });
      break;
    }
    case "pickup": {
      const i = w.placed.findIndex((p) => p.id === a.id);
      if (i < 0) throw new WorldRefusal("nothing_there");
      give(w.placed[i]!.item);
      w.placed.splice(i, 1);
      break;
    }
    case "plant": {
      if (a.plot < 0 || a.plot >= PLOTS || w.plots[a.plot]) throw new WorldRefusal("plot_taken");
      // the garden opens at stage 1
      if (!gardenOpen(s, a.todaySteps)) throw new WorldRefusal("garden_locked");
      take("seed");
      const h = hashStr(`${s.userId}:${s.today}:plant:${w.nextId++}`);
      w.plots[a.plot] = { crop: w.sow && CROPS.includes(w.sow) ? w.sow : CROPS[h % CROPS.length]!, at: walkedNow(s, a.todaySteps), ...((h >>> 8) % SEED_BACK_ODDS === 0 ? { seed: true } : {}) };
      break;
    }
    case "harvest": {
      const plot = w.plots[a.plot];
      if (!plot) throw new WorldRefusal("nothing_there");
      if (cropStage(plot, walkedNow(s, a.todaySteps)) < 3) throw new WorldRefusal("not_ripe");
      give(plot.crop);
      if (plot.seed) give("seed");
      w.plots[a.plot] = null;
      break;
    }
    case "sow":
      if (!CROPS.includes(a.item)) throw new WorldRefusal("unknown_item");
      w.sow = a.item;
      break;
    case "sell": {
      // the stall's order: any crops, the ones there are most of first
      const order = cropOrder(s);
      if (!order) throw new WorldRefusal("garden_locked");
      if (order.done) throw new WorldRefusal("sold");
      if (CROPS.reduce((n, c) => n + (w.pocket[c] ?? 0), 0) < order.need) throw new WorldRefusal("not_enough_crops");
      const most = [...CROPS].sort((a, b) => (w.pocket[b] ?? 0) - (w.pocket[a] ?? 0));
      for (let i = 0; i < order.need; i++) take(most.find((c) => w.pocket[c])!);
      w.beans += order.beans;
      w.sold = s.today;
      break;
    }
    case "eat": {
      if (!WORLD_FOODS.includes(a.item)) throw new WorldRefusal("not_food");
      if (bitesToday(s) >= FEEDS_PER_DAY) throw new WorldRefusal("full");
      take(a.item);
      s.fed = { date: s.today, n: bitesToday(s) + 1 };
      addGrowth(s, SNACK_GROWTH);
      bumpNeeds(s, now, CROP_FOOD[a.item] ?? { full: FOOD_FULL });
      break;
    }
    case "pet":
      stroke(s, now);
      break;
    case "reel":
      if (!w.rod || w.rod.date !== s.today) throw new WorldRefusal("no_rod");
      if (w.rod.reeled) throw new WorldRefusal("reeled");
      reelIn(s);
      break;
    case "bathe":
      bumpNeeds(s, now, { clean: 100 });
      break;
    case "forage": {
      // Walking drops (docs/design/53): everything the steps since the last pick-up have earned, at once.
      const had = foragedToday(s);
      const earned = forageEarned(a.todaySteps);
      if (earned <= had.length) throw new WorldRefusal("nothing_there");
      const finds = [...had];
      for (let i = had.length; i < earned; i++) {
        const f = forageFind(s, i);
        if (f.item === "bean") w.beans += f.n;
        else for (let k = 0; k < f.n; k++) give(f.item);
        finds.push(f);
      }
      w.foraged = { date: s.today, finds };
      break;
    }
    case "drink": {
      // A cup of water with it (docs/design/48, H): a little mood each, and the first few water the garden too (the
      // crops get on by WATER_STEPS of walking). Never more than CUPS_MAX a day: drinking more gives nothing more.
      const n = cupsToday(s);
      if (n >= CUPS_MAX) throw new WorldRefusal("enough");
      w.drank = { date: s.today, n: n + 1, at: now };
      bumpNeeds(s, now, { mood: CUP_MOOD });
      if (n < WATERINGS) for (const p of w.plots) if (p) p.at -= WATER_STEPS;
      break;
    }
    case "go":
    case "recall":
    case "claim":
      try {
        if (a.action === "go") {
          if (w.trip) throw new WorldRefusal("travelling");
          if (a.lunch && !WORLD_FOODS.includes(a.lunch)) throw new WorldRefusal("not_food");
          if (a.lunch && !w.outing) take(a.lunch);
          goOut(s, now, a.kind, a.id, a.hours, a.todaySteps, a.lunch ?? null);
        }
        else comeHome(s, now, a.todaySteps, a.action === "recall");
      } catch (e) {
        if (e instanceof OutingRefusal) throw new WorldRefusal(e.code);
        throw e;
      }
      break;
    case "travel":
    case "mail":
    case "home":
      try {
        if (a.action === "travel") startTrip(s, now, a.dest, a.todaySteps);
        else if (a.action === "mail") {
          collectMail(s, now, a.todaySteps);
          tripEgg(s);
        }
        else endTrip(s);
      } catch (e) {
        if (e instanceof OutingRefusal) throw new WorldRefusal(e.code);
        throw e;
      }
      break;
    case "greet": {
      // A resident out in one of the places (lands.ts): a heart a day, three befriend it.
      if (!landOpen(s, a.land)) throw new WorldRefusal("land_closed");
      if (!(LAND_RESIDENTS[a.land as Dest] ?? []).includes(a.species)) throw new WorldRefusal("not_here");
      if (greetedToday(s, a.species)) throw new WorldRefusal("greeted");
      w.greeted = { date: s.today, ids: [...(w.greeted?.date === s.today ? w.greeted.ids : []), a.species] };
      s.dex[a.species] ??= { seen: s.today };
      w.hearts[a.species] = Math.min(HEARTS_TO_CAPTURE + 2, (w.hearts[a.species] ?? 0) + 1);
      if (w.hearts[a.species]! >= HEARTS_TO_CAPTURE && !s.dex[a.species]!.captured) befriend(s, a.species, s.today, "greet");
      break;
    }
    case "gather": {
      if (!landOpen(s, a.land)) throw new WorldRefusal("land_closed");
      if (gatheredToday(s, a.land)) throw new WorldRefusal("gathered");
      w.gathered = { date: s.today, lands: [...(w.gathered?.date === s.today ? w.gathered.lands : []), a.land] };
      give(landItem(a.land as Dest));
      break;
    }
    case "set": {
      if (!LURE_SPOTS.includes(a.spot) || worldStage(s) < SPOT_STAGE[a.spot]) throw new WorldRefusal("spot_locked");
      if (!lureItem(a.item)) throw new WorldRefusal("unknown_item");
      const at = (w.spots[a.spot] ??= []);
      if (at.length >= SPOT_ITEMS) throw new WorldRefusal("too_many");
      take(a.item);
      at.push(a.item);
      break;
    }
    case "unset": {
      const at = w.spots[a.spot] ?? [];
      const item = at[a.index];
      if (item === undefined) throw new WorldRefusal("nothing_there");
      at.splice(a.index, 1);
      give(item);
      break;
    }
    case "furnish": {
      if (w.needs) bumpNeeds(s, now, {}); // the needs so far drop at the old room's rate
      const f = furnitureOf(a.item);
      if (!f) throw new WorldRefusal("unknown_item");
      const r = roomOf(w);
      if (r.room.filter((p) => p.item === a.item).length >= (r.furniture[a.item] ?? 0)) throw new WorldRefusal("not_owned");
      if (r.room.length >= roomSlots(worldStage(s))) throw new WorldRefusal("room_full");
      const x = Math.round(a.x), y = Math.round(a.y);
      if (!fits(f, x, y)) throw new WorldRefusal("blocked");
      w.furniture = r.furniture;
      w.room = [...r.room, { id: r.next, item: a.item, x, y }];
      w.roomNext = r.next + 1;
      break;
    }
    case "move": {
      const r = roomOf(w);
      const p = r.room.find((q) => q.id === a.id);
      if (!p) throw new WorldRefusal("nothing_there");
      const x = Math.round(a.x), y = Math.round(a.y);
      if (!fits(furnitureOf(p.item)!, x, y)) throw new WorldRefusal("blocked");
      w.furniture = r.furniture;
      w.room = r.room.map((q) => (q.id === a.id ? { ...q, x, y } : q));
      w.roomNext = r.next;
      break;
    }
    case "stow": {
      if (w.needs) bumpNeeds(s, now, {}); // the needs so far drop at the old room's rate
      const r = roomOf(w);
      if (!r.room.some((q) => q.id === a.id)) throw new WorldRefusal("nothing_there");
      w.furniture = r.furniture;
      w.room = r.room.filter((q) => q.id !== a.id);
      w.roomNext = r.next;
      break;
    }
    case "buy": {
      const lm = landmarkOf(a.item);
      if (lm) {
        if ((w.landmarks ?? []).includes(lm.id)) throw new WorldRefusal("enough");
        if (w.beans < lm.price) throw new WorldRefusal("not_enough_beans");
        w.beans -= lm.price;
        w.landmarks = [...(w.landmarks ?? []), lm.id];
        break;
      }
      if (a.item === "freeze") {
        if ((s.freezes ?? 0) >= FREEZE_MAX) throw new WorldRefusal("enough");
        if (w.beans < FREEZE_PRICE) throw new WorldRefusal("not_enough_beans");
        w.beans -= FREEZE_PRICE;
        s.freezes = (s.freezes ?? 0) + 1;
        break;
      }
      const f = furnitureOf(a.item);
      if (f) {
        if (worldStage(s) < f.stage) throw new WorldRefusal("locked");
        const r = roomOf(w);
        if ((r.furniture[a.item] ?? 0) >= FURNITURE_EACH_MAX) throw new WorldRefusal("enough");
        if (w.beans < f.price) throw new WorldRefusal("not_enough_beans");
        w.beans -= f.price;
        w.furniture = { ...r.furniture, [a.item]: (r.furniture[a.item] ?? 0) + 1 };
        w.room = r.room;
        w.roomNext = r.next;
        break;
      }
      const offer = SHOP.find((o) => o.item === a.item);
      if (!offer) throw new WorldRefusal("not_sold");
      if (w.beans < offer.price) throw new WorldRefusal("not_enough_beans");
      w.beans -= offer.price;
      give(a.item);
      break;
    }
  }
  return s;
}
