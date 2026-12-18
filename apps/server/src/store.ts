import type { DayInput, GameState } from "@pulseling/game";
import { addDays } from "@pulseling/engine";
import type { TurnKey } from "./recall";

export interface DayRow {
  date: string;
  input: DayInput;
  /** What POST /v1/days answered for this day; null for days filled in as "not worn". */
  response: unknown | null;
  filled: boolean;
  /** The remote config version this day was settled with (replays use the same one). */
  configVersion: string;
}

export interface ConfigRow {
  version: string;
  /** JSON: { engine?: partial EngineConfig, events?: GameEvent[] } */
  body: string;
}

/** One spar between two friends. `result` is the engine's BattleResult plus the guess and both pets' looks, as JSON. */
export interface SparRow {
  id: string;
  challenger: string;
  defender: string;
  date: string;
  attack: string;
  defence: string;
  result: string;
  challengerReaction: string | null;
  defenderReaction: string | null;
  createdAt: string;
}

/** A gift from one friend to another: one per pair per day, unwrapped by the receiver. */
export interface GiftRow {
  id: string;
  sender: string;
  receiver: string;
  date: string;
  item: string;
  rare: boolean;
  openedAt: string | null;
  createdAt: string;
}

/** A verified App Store subscription (docs/design/15). */
export interface PurchaseRow {
  originalId: string;
  userId: string;
  product: string;
  /** ISO time; null for something that doesn't expire. */
  expiresAt: string | null;
  revoked: boolean;
  updatedAt: string;
}

/** Everything the API needs from storage. D1 in production, an in-memory map in tests. */
export interface TalkTurn { day: string; n: number; you: string; it: string }
export interface TalkPromise { day: string; kind: string; target: number }
/** A turn the owner flagged: what they said and what it answered. */
export interface TalkReport { day: string; you: string; it: string }
/** What a note is about (docs/design/43 §4): a fact, a like, a goal, a plan of theirs, or an event that passes. */
export type NoteKind = "fact" | "like" | "goal" | "plan" | "event";
export const NOTE_KINDS: readonly NoteKind[] = ["fact", "like", "goal", "plan", "event"];
export interface TalkNote { id: string; text: string; at: string; kind: NoteKind; until: string | null; mine: boolean }
export type NewNote = Omit<TalkNote, "id">;
/** The short profile of the owner it always has in mind: rewritten from the notes weekly, or as the owner wrote it. */
export interface TalkProfile { text: string; at: string; by: "pet" | "owner" }

interface NoteRow { id: string; text: string; at: string; kind: string; until: string | null; mine: number }
const noteOf = (r: NoteRow): TalkNote => ({ id: r.id, text: r.text, at: r.at, kind: (NOTE_KINDS as readonly string[]).includes(r.kind) ? (r.kind as NoteKind) : "fact", until: r.until ?? null, mine: r.mine === 1 });

export interface Store {
  createUser(id: string, tokenHash: string, now: string): Promise<void>;
  userIdForToken(tokenHash: string): Promise<string | null>;
  /** Another device's token for the same account. */
  addToken(userId: string, tokenHash: string, now: string): Promise<void>;
  /** The account linked to this Apple account (Sign in with Apple `sub`). */
  appleUser(sub: string): Promise<string | null>;
  appleSubOf(userId: string): Promise<string | null>;
  setAppleSub(userId: string, sub: string): Promise<void>;
  /** Inserts or updates by original transaction; the purchase moves to `userId` if another account had it. */
  savePurchase(row: PurchaseRow): Promise<void>;
  purchasesOf(userId: string): Promise<PurchaseRow[]>;
  /** Who holds a subscription (by its original transaction), if anyone yet. */
  purchaseOwner(originalId: string): Promise<string | null>;
  /** One more settled day in this 2,000-step band (anonymous: no user, no date). */
  countStepBand(band: number): Promise<void>;
  /** The lighthouse (docs/design/39 §6.3), anonymous: a week's lights and its target, or null before its first light. */
  beacon(week: string): Promise<{ lights: number; target: number } | null>;
  /** One more light in a week; the first sets the target. */
  addLight(week: string, target: number): Promise<void>;
  /** Anonymous talk counters (docs/design/44 §3.4): one per month and kind, no user, no words. */
  /** The site's waitlist (docs/design/10): one row per email; a second sign-up leaves the first as it was. */
  joinWaitlist(email: string, lang: string, now: string): Promise<void>;
  countTalk(month: string, kinds: string[]): Promise<void>;
  talkEvents(month: string): Promise<Record<string, number>>;
  /** The line already written for this day and scene: its text (empty if the try failed), or null if none yet. */
  getLine(userId: string, date: string, scene: string): Promise<string | null>;
  putLine(userId: string, date: string, scene: string, text: string): Promise<void>;
  /** Talk since `sinceDay`, oldest first. */
  talkTurns(userId: string, sinceDay: string): Promise<TalkTurn[]>;
  /** Adds one turn and drops anything before `keepFrom`. */
  /** Keeps a turn and drops those before `keepFrom`: returns the new turn's number and the keys it dropped. */
  addTalkTurn(userId: string, day: string, you: string, it: string, keepFrom: string): Promise<{ n: number; dropped: TurnKey[] }>;
  /** Every kept turn's key (to forget their meaning too). */
  talkTurnKeys(userId: string): Promise<TurnKey[]>;
  /** These turns, oldest first (the ones semantic recall found). */
  turnsAt(userId: string, keys: TurnKey[]): Promise<TalkTurn[]>;
  talkNotes(userId: string): Promise<TalkNote[]>;
  /** Keeps a note (newest last); past `limit` the oldest it wrote itself goes first. Returns the note. */
  addTalkNote(userId: string, note: NewNote, limit: number): Promise<TalkNote>;
  /** Changes a note's words, kind or end; null when there's no such note. */
  editTalkNote(userId: string, id: string, change: Partial<Pick<TalkNote, "text" | "kind" | "until">>): Promise<TalkNote | null>;
  deleteTalkNote(userId: string, id: string): Promise<void>;
  /** Drops notes whose end is before `today` ("Friday's exam" on Saturday). */
  dropPastNotes(userId: string, today: string): Promise<void>;
  talkProfile(userId: string): Promise<TalkProfile | null>;
  setTalkProfile(userId: string, profile: TalkProfile | null): Promise<void>;
  /** Older turns (before `before`) that share any of `words`, newest first, at most `limit`. */
  searchTurns(userId: string, before: string, words: string[], limit: number): Promise<TalkTurn[]>;
  /** Everything it remembers: notes, profile and the conversation. */
  forgetAll(userId: string): Promise<void>;
  /** A turn the owner flagged as wrong (docs/design/44 §3.4); false once they've flagged `perDay` today. Drops ones
   * older than 90 days. */
  addTalkReport(userId: string, r: TalkReport, perDay: number): Promise<boolean>;
  talkReports(userId: string): Promise<TalkReport[]>;
  /** One promise per kind per day: a new one replaces it. */
  addTalkPromise(userId: string, p: TalkPromise): Promise<void>;
  talkPromises(userId: string, day: string): Promise<TalkPromise[]>;
  getGame(userId: string): Promise<{ state: GameState; rev: number } | null>;
  /** Inserts when `rev` is 0, otherwise updates only if the stored rev still matches. Returns false on a lost race. */
  saveGame(userId: string, state: GameState, rev: number, now: string, days?: DayRow[]): Promise<boolean>;
  getDay(userId: string, date: string): Promise<DayRow | null>;
  listDays(userId: string): Promise<DayRow[]>;
  deleteUser(userId: string): Promise<void>;
  /** The config every settle uses right now, or null for the numbers built into packages/game. */
  activeConfig(): Promise<ConfigRow | null>;
  getConfig(version: string): Promise<ConfigRow | null>;
  /** Store a config version and make it the active one. */
  publishConfig(row: ConfigRow, now: string): Promise<void>;

