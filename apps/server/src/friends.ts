import { addDays, adultForm, petTypes, weekStart, SPARS_PER_DAY, SPAR_GRUDGE_MAX, type BattleResult, type SparTactic } from "@pulseling/engine";
import { dayNumber, LOCALES, msg, skillMsg, t, type GameState, type Locale } from "@pulseling/game";
import type { SparRow, Store } from "./store";

/** What a spar row's `result` holds: the engine's result (side "a" = challenger) and the guess. */
export interface StoredSpar {
  result: BattleResult;
  guess: "a" | "b" | null;
  /** Each pet's first type, for the replay header. */
  types: { challenger: string | null; defender: string | null };
}

const SPAR_TACTICS: SparTactic[] = ["assault", "ambush", "guard"];
/** No look-alikes (0/O, 1/I/L). */
const CODE_ALPHABET = "23456789ABCDEFGHJKMNPQRSTUVWXYZ";

export function newFriendCode(): string {
  const bytes = crypto.getRandomValues(new Uint8Array(6));
  return [...bytes].map((b) => CODE_ALPHABET[b % CODE_ALPHABET.length]).join("");
}

/** The player's code, made on first use. */
export async function friendCodeFor(store: Store, userId: string): Promise<string> {
  const existing = await store.friendCode(userId);
  if (existing) return existing;
  for (let i = 0; i < 8; i++) {
    const code = newFriendCode();
    if (await store.setFriendCode(userId, code)) return code;
    const now = await store.friendCode(userId);
    if (now) return now; // set by a parallel request
  }
  throw new Error("Could not pick a free friend code");
}

/** The pet's name as friends see it: the owner's name for it, else its stage name. */
export const nameOf = (s: GameState, locale: Locale) => s.petName ?? t(msg(`stage.${s.pet.stage}`), locale);
/** The same name in every language, for text stored in a friend's save and read later in their language. */
export const namesOf = (s: GameState) => Object.fromEntries(LOCALES.map((l) => [l, nameOf(s, l)])) as Record<Locale, string>;

/** One spar from the viewer's side: the engine's a/b turned into "pet" (viewer) and "boss" (the friend). */
export function sparSummary(row: SparRow, viewer: string, friendName: string, locale: Locale) {
  const stored = JSON.parse(row.result) as StoredSpar;
  const challenged = row.challenger === viewer;
  const mine = challenged ? "a" : "b";
  const r = stored.result;
  const flip = <T>(pair: readonly T[]): T[] => (challenged ? [...pair] : [...pair].reverse());
  const T = (x: Parameters<typeof t>[0]) => t(x, locale);
  const theirType = (challenged ? stored.types.defender : stored.types.challenger) ?? "normal";
  return {
    id: row.id,
    date: row.date,
    friendId: challenged ? row.defender : row.challenger,
    friendName,
    challenged,
    won: r.winner === "draw" ? null : r.winner === mine,
    attack: row.attack as SparTactic,
    defence: row.defence as SparTactic,
    guess: stored.guess === null ? null : stored.guess === mine ? ("me" as const) : ("them" as const),
    myReaction: challenged ? row.challengerReaction : row.defenderReaction,
    theirReaction: challenged ? row.defenderReaction : row.challengerReaction,
    replay: {
      date: row.date,
      opponentName: friendName,
      opponentType: theirType,
      opponentTypeName: T(msg(`type.${theirType}`)),
      matchup: "neutral" as const,
      won: r.winner === mine,
      turns: r.turns,
      maxHp: flip(r.maxHp),
      log: r.log.map((e) => ({
        turn: e.turn,
        side: e.actor === mine ? ("pet" as const) : ("boss" as const),
        skill: e.skill,
        skillName: T(skillMsg(e.skill)),
        kind: e.kind as string,
        damage: e.damage ?? 0,
        heal: e.heal ?? 0,
        dodged: !!e.dodged,
        crit: !!e.crit,
        effectiveness: e.effectiveness ?? 1,
        hp: flip(e.hp),
      })),
    },
  };
}

/** Wins, losses, run and grudge between the viewer and one friend, from spars newest first. */
export function record(rows: SparRow[], viewer: string) {
  let wins = 0, losses = 0, streak = 0, grudge = 0, streakOpen = true, grudgeOpen = true;
  for (const row of rows) {
    const { result } = JSON.parse(row.result) as StoredSpar;
    if (result.winner === "draw") continue;
    const won = (result.winner === "a") === (row.challenger === viewer);
    if (won) wins++;
    else losses++;
    if (streakOpen) {
      if (streak === 0 || (streak > 0) === won) streak += won ? 1 : -1;
      else streakOpen = false;
    }
    if (grudgeOpen) {
      if (won) grudgeOpen = false;
      else grudge = Math.min(SPAR_GRUDGE_MAX, grudge + 1);
    }
  }
  return { wins, losses, streak, grudge };
}