  // Friends
  friendCode(userId: string): Promise<string | null>;
  /** False if another account already has this code. */
  setFriendCode(userId: string, code: string): Promise<boolean>;
  userIdForCode(code: string): Promise<string | null>;
  addFriendship(a: string, b: string, now: string): Promise<void>;
  removeFriendship(a: string, b: string): Promise<void>;
  friendIds(userId: string): Promise<string[]>;
  addSpar(row: SparRow): Promise<void>;
  /** Spars this player is in (either side) on or after `since`, newest first. */
  sparsFor(userId: string, since: string): Promise<SparRow[]>;
  /** Spars between two players (either direction), newest first. */
  sparsBetween(a: string, b: string, limit: number): Promise<SparRow[]>;
  /** Sets this player's reaction once; returns the row, or null if it isn't theirs or they already answered. */
  react(id: string, userId: string, emoji: string): Promise<SparRow | null>;

  // Gifts
  /** False if the sender already gave this friend something that day. */
  addGift(row: GiftRow): Promise<boolean>;
  /** Unopened gifts waiting for this player, newest first. */
  giftsWaiting(receiver: string): Promise<GiftRow[]>;
  /** Who this player has given a gift to on `date`. */
  giftedOn(sender: string, date: string): Promise<string[]>;
  /** Marks the gift opened; returns it, or null if it isn't theirs or was already opened. */
  openGift(id: string, receiver: string, now: string): Promise<GiftRow | null>;

  // Squads
  squadOf(userId: string): Promise<string | null>;
  squadMembers(squadId: string): Promise<string[]>;
  createSquad(id: string, userId: string, now: string): Promise<void>;
  /** Moves the player into the squad (leaving any other); empty squads are removed. */
  joinSquad(squadId: string, userId: string, now: string): Promise<void>;
  leaveSquad(userId: string): Promise<void>;
  invite(squadId: string, from: string, to: string, now: string): Promise<void>;
  invitesFor(userId: string): Promise<{ squadId: string; from: string }[]>;
  invitesFrom(squadId: string): Promise<string[]>;
  dropInvite(squadId: string, to: string): Promise<void>;
}

const sparRow = (r: Record<string, unknown>): SparRow => ({
  id: r.id as string,
  challenger: r.challenger as string,
  defender: r.defender as string,
  date: r.date as string,
  attack: r.attack as string,
  defence: r.defence as string,
  result: r.result as string,
  challengerReaction: (r.challenger_reaction as string | null) ?? null,
  defenderReaction: (r.defender_reaction as string | null) ?? null,
  createdAt: r.created_at as string,
});

const giftRow = (r: Record<string, unknown>): GiftRow => ({
  id: r.id as string,
  sender: r.sender as string,
  receiver: r.receiver as string,
  date: r.date as string,
  item: r.item as string,
  rare: r.rare === 1,
  openedAt: (r.opened_at as string | null) ?? null,
  createdAt: r.created_at as string,
});

export function d1Store(db: D1Database): Store {
  const dayRow = (r: Record<string, unknown>): DayRow => ({
    date: r.date as string,
    input: JSON.parse(r.input as string),
    response: r.response == null ? null : JSON.parse(r.response as string),
    filled: r.filled === 1,
    configVersion: (r.config_version as string | null) ?? "builtin",
  });
  return {
    async createUser(id, tokenHash, now) {
      await db.prepare("INSERT INTO users (id, token_hash, created_at) VALUES (?, ?, ?)").bind(id, tokenHash, now).run();
    },
    async userIdForToken(tokenHash) {
      const r = await db
        .prepare("SELECT id FROM users WHERE token_hash = ?1 UNION ALL SELECT user_id AS id FROM tokens WHERE token_hash = ?1 LIMIT 1")
        .bind(tokenHash)
        .first<{ id: string }>();
      return r?.id ?? null;
    },
    async addToken(userId, tokenHash, now) {
      await db.prepare("INSERT INTO tokens (token_hash, user_id, created_at) VALUES (?, ?, ?)").bind(tokenHash, userId, now).run();
    },
    async appleUser(sub) {
      return (await db.prepare("SELECT id FROM users WHERE apple_sub = ?").bind(sub).first<{ id: string }>())?.id ?? null;
    },
    async appleSubOf(userId) {
      return (await db.prepare("SELECT apple_sub FROM users WHERE id = ?").bind(userId).first<{ apple_sub: string | null }>())?.apple_sub ?? null;
    },
    async setAppleSub(userId, sub) {
      await db.prepare("UPDATE users SET apple_sub = ? WHERE id = ?").bind(sub, userId).run();
    },
    async savePurchase(r) {
      await db
        .prepare(
          "INSERT INTO purchases (original_id, user_id, product, expires_at, revoked, updated_at) VALUES (?, ?, ?, ?, ?, ?) ON CONFLICT(original_id) DO UPDATE SET user_id = excluded.user_id, product = excluded.product, expires_at = excluded.expires_at, revoked = excluded.revoked, updated_at = excluded.updated_at",
        )
        .bind(r.originalId, r.userId, r.product, r.expiresAt, r.revoked ? 1 : 0, r.updatedAt)
        .run();
    },
    async getLine(userId, date, scene) {
      return (await db.prepare("SELECT text FROM lines WHERE user_id = ? AND date = ? AND scene = ?").bind(userId, date, scene).first<{ text: string }>())?.text ?? null;
    },
    async putLine(userId, date, scene, text) {
      await db.prepare("INSERT OR IGNORE INTO lines (user_id, date, scene, text) VALUES (?, ?, ?, ?)").bind(userId, date, scene, text).run();
    },
    async talkTurns(userId, sinceDay) {
      const { results } = await db.prepare("SELECT day, n, you, it FROM talk_turns WHERE user_id = ? AND day >= ? ORDER BY day, n").bind(userId, sinceDay).all<TalkTurn>();
      return results;
    },
    async addTalkTurn(userId, day, you, it, keepFrom) {
      const { results: dropped } = await db.prepare("SELECT day, n FROM talk_turns WHERE user_id = ? AND day < ?").bind(userId, keepFrom).all<TurnKey>();
      await db.batch([
        db.prepare("INSERT INTO talk_turns (user_id, day, n, you, it) SELECT ?, ?, COALESCE(MAX(n), 0) + 1, ?, ? FROM talk_turns WHERE user_id = ? AND day = ?").bind(userId, day, you, it, userId, day),
        db.prepare("DELETE FROM talk_turns WHERE user_id = ? AND day < ?").bind(userId, keepFrom),
      ]);
      const last = await db.prepare("SELECT MAX(n) AS n FROM talk_turns WHERE user_id = ? AND day = ?").bind(userId, day).first<{ n: number }>();
      return { n: last?.n ?? 1, dropped };
    },
    async talkTurnKeys(userId) {
      const { results } = await db.prepare("SELECT day, n FROM talk_turns WHERE user_id = ?").bind(userId).all<TurnKey>();
      return results;
    },
    async turnsAt(userId, keys) {
      if (!keys.length) return [];
      const where = keys.map(() => "(day = ? AND n = ?)").join(" OR ");
      const { results } = await db.prepare(`SELECT day, n, you, it FROM talk_turns WHERE user_id = ? AND (${where}) ORDER BY day, n`).bind(userId, ...keys.flatMap((k) => [k.day, k.n])).all<TalkTurn>();
      return results;
    },
    async talkNotes(userId) {
      const { results } = await db.prepare("SELECT id, text, at, kind, until, mine FROM talk_notes WHERE user_id = ? ORDER BY at, id").bind(userId).all<NoteRow>();
      return results.map(noteOf);
    },
    async addTalkNote(userId, n, limit) {
      const note: TalkNote = { id: crypto.randomUUID().slice(0, 8), ...n };
      await db.batch([
        db.prepare("INSERT INTO talk_notes (user_id, id, text, at, kind, until, mine) VALUES (?, ?, ?, ?, ?, ?, ?)").bind(userId, note.id, n.text, n.at, n.kind, n.until, n.mine ? 1 : 0),
        db.prepare("DELETE FROM talk_notes WHERE user_id = ? AND id NOT IN (SELECT id FROM talk_notes WHERE user_id = ? ORDER BY mine DESC, at DESC, id DESC LIMIT ?)").bind(userId, userId, limit),
      ]);
      return note;
    },
    async editTalkNote(userId, id, change) {
      const row = await db.prepare("SELECT id, text, at, kind, until, mine FROM talk_notes WHERE user_id = ? AND id = ?").bind(userId, id).first<NoteRow>();
      if (!row) return null;
      const note = { ...noteOf(row), ...change };
      await db.prepare("UPDATE talk_notes SET text = ?, kind = ?, until = ? WHERE user_id = ? AND id = ?").bind(note.text, note.kind, note.until, userId, id).run();
      return note;
    },
    async deleteTalkNote(userId, id) {
      await db.prepare("DELETE FROM talk_notes WHERE user_id = ? AND id = ?").bind(userId, id).run();
    },
    async dropPastNotes(userId, today) {
      await db.prepare("DELETE FROM talk_notes WHERE user_id = ? AND until IS NOT NULL AND until < ?").bind(userId, today).run();
    },
    async talkProfile(userId) {
      return (await db.prepare("SELECT text, at, by FROM talk_profile WHERE user_id = ?").bind(userId).first<TalkProfile>()) ?? null;
    },
    async setTalkProfile(userId, p) {
      if (!p) await db.prepare("DELETE FROM talk_profile WHERE user_id = ?").bind(userId).run();
      else await db.prepare("INSERT OR REPLACE INTO talk_profile (user_id, text, at, by) VALUES (?, ?, ?, ?)").bind(userId, p.text, p.at, p.by).run();
    },
    async searchTurns(userId, before, words, limit) {
      if (!words.length) return [];
      const like = words.map(() => "(you LIKE ? ESCAPE '\\' OR it LIKE ? ESCAPE '\\')").join(" OR ");
      const args = words.flatMap((w) => { const p = `%${w.replace(/[\\%_]/g, (c) => `\\${c}`)}%`; return [p, p]; });
      const { results } = await db.prepare(`SELECT day, n, you, it FROM talk_turns WHERE user_id = ? AND day < ? AND (${like}) ORDER BY day DESC, n DESC LIMIT ?`).bind(userId, before, ...args, limit).all<TalkTurn>();
      return results;
    },
    async forgetAll(userId) {
      await db.batch([
        db.prepare("DELETE FROM talk_notes WHERE user_id = ?").bind(userId),
        db.prepare("DELETE FROM talk_turns WHERE user_id = ?").bind(userId),
        db.prepare("DELETE FROM talk_profile WHERE user_id = ?").bind(userId),
        db.prepare("DELETE FROM talk_reports WHERE user_id = ?").bind(userId),
      ]);
    },
    async addTalkReport(userId, r, perDay) {
      const n = await db.prepare("SELECT COUNT(*) AS n FROM talk_reports WHERE user_id = ? AND day = ?").bind(userId, r.day).first<{ n: number }>();
      if ((n?.n ?? 0) >= perDay) return false;
      await db.batch([
        db.prepare("DELETE FROM talk_reports WHERE day < ?").bind(addDays(r.day, -90)),
        db.prepare("INSERT INTO talk_reports (user_id, day, you, it) VALUES (?, ?, ?, ?)").bind(userId, r.day, r.you, r.it),
      ]);
      return true;
    },
    async talkReports(userId) {
      const { results } = await db.prepare("SELECT day, you, it FROM talk_reports WHERE user_id = ? ORDER BY day").bind(userId).all<TalkReport>();
      return results;
    },
    async addTalkPromise(userId, p) {
      await db.prepare("INSERT OR REPLACE INTO talk_promises (user_id, day, kind, target) VALUES (?, ?, ?, ?)").bind(userId, p.day, p.kind, p.target).run();
    },
    async talkPromises(userId, day) {
      const { results } = await db.prepare("SELECT day, kind, target FROM talk_promises WHERE user_id = ? AND day = ?").bind(userId, day).all<TalkPromise>();
      return results;
    },
    async beacon(week) {
      return (await db.prepare("SELECT lights, target FROM beacon WHERE week = ?").bind(week).first<{ lights: number; target: number }>()) ?? null;
    },
    async addLight(week, target) {
      await db.prepare("INSERT INTO beacon (week, lights, target) VALUES (?, 1, ?) ON CONFLICT(week) DO UPDATE SET lights = lights + 1").bind(week, target).run();
    },
    async joinWaitlist(email, lang, now) {
      await db.prepare("INSERT INTO waitlist (email, lang, created_at) VALUES (?, ?, ?) ON CONFLICT(email) DO NOTHING").bind(email, lang, now).run();
    },
    async countTalk(month, kinds) {
      if (!kinds.length) return;
      await db.batch(kinds.map((k) => db.prepare("INSERT INTO talk_events (month, kind, n) VALUES (?, ?, 1) ON CONFLICT(month, kind) DO UPDATE SET n = n + 1").bind(month, k)));
    },
    async talkEvents(month) {
      const { results } = await db.prepare("SELECT kind, n FROM talk_events WHERE month = ?").bind(month).all<{ kind: string; n: number }>();
      return Object.fromEntries(results.map((r) => [r.kind, r.n]));
    },
    async countStepBand(band) {
      await db.prepare("INSERT INTO step_bands (band, days) VALUES (?, 1) ON CONFLICT(band) DO UPDATE SET days = days + 1").bind(band).run();
    },
    async purchaseOwner(originalId) {
      return (await db.prepare("SELECT user_id FROM purchases WHERE original_id = ?").bind(originalId).first<{ user_id: string }>())?.user_id ?? null;
    },
    async purchasesOf(userId) {
      const { results } = await db.prepare("SELECT * FROM purchases WHERE user_id = ?").bind(userId).all<Record<string, unknown>>();
      return results.map((r) => ({ originalId: r.original_id as string, userId: r.user_id as string, product: r.product as string, expiresAt: (r.expires_at as string | null) ?? null, revoked: r.revoked === 1, updatedAt: r.updated_at as string }));
    },
    async getGame(userId) {
      const r = await db.prepare("SELECT state, rev FROM games WHERE user_id = ?").bind(userId).first<{ state: string; rev: number }>();
      return r ? { state: JSON.parse(r.state), rev: r.rev } : null;
    },
    async saveGame(userId, state, rev, now, days = []) {
      const json = JSON.stringify(state);
      const writeId = crypto.randomUUID();
      const write =
        rev === 0
          ? db.prepare("INSERT INTO games (user_id, state, rev, write_id, updated_at) VALUES (?, ?, 1, ?, ?) ON CONFLICT(user_id) DO NOTHING").bind(userId, json, writeId, now)
          : db.prepare("UPDATE games SET state = ?, rev = rev + 1, write_id = ?, updated_at = ? WHERE user_id = ? AND rev = ?").bind(json, writeId, now, userId, rev);
      // One transaction. A lost race makes the state write change 0 rows without failing the batch, so each
      // day row is only inserted if the game row now carries this write's id.
      const inserts = days.map((d) =>
        db
          .prepare(
            "INSERT OR REPLACE INTO days (user_id, date, input, response, filled, created_at, config_version) " +
              "SELECT ?, ?, ?, ?, ?, ?, ? WHERE (SELECT write_id FROM games WHERE user_id = ?) = ?",
          )
          .bind(userId, d.date, JSON.stringify(d.input), d.response == null ? null : JSON.stringify(d.response), d.filled ? 1 : 0, now, d.configVersion, userId, writeId),
      );
      const [res] = await db.batch([write, ...inserts]);
      return res!.meta.changes === 1;
    },
    async getDay(userId, date) {
      const r = await db.prepare("SELECT date, input, response, filled, config_version FROM days WHERE user_id = ? AND date = ?").bind(userId, date).first();
      return r ? dayRow(r) : null;
    },
    async listDays(userId) {
      const { results } = await db.prepare("SELECT date, input, response, filled, config_version FROM days WHERE user_id = ? ORDER BY date").bind(userId).all();
      return results.map(dayRow);
    },
    async deleteUser(userId) {
      await db.batch([
        db.prepare("DELETE FROM squad_invites WHERE from_id = ? OR to_id = ?").bind(userId, userId),
        db.prepare("DELETE FROM squad_members WHERE user_id = ?").bind(userId),
        db.prepare("DELETE FROM spars WHERE challenger = ? OR defender = ?").bind(userId, userId),
        db.prepare("DELETE FROM gifts WHERE sender = ? OR receiver = ?").bind(userId, userId),
        db.prepare("DELETE FROM friends WHERE user_id = ? OR friend_id = ?").bind(userId, userId),
        db.prepare("DELETE FROM days WHERE user_id = ?").bind(userId),
        db.prepare("DELETE FROM lines WHERE user_id = ?").bind(userId),
        db.prepare("DELETE FROM talk_notes WHERE user_id = ?").bind(userId),
        db.prepare("DELETE FROM talk_turns WHERE user_id = ?").bind(userId),
        db.prepare("DELETE FROM talk_promises WHERE user_id = ?").bind(userId),
        db.prepare("DELETE FROM talk_profile WHERE user_id = ?").bind(userId),
        db.prepare("DELETE FROM talk_reports WHERE user_id = ?").bind(userId),
        db.prepare("DELETE FROM games WHERE user_id = ?").bind(userId),
        db.prepare("DELETE FROM tokens WHERE user_id = ?").bind(userId),
        db.prepare("DELETE FROM purchases WHERE user_id = ?").bind(userId),
        db.prepare("DELETE FROM users WHERE id = ?").bind(userId),
      ]);
    },
    async activeConfig() {
      return (await db.prepare("SELECT version, body FROM configs WHERE active = 1").first<ConfigRow>()) ?? null;
    },
    async getConfig(version) {
      return (await db.prepare("SELECT version, body FROM configs WHERE version = ?").bind(version).first<ConfigRow>()) ?? null;
    },
    async publishConfig(row, now) {
      await db.batch([
        db.prepare("UPDATE configs SET active = 0 WHERE active = 1"),
        db.prepare("INSERT INTO configs (version, body, active, created_at) VALUES (?, ?, 1, ?) ON CONFLICT(version) DO UPDATE SET active = 1").bind(row.version, row.body, now),
      ]);
    },
    async friendCode(userId) {
      return (await db.prepare("SELECT code FROM users WHERE id = ?").bind(userId).first<{ code: string | null }>())?.code ?? null;
    },
    async setFriendCode(userId, code) {
      try {
        await db.prepare("UPDATE users SET code = ? WHERE id = ? AND code IS NULL").bind(code, userId).run();
        return true;
      } catch {
        return false; // unique index: someone has it
      }
    },
    async userIdForCode(code) {
      return (await db.prepare("SELECT id FROM users WHERE code = ?").bind(code).first<{ id: string }>())?.id ?? null;
    },
    async addFriendship(a, b, now) {
      await db.batch([
        db.prepare("INSERT OR IGNORE INTO friends (user_id, friend_id, created_at) VALUES (?, ?, ?)").bind(a, b, now),
        db.prepare("INSERT OR IGNORE INTO friends (user_id, friend_id, created_at) VALUES (?, ?, ?)").bind(b, a, now),
      ]);
    },
    async removeFriendship(a, b) {
      await db.prepare("DELETE FROM friends WHERE (user_id = ? AND friend_id = ?) OR (user_id = ? AND friend_id = ?)").bind(a, b, b, a).run();
    },
    async friendIds(userId) {
      const { results } = await db.prepare("SELECT friend_id FROM friends WHERE user_id = ? ORDER BY created_at").bind(userId).all<{ friend_id: string }>();
      return results.map((r) => r.friend_id);
    },
    async addSpar(row) {
      await db
        .prepare("INSERT INTO spars (id, challenger, defender, date, attack, defence, result, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)")
        .bind(row.id, row.challenger, row.defender, row.date, row.attack, row.defence, row.result, row.createdAt)
        .run();
    },
    async sparsFor(userId, since) {
      const { results } = await db
        .prepare("SELECT * FROM spars WHERE (challenger = ? OR defender = ?) AND date >= ? ORDER BY created_at DESC LIMIT 50")
        .bind(userId, userId, since)
        .all();
      return results.map(sparRow);
    },
    async sparsBetween(a, b, limit) {
      const { results } = await db
        .prepare("SELECT * FROM spars WHERE (challenger = ? AND defender = ?) OR (challenger = ? AND defender = ?) ORDER BY created_at DESC LIMIT ?")
        .bind(a, b, b, a, limit)
        .all();
      return results.map(sparRow);
    },
    async react(id, userId, emoji) {
      await db
        .prepare(
          "UPDATE spars SET challenger_reaction = CASE WHEN challenger = ?1 AND challenger_reaction IS NULL THEN ?2 ELSE challenger_reaction END, " +
            "defender_reaction = CASE WHEN defender = ?1 AND defender_reaction IS NULL THEN ?2 ELSE defender_reaction END WHERE id = ?3",
        )
        .bind(userId, emoji, id)
        .run();
      const r = await db.prepare("SELECT * FROM spars WHERE id = ?").bind(id).first();
      return r ? sparRow(r) : null;
    },
    async addGift(row) {
      const r = await db
        .prepare("INSERT OR IGNORE INTO gifts (id, sender, receiver, date, item, rare, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)")
        .bind(row.id, row.sender, row.receiver, row.date, row.item, row.rare ? 1 : 0, row.createdAt)
        .run();
      return r.meta.changes === 1;
    },
    async giftsWaiting(receiver) {
      const { results } = await db.prepare("SELECT * FROM gifts WHERE receiver = ? AND opened_at IS NULL ORDER BY created_at DESC LIMIT 30").bind(receiver).all();
      return results.map(giftRow);
    },
    async giftedOn(sender, date) {
      const { results } = await db.prepare("SELECT receiver FROM gifts WHERE sender = ? AND date = ?").bind(sender, date).all<{ receiver: string }>();
      return results.map((r) => r.receiver);
    },
    async openGift(id, receiver, now) {
      const r = await db.prepare("UPDATE gifts SET opened_at = ? WHERE id = ? AND receiver = ? AND opened_at IS NULL").bind(now, id, receiver).run();
      if (r.meta.changes !== 1) return null;
      const row = await db.prepare("SELECT * FROM gifts WHERE id = ?").bind(id).first();
      return row ? giftRow(row) : null;
    },
    async squadOf(userId) {
      return (await db.prepare("SELECT squad_id FROM squad_members WHERE user_id = ?").bind(userId).first<{ squad_id: string }>())?.squad_id ?? null;
    },
    async squadMembers(squadId) {
      const { results } = await db.prepare("SELECT user_id FROM squad_members WHERE squad_id = ? ORDER BY joined_at").bind(squadId).all<{ user_id: string }>();
      return results.map((r) => r.user_id);
    },
    async createSquad(id, userId, now) {
      await db.batch([
        db.prepare("INSERT INTO squads (id, created_at) VALUES (?, ?)").bind(id, now),
        db.prepare("INSERT INTO squad_members (user_id, squad_id, joined_at) VALUES (?, ?, ?) ON CONFLICT(user_id) DO UPDATE SET squad_id = excluded.squad_id, joined_at = excluded.joined_at").bind(userId, id, now),
      ]);
    },
    async joinSquad(squadId, userId, now) {
      await db.batch([
        db.prepare("INSERT INTO squad_members (user_id, squad_id, joined_at) VALUES (?, ?, ?) ON CONFLICT(user_id) DO UPDATE SET squad_id = excluded.squad_id, joined_at = excluded.joined_at").bind(userId, squadId, now),
        db.prepare("DELETE FROM squad_invites WHERE squad_id = ? AND to_id = ?").bind(squadId, userId),
        db.prepare("DELETE FROM squads WHERE id NOT IN (SELECT squad_id FROM squad_members)"),
      ]);
    },
    async leaveSquad(userId) {
      await db.batch([
        db.prepare("DELETE FROM squad_members WHERE user_id = ?").bind(userId),
        db.prepare("DELETE FROM squads WHERE id NOT IN (SELECT squad_id FROM squad_members)"),
      ]);
    },
    async invite(squadId, from, to, now) {
      await db.prepare("INSERT OR REPLACE INTO squad_invites (squad_id, from_id, to_id, created_at) VALUES (?, ?, ?, ?)").bind(squadId, from, to, now).run();
    },
    async invitesFor(userId) {
      const { results } = await db.prepare("SELECT squad_id, from_id FROM squad_invites WHERE to_id = ? ORDER BY created_at DESC").bind(userId).all<{ squad_id: string; from_id: string }>();
      return results.map((r) => ({ squadId: r.squad_id, from: r.from_id }));
    },
    async invitesFrom(squadId) {
      const { results } = await db.prepare("SELECT to_id FROM squad_invites WHERE squad_id = ?").bind(squadId).all<{ to_id: string }>();
      return results.map((r) => r.to_id);
    },
    async dropInvite(squadId, to) {
      await db.prepare("DELETE FROM squad_invites WHERE squad_id = ? AND to_id = ?").bind(squadId, to).run();
    },
  };
}