/** Sparred on 7 days in a row, ending today or yesterday. */
export function isRival(rows: SparRow[], today: string): boolean {
  const days = new Set(rows.map((r) => r.date));
  let day = days.has(today) ? today : addDays(today, -1);
  for (let i = 0; i < 7; i++) {
    if (!days.has(day)) return false;
    day = addDays(day, -1);
  }
  return true;
}

/** Feed kinds worth a cheer. */
const NEWS_KINDS = ["evolve", "capture", "rarity"];

/** This week's walk with each friend: both players' steps since Monday, toward one shared goal. */
export const TOGETHER_GOAL = 120_000;

/** Growth gained since Monday (the friends page's little podium: pets, not health numbers). */
export const weekGrowth = (s: GameState, monday = weekStart(s.today)) =>
  Math.round(s.results.filter((r) => r.date >= monday).reduce((a, r) => a + r.gain, 0));

export const togetherKey = (friendId: string, today: string) => `${friendId}:${weekStart(today)}`;

export const weekSteps = (s: GameState, monday = weekStart(s.today)) =>
  s.history.filter((d) => d.date >= monday && d.date < addDays(monday, 7) && d.worn).reduce((a, d) => a + (d.steps ?? 0), 0);

export function closedWeeks(me: GameState, other: GameState) {
  const monday = weekStart(me.today);
  return [addDays(monday, -7), monday].filter(start =>
    weekSteps(me, start) + weekSteps(other, start) >= TOGETHER_GOAL);
}

/** Everything the friends page shows. */
export async function friendsView(store: Store, userId: string, me: GameState, locale: Locale) {
  const code = await friendCodeFor(store, userId);
  const ids = await store.friendIds(userId);
  const today = me.today;
  const gifted = new Set(await store.giftedOn(userId, today));
  const names = new Map<string, string>();
  const friends = [];
  const news: { key: string; friendId: string; date: string; text: string; kind: string; cheered: boolean }[] = [];
  for (const id of ids) {
    const g = await store.getGame(id);
    if (!g) continue;
    const s = g.state;
    const name = nameOf(s, locale);
    names.set(id, name);
    for (const f of s.feed.filter((x) => NEWS_KINDS.includes(x.kind) && x.date >= addDays(today, -3)).slice(0, 3)) {
      const key = `${id}:${f.date}:${f.kind}`;
      if (news.some((n) => n.key === key)) continue;
      news.push({ key, friendId: id, date: f.date, text: t(f.text, locale), kind: f.kind, cheered: me.cheered?.includes(key) ?? false });
    }
    const between = await store.sparsBetween(userId, id, 60);
    const defenceHistory = between.filter((r) => r.defender === id).slice(0, 5).map((r) => r.defence as SparTactic);
    const previous = addDays(weekStart(today), -7);
    friends.push({
      id,
      name,
      title: s.title ? t(msg(`badge.${s.title}`), locale) : null,
      starter: s.pet.starter as string,
      stage: s.pet.stage as string,
      variant: s.pet.adultVariant ?? null,
      form: adultForm(s.pet),
      types: petTypes(s.pet) as string[],
      dayNumber: dayNumber(s),
      ...record(between, userId),
      rival: isRival(between, today),
      defenceHistory,
      sparredToday: between.some((r) => r.challenger === userId && r.date === today),
      giftedToday: gifted.has(id),
      wavedToday: me.waved?.includes(`${id}:${today}`) ?? false,
      bestCatch: s.bestCatch ?? 0,
      topper: s.topper ?? null,
      togetherSteps: Math.round(weekSteps(me) + weekSteps(s, weekStart(today))),
      togetherGoal: TOGETHER_GOAL,
      previousReward: closedWeeks(me, s).includes(previous) && !me.togetherClaims.includes(togetherKey(id, previous)),
      weekGrowth: weekGrowth(s, weekStart(today)),
      togetherClaimed: me.togetherClaims?.includes(togetherKey(id, today)) ?? false,
    });
  }
  const waiting = (await store.giftsWaiting(userId)).filter((g) => names.has(g.sender));
  const recentRows = await store.sparsFor(userId, addDays(today, -3));
  const startedToday = recentRows.filter((r) => r.challenger === userId && r.date === today).length;
  return {
    code,
    defence: me.defence,
    sparsLeft: Math.max(0, SPARS_PER_DAY - startedToday),
    tacticNames: Object.fromEntries(SPAR_TACTICS.map((x) => [x, t(msg(`spar.${x}`), locale)])),
    friends,
    recent: recentRows
      .filter((r) => names.has(r.challenger === userId ? r.defender : r.challenger))
      .slice(0, 10)
      .map((r) => sparSummary(r, userId, names.get(r.challenger === userId ? r.defender : r.challenger)!, locale)),
    weekGrowth: weekGrowth(me),
    news: news.sort((a, b) => b.date.localeCompare(a.date)).slice(0, 12),
    gifts: waiting.map((g) => ({ id: g.id, fromId: g.sender, fromName: names.get(g.sender)!, date: g.date, rare: g.rare })),
  };
}