/** For tests and local scripts. Stores copies so callers can't mutate what's "in the database". */
export function memoryStore(): Store {
  const users = new Map<string, string>(); // token hash → user id
  const games = new Map<string, { state: string; rev: number }>();
  const days = new Map<string, Map<string, DayRow>>();
  const configs = new Map<string, ConfigRow>();
  const codes = new Map<string, string>(); // user id → code
  const friendships = new Map<string, Map<string, string>>(); // user id → friend id → since
  const spars: SparRow[] = [];
  const gifts: GiftRow[] = [];
  const members = new Map<string, { squad: string; at: string }>(); // user id → squad
  let invites: { squadId: string; from: string; to: string; at: string }[] = [];
  let active: string | null = null;
  const apple = new Map<string, string>(); // user id → Apple sub
  const purchases = new Map<string, PurchaseRow>();
  const bands = new Map<number, number>();
  const beacons = new Map<string, { lights: number; target: number }>();
  const lines = new Map<string, string>();
  const turns = new Map<string, TalkTurn[]>();
  const notes = new Map<string, TalkNote[]>();
  const profiles = new Map<string, TalkProfile>();
  const promises = new Map<string, TalkPromise[]>();
  const reports = new Map<string, TalkReport[]>();
  const events = new Map<string, number>(); // month|kind → n
  const waitlist = new Map<string, { lang: string; createdAt: string }>(); // email → where and when
  const copy = <T>(x: T): T => structuredClone(x);
  return {
    async createUser(id, tokenHash) {
      users.set(tokenHash, id);
    },
    async userIdForToken(tokenHash) {
      return users.get(tokenHash) ?? null;
    },
    async addToken(userId, tokenHash) {
      users.set(tokenHash, userId);
    },
    async appleUser(sub) {
      for (const [id, s] of apple) if (s === sub) return id;
      return null;
    },
    async appleSubOf(userId) {
      return apple.get(userId) ?? null;
    },
    async setAppleSub(userId, sub) {
      apple.set(userId, sub);
    },
    async savePurchase(r) {
      purchases.set(r.originalId, copy(r));
    },
    async getLine(userId, date, scene) {
      return lines.get(`${userId}|${date}|${scene}`) ?? null;
    },
    async putLine(userId, date, scene, text) {
      if (!lines.has(`${userId}|${date}|${scene}`)) lines.set(`${userId}|${date}|${scene}`, text);
    },
    async talkTurns(userId, sinceDay) {
      return (turns.get(userId) ?? []).filter((t) => t.day >= sinceDay).map(copy);
    },
    async addTalkTurn(userId, day, you, it, keepFrom) {
      const all = turns.get(userId) ?? [];
      const dropped = all.filter((t) => t.day < keepFrom).map((t) => ({ day: t.day, n: t.n }));
      const mine = all.filter((t) => t.day >= keepFrom);
      const n = mine.filter((t) => t.day === day).length + 1;
      mine.push({ day, n, you, it });
      turns.set(userId, mine);
      return { n, dropped };
    },
    async talkTurnKeys(userId) {
      return (turns.get(userId) ?? []).map((t) => ({ day: t.day, n: t.n }));
    },
    async turnsAt(userId, keys) {
      return (turns.get(userId) ?? []).filter((t) => keys.some((k) => k.day === t.day && k.n === t.n)).map(copy);
    },
    async talkNotes(userId) {
      return (notes.get(userId) ?? []).map(copy);
    },
    async addTalkNote(userId, n, limit) {
      const note: TalkNote = { id: crypto.randomUUID().slice(0, 8), ...n };
      let all = [...(notes.get(userId) ?? []), note];
      // past the limit the oldest it wrote itself goes first, then the owner's own
      while (all.length > limit) {
        const i = all.findIndex((x) => !x.mine);
        all.splice(i >= 0 ? i : 0, 1);
      }
      notes.set(userId, all);
      return copy(note);
    },
    async editTalkNote(userId, id, change) {
      const all = notes.get(userId) ?? [];
      const i = all.findIndex((x) => x.id === id);
      if (i < 0) return null;
      all[i] = { ...all[i]!, ...change };
      return copy(all[i]!);
    },
    async dropPastNotes(userId, today) {
      notes.set(userId, (notes.get(userId) ?? []).filter((x) => !x.until || x.until >= today));
    },
    async talkProfile(userId) {
      const p = profiles.get(userId);
      return p ? copy(p) : null;
    },
    async setTalkProfile(userId, p) {
      if (p) profiles.set(userId, copy(p));
      else profiles.delete(userId);
    },
    async searchTurns(userId, before, words, limit) {
      return (turns.get(userId) ?? [])
        .filter((t) => t.day < before && words.some((w) => t.you.includes(w) || t.it.includes(w)))
        .reverse()
        .slice(0, limit)
        .map(copy);
    },
    async forgetAll(userId) {
      notes.delete(userId);
      turns.delete(userId);
      profiles.delete(userId);
      reports.delete(userId);
    },
    async addTalkReport(userId, r, perDay) {
      const mine = (reports.get(userId) ?? []).filter((x) => x.day >= addDays(r.day, -90));
      if (mine.filter((x) => x.day === r.day).length >= perDay) return false;
      reports.set(userId, [...mine, copy(r)]);
      return true;
    },
    async talkReports(userId) {
      return (reports.get(userId) ?? []).map(copy);
    },
    async addTalkPromise(userId, p) {
      promises.set(userId, [...(promises.get(userId) ?? []).filter((x) => !(x.day === p.day && x.kind === p.kind)), copy(p)]);
    },
    async talkPromises(userId, day) {
      return (promises.get(userId) ?? []).filter((x) => x.day === day).map(copy);
    },
    async deleteTalkNote(userId, id) {
      notes.set(userId, (notes.get(userId) ?? []).filter((n) => n.id !== id));
    },
    async beacon(week) {
      const b = beacons.get(week);
      return b ? { ...b } : null;
    },
    async addLight(week, target) {
      const b = beacons.get(week);
      beacons.set(week, b ? { ...b, lights: b.lights + 1 } : { lights: 1, target });
    },
    async joinWaitlist(email, lang, now) {
      if (!waitlist.has(email)) waitlist.set(email, { lang, createdAt: now });
    },
    async countTalk(month, kinds) {
      for (const k of kinds) events.set(`${month}|${k}`, (events.get(`${month}|${k}`) ?? 0) + 1);
    },
    async talkEvents(month) {
      return Object.fromEntries([...events].filter(([k]) => k.startsWith(`${month}|`)).map(([k, n]) => [k.slice(month.length + 1), n]));
    },
    async countStepBand(band) {
      bands.set(band, (bands.get(band) ?? 0) + 1);
    },
    async purchaseOwner(originalId) {
      return purchases.get(originalId)?.userId ?? null;
    },
    async purchasesOf(userId) {
      return [...purchases.values()].filter((p) => p.userId === userId).map(copy);
    },
    async getGame(userId) {
      const g = games.get(userId);
      return g ? { state: JSON.parse(g.state), rev: g.rev } : null;
    },
    async saveGame(userId, state, rev, _now, newDays = []) {
      const g = games.get(userId);
      if (rev === 0 ? g : g?.rev !== rev) return false;
      games.set(userId, { state: JSON.stringify(state), rev: rev + 1 });
      const mine = days.get(userId) ?? new Map<string, DayRow>();
      for (const d of newDays) mine.set(d.date, copy(d));
      days.set(userId, mine);
      return true;
    },
    async getDay(userId, date) {
      const d = days.get(userId)?.get(date);
      return d ? copy(d) : null;
    },
    async listDays(userId) {
      return [...(days.get(userId)?.values() ?? [])].sort((a, b) => a.date.localeCompare(b.date)).map(copy);
    },
    async deleteUser(userId) {
      for (const [hash, id] of users) if (id === userId) users.delete(hash);
      apple.delete(userId);
      for (const [k, p] of purchases) if (p.userId === userId) purchases.delete(k);
      games.delete(userId);
      days.delete(userId);
      turns.delete(userId);
      notes.delete(userId);
      profiles.delete(userId);
      promises.delete(userId);
      reports.delete(userId);
      for (const k of lines.keys()) if (k.startsWith(`${userId}|`)) lines.delete(k);
      codes.delete(userId);
      friendships.delete(userId);
      for (const m of friendships.values()) m.delete(userId);
      for (let i = spars.length - 1; i >= 0; i--) if (spars[i].challenger === userId || spars[i].defender === userId) spars.splice(i, 1);
      for (let i = gifts.length - 1; i >= 0; i--) if (gifts[i].sender === userId || gifts[i].receiver === userId) gifts.splice(i, 1);
      members.delete(userId);
      invites = invites.filter((i) => i.from !== userId && i.to !== userId);
    },
    async activeConfig() {
      return active ? copy(configs.get(active)!) : null;
    },
    async getConfig(version) {
      const c = configs.get(version);
      return c ? copy(c) : null;
    },
    async publishConfig(row) {
      if (!configs.has(row.version)) configs.set(row.version, copy(row));
      active = row.version;
    },
    async friendCode(userId) {
      return codes.get(userId) ?? null;
    },
    async setFriendCode(userId, code) {
      if ([...codes.values()].includes(code) || codes.has(userId)) return false;
      codes.set(userId, code);
      return true;
    },
    async userIdForCode(code) {
      return [...codes.entries()].find(([, c]) => c === code)?.[0] ?? null;
    },
    async addFriendship(a, b, now) {
      for (const [x, y] of [[a, b], [b, a]]) {
        const m = friendships.get(x) ?? new Map<string, string>();
        if (!m.has(y)) m.set(y, now);
        friendships.set(x, m);
      }
    },
    async removeFriendship(a, b) {
      friendships.get(a)?.delete(b);
      friendships.get(b)?.delete(a);
    },
    async friendIds(userId) {
      return [...(friendships.get(userId)?.entries() ?? [])].sort((x, y) => x[1].localeCompare(y[1])).map(([id]) => id);
    },
    async addSpar(row) {
      spars.push(copy(row));
    },
    async sparsFor(userId, since) {
      return spars.filter((r) => (r.challenger === userId || r.defender === userId) && r.date >= since).sort((x, y) => y.createdAt.localeCompare(x.createdAt)).slice(0, 50).map(copy);
    },
    async sparsBetween(a, b, limit) {
      return spars
        .filter((r) => (r.challenger === a && r.defender === b) || (r.challenger === b && r.defender === a))
        .sort((x, y) => y.createdAt.localeCompare(x.createdAt))
        .slice(0, limit)
        .map(copy);
    },
    async react(id, userId, emoji) {
      const r = spars.find((x) => x.id === id);
      if (!r) return null;
      if (r.challenger === userId && !r.challengerReaction) r.challengerReaction = emoji;
      if (r.defender === userId && !r.defenderReaction) r.defenderReaction = emoji;
      return copy(r);
    },
    async addGift(row) {
      if (gifts.some((g) => g.sender === row.sender && g.receiver === row.receiver && g.date === row.date)) return false;
      gifts.push(copy(row));
      return true;
    },
    async giftsWaiting(receiver) {
      return gifts.filter((g) => g.receiver === receiver && !g.openedAt).sort((x, y) => y.createdAt.localeCompare(x.createdAt)).slice(0, 30).map(copy);
    },
    async giftedOn(sender, date) {
      return gifts.filter((g) => g.sender === sender && g.date === date).map((g) => g.receiver);
    },
    async openGift(id, receiver, now) {
      const g = gifts.find((x) => x.id === id && x.receiver === receiver && !x.openedAt);
      if (!g) return null;
      g.openedAt = now;
      return copy(g);
    },
    async squadOf(userId) {
      return members.get(userId)?.squad ?? null;
    },
    async squadMembers(squadId) {
      return [...members.entries()].filter(([, m]) => m.squad === squadId).sort((a, b) => a[1].at.localeCompare(b[1].at)).map(([id]) => id);
    },
    async createSquad(id, userId, now) {
      members.set(userId, { squad: id, at: now });
    },
    async joinSquad(squadId, userId, now) {
      members.set(userId, { squad: squadId, at: now });
      invites = invites.filter((i) => !(i.squadId === squadId && i.to === userId));
    },
    async leaveSquad(userId) {
      const squad = members.get(userId)?.squad;
      members.delete(userId);
      if (squad && ![...members.values()].some((m) => m.squad === squad)) invites = invites.filter((i) => i.squadId !== squad);
    },
    async invite(squadId, from, to, now) {
      invites = invites.filter((i) => !(i.squadId === squadId && i.to === to));
      invites.push({ squadId, from, to, at: now });
    },
    async invitesFor(userId) {
      return invites.filter((i) => i.to === userId).map(({ squadId, from }) => ({ squadId, from }));
    },
    async invitesFrom(squadId) {
      return invites.filter((i) => i.squadId === squadId).map((i) => i.to);
    },
    async dropInvite(squadId, to) {
      invites = invites.filter((i) => !(i.squadId === squadId && i.to === to));
    },
  };
}
