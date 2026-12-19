import { RECALL_SCORE, type Recall } from "./recall";
import { talkHealth, LORE_MAX, type Knowledge } from "./knowledge";
import { ADVICE_TOPICS, dataLore, wantsAdvice, zonesFor } from "./health";
import { danger, dangerReply, healthPack, judge, mayNeedJudging, HEALTH_FALLBACK, HEALTH_NUMBERS, HEALTH_UNSEEN, topics } from "./health";
import { OpenAPIHono, createRoute, z } from "@hono/zod-openapi";
import { cors } from "hono/cors";
import { addDays, daysBetween, isAdultForm, knownSkills, petTypes, validateLoadout, weekStart, SPARS_PER_DAY, SPARS_PER_FRIEND_PER_DAY, type DailyHealth, type SkillId } from "@pulseling/engine";
import {
  chat,
  chatsLeft,
  chooseEvolution,
  createGame,
  fightBoss,
  liveDay,
  migrate,
  giftFor,
  giveFromPocket,
  gradeFor,
  studiedToday,
  workedToday,
  JOBS,
  jobOpen,
  DESTS,
  msg,
  todayPick,
  POCKET_GIFTS,
  playCatch,
  feedSnack,
  setTopper,
  setForm,
  formsOpen,
  goodnight,
  setRest,
  feedsLeft,
  claimTogether,
  noteCheer,
  receiveCheer,
  receiveWave,
  receiveCaller,
  sendWave,
  setSky,
  openGift,
  itemMsg,
  readLetter,
  setLoadout,
  setTarget,
  setDefence,
  setPetName,
  pickGift,
  worldAct,
  WorldRefusal,
  gardenCan,
  type WorldAction,
  sparFriend,
  snapshotOf,
  claimRaid,
  adoptPartner,
  setTitle,
  partnerChoices,
  swapPartner,
  startTrial,
  status,
  activeConfig,
  BUILTIN_CONFIG,
  mergeEngine,
  assignments,
  withConfig,
  pickLocale,
  raw,
  speciesMsg,
  skillMsg,
  t,
  type GameConfig,
  type Locale,
  type DayInput,
  type GameState,
  beaconToClose,
  beaconClose,
  beaconTarget,
  monthFacts,
  monthOf,
  prevMonth,
  yearBook,
} from "@pulseling/game";
import { hashToken, newToken } from "./auth";
import { AppleProofError, verifyIdentityToken, verifyNotice, verifyTransaction, type AppleKeys, type AppStoreNotice, type AppStoreTransaction } from "./apple";
import { AiBody, Beacon, LineBody, LineView, MomentsView, NoteBody, ProfileBody, ReportBody, ReportView, TalkBody, TalkView, TalkNotes, TalkHistory, Account, ApiError, ConfigBody, PublicConfig, Charge, ChatBody, DayResponse, DayUpload, EvolveBody, LoadoutBody, NewGame, PetView, TargetBody, AddFriendBody, DefenceBody, GiftQuery, GiftPickBody, FriendsView, NameBody, ReactBody, SparBody, SparOutcome } from "./schema";
import { friendsView, nameOf, namesOf, TOGETHER_GOAL, togetherKey, weekSteps, record, sparSummary, type StoredSpar } from "./friends";
import { squadView, SQUAD_MAX } from "./squads";
import { privacyPage, supportPage } from "./legal";
import { AccountInfo, AppleNoticeBody, AppleSignInBody, PlusSyncBody, WorldActionBody } from "./schema";
import { FriendIsland } from "./schema";
import { RestBody, TopperBody, FormBody, SkyBody, CatchBody, CatchOutcome, GiftOpened, PartnerBody, SquadInviteBody, SquadJoinBody, SquadView, TitleBody } from "./schema";
import type { DayRow, Store, TalkNote, TalkTurn } from "./store";
import { islandView, petView, weeks } from "./view";
import { moments as momentLines, say, talk, replyLang, inLang, MEMORABLE, namedDay, profile as profileOf, isHeavy, heavyReply, type Facts, type Gateway, type Lang, type Promise_ } from "./ai";
import { commandOnly, type GardenCan } from "./tools";

/** What talk may do or offer now (tools.ts): the garden, and what it could set off to do (asked on a card, docs/design/45). */
function canNow(s: GameState): GardenCan {
  const away = !!(s.world?.outing || s.world?.trip);
  return {
    ...gardenCan(s),
    work: away || workedToday(s) ? [] : JOBS.filter((j) => jobOpen(s, j.id)).map((j) => j.id),
    study: away || studiedToday(s) ? [] : ["hp", "recovery", "attack", "speed", "defense"],
    trip: away ? [] : DESTS.map((d) => d.id),
  };
}
import { keepTurnsFrom, keywords, pickNotes, pickRecall, profileDue, RECALL, sameNote, type MemoryOp } from "./memory";

export interface Deps {
  store: Store;
  /** Wall clock; injected so tests can pin it. */
  now?: () => Date;
  /**
   * Local development only: allow CORS from the web prototype, skip the "no future days" check so the prototype can
   * fast-forward, and expose GET /v1/dev/state.
   */
  dev?: boolean;
  /**
   * Allows one more account from this caller (Cloudflare rate limiting, keyed by IP). Missing = no limit (tests).
   * A phone makes one account per install, so a handful per minute is plenty.
   */
  allowNewAccount?: (key: string) => Promise<boolean>;
  /** "numbers": a question about your numbers gets them alone, no advice from the model (docs/design/44 §3.4). */
  healthTalk?: "full" | "numbers";
  /** Old turns by meaning (Workers AI + Vectorize); without it, by shared words alone. */
  recall?: Recall;
  /** The training knowledge by meaning (knowledge.ts); without it, by key words alone. */
  knowledge?: Knowledge;
  /** Bundle ids Sign in with Apple tokens and App Store transactions must be for (the phone app's). Empty: both are refused. */
  appleBundleIds?: string[];
  /** Apple's identity-token keys; tests pass their own. */
  appleKeys?: AppleKeys;
  /** Checks a StoreKit 2 signed transaction; tests pass their own. */
  verifyPurchase?: (jws: string, now: Date) => Promise<AppStoreTransaction>;
  /** Checks an App Store Server Notification's signed payload; tests pass their own. */
  verifyNotice?: (jws: string, now: Date) => Promise<AppStoreNotice>;
  /** The model that puts the pet's words into its own voice (docs/design/23); without one the app shows what it already shows. */
  gateway?: Gateway;
}

/** Names for the lines' facts, in the app's language: a place, a job or a class (the phone has its own for the screen).
 *  A postcard's place name is one the line may say as given, so it must already be in the line's language. */
const destName = (dest: string, lang: Lang) => (DESTS.some((d) => d.id === dest) ? t(msg(`dest.${dest}`), lang) : dest);
const jobName = (id: string, lang: Lang) => t(msg(`job.${id}`), lang);
const className = (stat: string, lang: Lang) => t(msg("class.of", { stat: msg(`stat.${stat}`) }), lang);
const HISTORY_DAYS = 28;
/** Longest gap we fill with "not worn" days in one upload. */
const MAX_GAP_DAYS = 90;
const SAVE_ATTEMPTS = 3;
/** How long one server process keeps using the active config before checking for a newer one. */
const CONFIG_TTL_MS = 60_000;

type Env = { Variables: { userId: string; locale: Locale } };

class ApiFailure extends Error {
  constructor(
    readonly status: 401 | 403 | 404 | 409 | 422 | 429,
    readonly code: string,
    message: string,
  ) {
    super(message);
  }
}

const err = (description: string) => ({ content: { "application/json": { schema: ApiError } }, description });
const json = <T extends z.ZodType>(schema: T, description: string) => ({ content: { "application/json": { schema } }, description });
const body = <T extends z.ZodType>(schema: T) => ({ body: { content: { "application/json": { schema } }, required: true } });
const authed = { security: [{ bearer: [] }] };
/** Talking with it (docs/design/43): everyone gets the model's answers; free has a few short turns a day, Plus talks on
 * (a quiet ceiling against abuse, never shown) with longer turns. */
// Notes are a line each and cheap to keep: free 100, Plus without a shown limit (a quiet 2000, oldest go first).
const TALK = { free: { turns: 5, chars: 60, notes: 100 }, plus: { turns: 200, chars: 500, notes: 2000 } } as const;
const talkTier = (s: GameState) => (s.trial === "active" ? TALK.plus : TALK.free);
/** A promise in words, in the app's language (it shows under the answer). */
const promiseWords = (p: Promise_, lang: Lang = "zh") => {
  const h = Math.floor(p.target / 60), m = p.target % 60;
  const W: Record<Lang, { steps: string; sleep: string; workout: string }> = {
    zh: { steps: `走 ${p.target} 步`, sleep: `睡够 ${h} 小时${m ? ` ${m} 分` : ""}`, workout: "运动一次" },
    "zh-Hant": { steps: `走 ${p.target} 步`, sleep: `睡夠 ${h} 小時${m ? ` ${m} 分` : ""}`, workout: "運動一次" },
    en: { steps: `Walk ${p.target} steps`, sleep: `Sleep ${h} h${m ? ` ${m} min` : ""}`, workout: "One workout" },
    ja: { steps: `${p.target} 歩あるく`, sleep: `${h} 時間${m ? `${m} 分` : ""}ねる`, workout: "運動を1回" },
    ko: { steps: `${p.target}걸음 걷기`, sleep: `${h}시간${m ? ` ${m}분` : ""} 자기`, workout: "운동 한 번" },
  };
  return W[lang][p.kind === "steps" ? "steps" : p.kind === "sleep" ? "sleep" : "workout"];
};
/** Did that day's numbers keep the promise? Undefined when the day wasn't worn (nothing to check). */
const promiseKept = (p: Promise_, d: DailyHealth | undefined): boolean | undefined => {
  if (!d?.worn) return undefined;
  if (p.kind === "steps") return (d.steps ?? 0) >= p.target;
  if (p.kind === "sleep") return (d.sleepMinutes ?? 0) >= p.target;
  return (d.cardioMinutes ?? 0) + (d.strengthMinutes ?? 0) + (d.intervalMinutes ?? 0) + (d.highIntensityMinutes ?? 0) >= 10;
};
const errors = { 403: err("Plus only"), 401: err("Missing or unknown token"), 404: err("No pet yet"), 409: err("Conflicts with the current game"), 422: err("Invalid input") };

export function createApp(deps: Deps) {
  const { store, dev = false } = deps;
  const now = deps.now ?? (() => new Date());
  const utcToday = () => now().toISOString().slice(0, 10);

  const app = new OpenAPIHono<Env>({
    defaultHook: (result, c) => {
      if (!result.success) {
        const issue = result.error.issues[0];
        return c.json({ error: { code: "invalid", message: issue ? `${issue.path.join(".") || "body"}: ${issue.message}` : "Invalid input" } }, 422);
      }
    },
  });

  if (dev) app.use("*", cors({ origin: (o) => o, allowHeaders: ["authorization", "content-type"], allowMethods: ["GET", "POST", "PUT", "DELETE"] }));

  app.onError((e, c) => {
    if (e instanceof ApiFailure) return c.json({ error: { code: e.code, message: e.message } }, e.status);
    console.error(e);
    return c.json({ error: { code: "internal", message: "Something went wrong" } }, 500);
  });
  app.notFound((c) => c.json({ error: { code: "not_found", message: "No such endpoint" } }, 404));

  app.openAPIRegistry.registerComponent("securitySchemes", "bearer", { type: "http", scheme: "bearer" });

  // Game text comes back in one language (decision 6, option B): ?lang= wins, then Accept-Language, else Chinese.
  app.use("*", async (c, next) => {
    const locale = pickLocale(c.req.query("lang") ?? c.req.header("accept-language"));
    c.set("locale", locale);
    await next();
    c.header("Content-Language", locale === "zh" ? "zh-Hans" : locale);
    c.header("Vary", "Accept-Language", { append: true });
  });

  // The privacy policy (the App Store and the subscription sheet link here).
  app.get("/privacy", (c) => c.html(privacyPage(c.get("locale"))));
  app.get("/support", (c) => c.html(supportPage(c.get("locale"))));

  // The site's waitlist (docs/design/10): the landing page posts an email here; it is kept only to say the app is out.
  // Only the site's own pages may post (production and its preview deploys), a few tries a minute per network.
  const siteOrigin = (o: string) => (/^https:\/\/([a-z0-9-]+\.)?pulseling\.pages\.dev$/.test(o) || (dev && /^http:\/\/localhost(:\d+)?$/.test(o)) ? o : null);
  app.use("/waitlist", cors({ origin: (o) => siteOrigin(o), allowHeaders: ["content-type"], allowMethods: ["POST"], maxAge: 86400 }));
  app.post("/waitlist", async (c) => {
    const body = await c.req.json().catch(() => null);
    const parsed = z.object({ email: z.string().trim().toLowerCase().max(254).email(), lang: z.string().max(10).regex(/^[a-zA-Z-]+$/).optional() }).safeParse(body);
    if (!parsed.success) throw new ApiFailure(422, "invalid", "A valid email, please");
    const caller = c.req.header("cf-connecting-ip") ?? "local";
    if (deps.allowNewAccount && !(await deps.allowNewAccount(`waitlist:${caller}`))) throw new ApiFailure(429, "slow_down", "Too many tries; wait a minute");
    await store.joinWaitlist(parsed.data.email, parsed.data.lang ?? c.get("locale"), now().toISOString());
    return c.json({ ok: true });
  });

  // Every /v1 route except creating an account needs the bearer token.
  app.use("/v1/*", async (c, next) => {
    if (c.req.method === "POST" && c.req.path === "/v1/accounts") return next();
    if (c.req.method === "GET" && c.req.path === "/v1/config") return next();
    // Apple's server calls this one; the signed payload is its proof.
    if (c.req.method === "POST" && c.req.path === "/v1/apple/notifications") return next();
    if (c.req.method === "OPTIONS") return next();
    const token = c.req.header("authorization")?.match(/^Bearer (.+)$/)?.[1];
    const userId = token ? await store.userIdForToken(await hashToken(token)) : null;
    if (!userId) throw new ApiFailure(401, "unauthorized", "Missing or unknown token");
    c.set("userId", userId);
    await next();
  });

  /** A week's lighthouse: its lights and target (the target before its first light comes from the week before). */
  const beaconOf = async (week: string) => {
    const b = await store.beacon(week);
    if (b) return b;
    return { lights: 0, target: beaconTarget((await store.beacon(addDays(week, -7)))?.lights ?? 0) };
  };
  const beaconLit = async (week: string) => {
    const b = await beaconOf(week);
    return b.lights >= b.target;
  };
  const addLight = async (week: string) => store.addLight(week, (await beaconOf(week)).target);

  const load = async (userId: string) => {
    const g = await store.getGame(userId);
    if (!g) throw new ApiFailure(404, "no_game", "This account has no pet yet");
    return { state: migrate(g.state), rev: g.rev };
  };

  /** Remote config on top of the built-in numbers; cached briefly so a settle costs no extra read. */
  let cached: { config: GameConfig; at: number } | null = null;
  async function config(): Promise<GameConfig> {
    if (cached && now().getTime() - cached.at < CONFIG_TTL_MS) return cached.config;
    const row = await store.activeConfig();
    let conf = BUILTIN_CONFIG;
    if (row) {
      const body = ConfigBody.safeParse(JSON.parse(row.body));
      if (body.success) conf = { version: row.version, engine: mergeEngine(BUILTIN_CONFIG.engine, body.data.engine as never), events: body.data.events, flags: body.data.flags, copy: body.data.copy };
      else console.error(`config ${row.version} is invalid, using built-in numbers`, body.error.issues[0]);
    }
    cached = { config: conf, at: now().getTime() };
    return conf;
  }
  /** Game rules read the config through a synchronous scope (packages/game withConfig). */
  const rules = async <T>(run: () => T) => withConfig(await config(), run);

  /** Read → change → write with optimistic locking; retried when another request saved in between. */
  async function mutate<R>(userId: string, change: (s: GameState) => { state: GameState; days?: DayRow[]; result: R } | { done: R }): Promise<R> {
    for (let i = 0; i < SAVE_ATTEMPTS; i++) {
      const { state, rev } = await load(userId);
      const out = await rules(() => change(state));
      if ("done" in out) return out.done;
      if (await store.saveGame(userId, out.state, rev, now().toISOString(), out.days)) return out.result;
    }
    throw new ApiFailure(409, "busy", "The game changed while saving; try again");
  }
  const viewAfter = (locale: Locale, userId: string, change: (s: GameState) => GameState) => mutate(userId, (s) => { const state = change(s); return { state, result: petView(state, locale) }; });

  // ───── accounts ─────

  app.openapi(
    createRoute({ method: "post", path: "/v1/accounts", operationId: "createAccount", summary: "Create an anonymous account", responses: { 201: json(Account, "Keep the token in the Keychain"), 429: err("Too many new accounts from this network; retry in a minute") } }),
    async (c) => {
      const caller = c.req.header("cf-connecting-ip") ?? "local";
      if (deps.allowNewAccount && !(await deps.allowNewAccount(`accounts:${caller}`))) throw new ApiFailure(429, "slow_down", "Too many new accounts from this network; try again in a minute");
      const userId = crypto.randomUUID();
      const token = newToken();
      await store.createUser(userId, await hashToken(token), now().toISOString());
      return c.json({ userId, token }, 201);
    },
  );

  app.openapi(
    createRoute({ method: "delete", path: "/v1/account", operationId: "deleteAccount", summary: "Delete the account and every byte stored for it", ...authed, responses: { 204: { description: "Deleted" }, 401: errors[401] } }),
    async (c) => {
      const userId = c.get("userId");
      if (deps.recall) await deps.recall.remove(userId, await store.talkTurnKeys(userId)).catch(() => undefined);
      await store.deleteUser(userId);
      return c.body(null, 204);
    },
  );

  // ───── Sign in with Apple and Plus (docs/design/15) ─────

  const bundleIds = deps.appleBundleIds ?? [];
  /** The game's Plus switch follows the App Store: on starts it (as the trial did), off ends it. */
  const followPlus = (plus: boolean) => (s: GameState): GameState => (plus === (s.trial === "active") ? s : plus ? startTrial(s) : { ...s, trial: "none" });
  const plusOf = (rows: Awaited<ReturnType<Store["purchasesOf"]>>) => {
    const t = now().toISOString();
    const live = rows.filter((r) => !r.revoked && (r.expiresAt === null || r.expiresAt > t)).sort((a, b) => (b.expiresAt ?? "9").localeCompare(a.expiresAt ?? "9"));
    return live[0] ? { product: live[0].product, expires: live[0].expiresAt } : null;
  };

  app.openapi(
    createRoute({ method: "get", path: "/v1/account", operationId: "getAccount", summary: "Whether the save is linked to Apple, and Plus", ...authed, responses: { 200: json(AccountInfo, "The account"), 401: errors[401] } }),
    async (c) => {
      const userId = c.get("userId");
      return c.json({ userId, apple: (await store.appleSubOf(userId)) !== null, plus: plusOf(await store.purchasesOf(userId)) }, 200);
    },
  );

  app.openapi(
    createRoute({
      method: "post",
      path: "/v1/account/apple",
      operationId: "signInWithApple",
      summary: "Link this save to an Apple account, or switch to the save already linked to it",
      description:
        "First time: this account is linked and keeps going. On another phone (the Apple account already owns a save): answers with a token for that save; the anonymous one stays behind untouched. Either way, keep the returned token.",
      ...authed,
      request: body(AppleSignInBody),
      responses: { 200: json(Account, "The account to use from now on"), 401: errors[401], 409: err("This save is already linked to another Apple account"), 422: errors[422] },
    }),
    async (c) => {
      const userId = c.get("userId");
      let sub: string;
      try {
        ({ sub } = await verifyIdentityToken(c.req.valid("json").identityToken, bundleIds, now(), deps.appleKeys));
      } catch (e) {
        if (e instanceof AppleProofError) throw new ApiFailure(422, "bad_apple_token", "Apple couldn't confirm this sign-in");
        throw e;
      }
      const owner = await store.appleUser(sub);
      const mine = await store.appleSubOf(userId);
      if (!owner && mine && mine !== sub) throw new ApiFailure(409, "other_apple", "This save is already linked to another Apple account");
      const target = owner ?? userId;
      if (!owner) await store.setAppleSub(userId, sub);
      const token = newToken();
      await store.addToken(target, await hashToken(token), now().toISOString());
      return c.json({ userId: target, token }, 200);
    },
  );

  app.openapi(
    createRoute({
      method: "post",
      path: "/v1/plus/sync",
      operationId: "syncPlus",
      summary: "Hand over the App Store's signed subscriptions; Plus follows them",
      description: "Each transaction is checked against Apple's certificates. Sent after a purchase, on launch and when StoreKit reports a change.",
      ...authed,
      request: body(PlusSyncBody),
      responses: { 200: json(PetView, "Plus updated"), 401: errors[401], 404: errors[404], 422: errors[422] },
    }),
    async (c) => {
      const userId = c.get("userId");
      const at = now();
      for (const jws of c.req.valid("json").transactions) {
        let tx: AppStoreTransaction;
        try {
          tx = await (deps.verifyPurchase ?? verifyTransaction)(jws, at);
        } catch (e) {
          if (e instanceof AppleProofError) throw new ApiFailure(422, "bad_transaction", "The App Store couldn't confirm this purchase");
          throw e;
        }
        if (!bundleIds.includes(tx.bundleId)) throw new ApiFailure(422, "bad_transaction", "This purchase is for another app");
        await store.savePurchase({
          originalId: tx.originalTransactionId,
          userId,
          product: tx.productId,
          expiresAt: tx.expiresDate ? new Date(tx.expiresDate).toISOString() : null,
          revoked: tx.revocationDate != null,
          updatedAt: at.toISOString(),
        });
      }
      const plus = plusOf(await store.purchasesOf(userId)) !== null;
      return c.json(await viewAfter(c.get("locale"), userId, followPlus(plus)), 200);
    },
  );

  app.openapi(
    createRoute({
      method: "post",
      path: "/v1/apple/notifications",
      operationId: "appleNotification",
      summary: "App Store Server Notifications V2: renewals, expiries, refunds reach the server without the app",
      description:
        "Apple posts here (the URL is set in App Store Connect). The payload and the transaction inside are checked against Apple's certificates. The subscription is matched by its original transaction, or for a first purchase by the appAccountToken the phone set (the account id).",
      request: body(AppleNoticeBody),
      responses: { 200: { description: "Taken (or ignored: another app, no transaction, nobody we know)" }, 422: errors[422] },
    }),
    async (c) => {
      const at = now();
      let tx: AppStoreTransaction;
      try {
        const notice = await (deps.verifyNotice ?? verifyNotice)(c.req.valid("json").signedPayload, at);
        const data = notice.data;
        if (!data?.signedTransactionInfo || (data.bundleId && !bundleIds.includes(data.bundleId))) return c.body(null, 200);
        tx = await (deps.verifyPurchase ?? verifyTransaction)(data.signedTransactionInfo, at);
      } catch {
        // not Apple's signature, or not even a JWS: either way nothing to act on
        throw new ApiFailure(422, "bad_notification", "Apple couldn't confirm this notification");
      }
      if (!bundleIds.includes(tx.bundleId)) return c.body(null, 200);
      const token = tx.appAccountToken?.toLowerCase();
      const owner = (await store.purchaseOwner(tx.originalTransactionId)) ?? (token && (await store.getGame(token)) ? token : null);
      if (!owner) return c.body(null, 200);
      await store.savePurchase({
        originalId: tx.originalTransactionId,
        userId: owner,
        product: tx.productId,
        expiresAt: tx.expiresDate ? new Date(tx.expiresDate).toISOString() : null,
        revoked: tx.revocationDate != null,
        updatedAt: at.toISOString(),
      });
      const plus = plusOf(await store.purchasesOf(owner)) !== null;
      if (await store.getGame(owner)) await viewAfter("zh", owner, followPlus(plus));
      return c.body(null, 200);
    },
  );

  // ───── the small world's things (docs/design/14) ─────

  app.openapi(
    createRoute({
      method: "post",
      path: "/v1/world",
      operationId: "worldAction",
      summary: "Dig a mound, put something down or pick it up, plant, harvest, eat from the pocket, set something out for visitors or take it back, buy in the shop, or buy and move the room's furniture",
      ...authed,
      request: body(WorldActionBody),
      responses: { 200: json(PetView, "Done"), 401: errors[401], 404: errors[404], 409: err("Can't right now (nothing there, not ripe, full…)"), 422: errors[422] },
    }),
    async (c) => {
      const b = c.req.valid("json");
      const need = <T>(v: T | undefined): T => {
        if (v === undefined) throw new ApiFailure(422, "invalid", `${b.action} needs more fields`);
        return v;
      };
      const steps = b.todaySteps ?? 0;
      const a: WorldAction =
        b.action === "dig" ? { action: "dig", spot: need(b.spot) }
        : b.action === "place" ? { action: "place", item: need(b.item), x: need(b.x), y: need(b.y) }
        : b.action === "pickup" ? { action: "pickup", id: need(b.id) }
        : b.action === "plant" ? { action: "plant", plot: need(b.plot), todaySteps: steps }
        : b.action === "harvest" ? { action: "harvest", plot: need(b.plot), todaySteps: steps }
        : b.action === "set" ? { action: "set", spot: need(b.place), item: need(b.item) }
        : b.action === "unset" ? { action: "unset", spot: need(b.place), index: need(b.index) }
        : b.action === "buy" ? { action: "buy", item: need(b.item) }
        : b.action === "furnish" ? { action: "furnish", item: need(b.item), x: need(b.x), y: need(b.y) }
        : b.action === "move" ? { action: "move", id: need(b.id), x: need(b.x), y: need(b.y) }
        : b.action === "stow" ? { action: "stow", id: need(b.id) }
        : b.action === "pet" ? { action: "pet" }
        : b.action === "bathe" ? { action: "bathe" }
        : b.action === "drink" ? { action: "drink" }
        : b.action === "go" ? { action: "go", kind: need(b.kind), id: need(b.job), hours: b.hours ?? 0, todaySteps: steps, lunch: b.lunch ?? null }
        : b.action === "recall" ? { action: "recall", todaySteps: steps }
        : b.action === "claim" ? { action: "claim", todaySteps: steps }
        : b.action === "travel" ? { action: "travel", dest: need(b.dest), todaySteps: steps }
        : b.action === "mail" ? { action: "mail", todaySteps: steps }
        : b.action === "home" ? { action: "home" }
        : b.action === "greet" ? { action: "greet", land: need(b.dest), species: need(b.item) }
        : b.action === "gather" ? { action: "gather", land: need(b.dest) }
        : b.action === "reel" ? { action: "reel" }
        : b.action === "sell" ? { action: "sell" }
        : b.action === "sow" ? { action: "sow", item: need(b.item) }
        : b.action === "forage" ? { action: "forage", todaySteps: steps }
        : { action: "eat", item: need(b.item) };
      try {
        return c.json(await viewAfter(c.get("locale"), c.get("userId"), (s) => worldAct(s, a, Date.now())), 200);
      } catch (e) {
        if (e instanceof WorldRefusal) throw new ApiFailure(409, e.code, "Can't do that right now");
        throw e;
      }
    },
  );

  // ───── the pet ─────

  app.openapi(
    createRoute({
      method: "post",
      path: "/v1/game",
      operationId: "createGame",
      summary: "Hatch: pick an egg, send up to 28 days of history",
      ...authed,
      request: body(NewGame),
      responses: { 201: json(PetView, "The new pet"), 401: errors[401], 409: err("Already hatched"), 422: errors[422] },
    }),
    async (c) => {
      const userId = c.get("userId");
      const { starter, installDate, history } = c.req.valid("json");
      if (!dev && Math.abs(daysBetween(utcToday(), installDate)) > 1) throw new ApiFailure(422, "bad_date", "installDate must be the phone's current date");
      const given = new Map(history.map((d) => [d.date, d]));
      const full: DailyHealth[] = [];
      for (let i = HISTORY_DAYS; i > 0; i--) {
        const date = addDays(installDate, -i);
        full.push(given.get(date) ?? { date, worn: false });
      }
      const { state, view } = await rules(() => {
        const state = createGame({ userId, starter, installDate, history: full });
        return { state, view: petView(state, c.get("locale")) };
      });
      if (!(await store.saveGame(userId, state, 0, now().toISOString()))) throw new ApiFailure(409, "already_hatched", "This account already has a pet");
      return c.json(view, 201);
    },
  );

  app.openapi(
    createRoute({ method: "get", path: "/v1/game", operationId: "getGame", summary: "Current pet, for the phone, watch and widgets", ...authed, responses: { 200: json(PetView, "Current view"), 401: errors[401], 404: errors[404] } }),
    async (c) => {
      const { state } = await load(c.get("userId"));
      return c.json(await rules(() => petView(state, c.get("locale"))), 200);
    },
  );

  app.openapi(
    createRoute({
      method: "post",
      path: "/v1/days",
      operationId: "uploadDay",
      summary: "Upload one finished day and get the morning card",
      description:
        "Upload days oldest first. Re-sending a settled day returns the same answer. Days skipped before `date` are settled as not worn. " +
        "A day that was already settled as not worn can't be uploaded afterwards (409 day_closed).",
      ...authed,
      request: body(DayUpload),
      responses: { 200: json(DayResponse, "Settled"), 401: errors[401], 404: errors[404], 409: errors[409], 422: errors[422] },
    }),
    async (c) => {
      const userId = c.get("userId");
      const { date, health } = c.req.valid("json");
      if (!dev && date > utcToday()) throw new ApiFailure(422, "future_date", "That day hasn't ended yet");
      const first = await load(userId);
      if (date < first.state.today) {
        const row = await store.getDay(userId, date);
        if (row?.response) return c.json(row.response as z.infer<typeof DayResponse>, 200);
        throw new ApiFailure(409, "day_closed", `Days before ${first.state.today} are already settled`);
      }
      if (daysBetween(first.state.today, date) > MAX_GAP_DAYS) throw new ApiFailure(422, "gap_too_long", `Upload days from ${first.state.today} onwards`);

      // The lighthouse (docs/design/39 §6.3): a finished week this player lit in is closed (paid if everyone lit it).
      const closing = beaconToClose(first.state, date);
      const closedLit = closing ? await beaconLit(closing) : false;
      let light: string | null = null;
      const result = await mutate(userId, (s) => {
        if (date < s.today) return { done: null }; // another request settled it meanwhile
        light = null;
        if (closing && beaconToClose(s, date) === closing) beaconClose(s, closedLit);
        const lightBefore = s.beacon ? `${s.beacon.week}:${s.beacon.mine}` : "";
        const days: DayRow[] = [];
        const configVersion = activeConfig().version;
        while (s.today < date) {
          days.push({ date: s.today, input: { worn: false }, response: null, filled: true, configVersion });
          s = liveDay(s, { worn: false });
        }
        s = liveDay(s, health as DayInput);
        if (s.beacon && `${s.beacon.week}:${s.beacon.mine}` !== lightBefore) light = s.beacon.week;
        const view = petView(s, c.get("locale"));
        const response = { date, card: view.card, view };
        days.push({ date, input: health as DayInput, response, filled: false, configVersion });
        return { state: s, days, result: response };
      });
      if (result) {
        if (light) await addLight(light);
        // anonymous: only how many days fell in each 2,000-step band, to tune the stages against real walking
        const steps = (health as DayInput).steps;
        if ((health as DayInput).worn && typeof steps === "number" && steps >= 0) await store.countStepBand(Math.min(15, Math.floor(steps / 2000)));
        return c.json(result, 200);
      }
      const row = await store.getDay(userId, date);
      if (row?.response) return c.json(row.response as z.infer<typeof DayResponse>, 200);
      throw new ApiFailure(409, "day_closed", "That day was settled as not worn");
    },
  );

  app.openapi(
    createRoute({ method: "post", path: "/v1/boss/fight", operationId: "fightBoss", summary: "Fight this week's boss (the watch tap)", ...authed, request: body(Charge), responses: { 200: json(PetView, "Fought"), 401: errors[401], 404: errors[404], 409: err("No boss waiting today") } }),
    async (c) => {
      const { charge } = c.req.valid("json");
      return c.json(
        await viewAfter(c.get("locale"), c.get("userId"), (s) => {
          if (!s.bossPending || s.bossPending.date !== s.today) throw new ApiFailure(409, "no_boss", "No boss is waiting today");
          return fightBoss(s, charge);
        }),
        200,
      );
    },
  );

  app.openapi(
    createRoute({
      method: "post",
      path: "/v1/trial",
      operationId: "startTrial",
      summary: "Start the Plus trial",
      description: "Local development only (the web prototype); real Plus comes from POST /v1/plus/sync.",
      ...authed,
      responses: { 200: json(PetView, "Trial active"), 401: errors[401], 404: errors[404], 409: err("Not in production: Plus comes from the App Store") },
    }),
    async (c) => {
      if (!dev) throw new ApiFailure(409, "use_app_store", "Plus comes from the App Store");
      return c.json(await viewAfter(c.get("locale"), c.get("userId"), (s) => (s.trial === "active" ? s : startTrial(s))), 200);
    },
  );

  app.openapi(
    createRoute({
      method: "post",
      path: "/v1/line",
      operationId: "petLine",
      summary: "The pet's own words for today (written once a day per scene, then kept)",
      description:
        "Facts from the rules, said in the pet's voice by a model and checked. At most one try per user per day per scene, " +
        "so the cost is fixed; `text` is null when there's nothing to add (no model, or the line didn't pass).",
      ...authed,
      request: body(LineBody),
      responses: { 200: json(LineView, "Today's line, or null"), 401: errors[401], 404: errors[404] },
    }),
    async (c) => {
      const userId = c.get("userId");
      const { scene, key: asked } = c.req.valid("json");
      const s = (await load(userId)).state;
      // the facts in the app's language, so names, places and things come to the model already in it
      const lang = c.get("locale");
      // what this scene is about, and the facts for it; null when there's nothing to say (or it isn't theirs to have)
      let key: string;
      let facts: Facts | null = null;
      let recall: ReturnType<typeof pickRecall> = null;
      if (scene === "morning") {
        key = s.today;
        // what the owner said yesterday they'd do today, and how it went (Plus's: only they can have made one)
        const yesterday = addDays(s.today, -1);
        const made = await store.talkPromises(userId, yesterday);
        const kept = made.map((m) => {
          const k = promiseKept(m as Promise_, s.history.find((d) => d.date === yesterday));
          return `${promiseWords(m as Promise_, lang)}：${k === undefined ? "没戴表，不知道" : k ? "做到了" : "没做到"}`;
        });
        const card = petView(s, lang).card;
        // now and then it brings up something it remembers (docs/design/43 §4), by the rules' pick
        recall = s.morning && s.aiOk === true ? pickRecall(await store.talkNotes(userId), s.today, await recentRecalls(userId, s.today)) : null;
        if (s.morning)
          facts = {
            接上: recall ? { 记得: recall.note.text, 怎么接: recall.how } : undefined,
            sleep: card?.night.icon,
            sleepText: card?.night.text,
            highlights: card?.highlights,
            news: card?.surprise.text,
            outing: card?.expedition ? { place: card.expedition.placeName, brought: card.expedition.itemName } : undefined,
            visitors: (s.world?.visits.list ?? []).map((v) => t(speciesMsg(v.species), lang)),
            beans: s.world?.beans,
            约定: kept.length ? kept : undefined,
            returned: s.world?.back ? { job: s.world.back.kind, grade: s.world.back.grade, found: s.world.back.found ?? null, beans: s.world.back.beans } : undefined,
          };
      } else if (scene === "insight") {
        // one look at the week per week, once there's a week and the one before it to set side by side
        key = asked ?? "";
        const worn = (days: typeof s.history) => days.filter((d) => d.worn).length;
        if (key === weekStart(s.today) && worn(s.history.slice(-7)) >= 3 && worn(s.history.slice(-14, -7)) >= 3) {
          const w = Object.fromEntries(weeks(s.history).map((x) => [x.metric, x]));
          const hm = (m: number) => `${Math.floor(m / 60)}小时${m % 60}分`;
          const side = (pick: "thisWeek" | "lastWeek") => ({
            每天步数: w.steps![pick],
            每晚睡眠: hm(w.sleep![pick]),
            运动天数: w.workouts![pick],
            每天站立小时: w.stand![pick],
          });
          facts = { 这周: side("thisWeek"), 上周: side("lastWeek") };
        }
      } else if (scene === "visit") {
        // a word about the most notable guest of the last settled day (a shiny one, else the closest friend)
        key = asked ?? "";
        const v = s.world?.visits;
        if (v && key === v.date && v.list.length) {
          const hearts = s.world?.hearts ?? {};
          const top = [...v.list].sort((a, b) => Number(b.shiny) - Number(a.shiny) || (hearts[b.species] ?? 0) - (hearts[a.species] ?? 0))[0]!;
          facts = {
            来访者: t(speciesMsg(top.species), lang),
            闪光: top.shiny,
            亲近度: `${Math.min(hearts[top.species] ?? 0, 3)}/3`,
            吃了: top.ate ? t(itemMsg(top.ate), lang) : null,
            带走了家乡的: top.took ? t(itemMsg(top.took), lang) : null,
            留下: top.gift ? ("item" in top.gift ? t(itemMsg(top.gift.item), lang) : `${top.gift.beans}颗豆子`) : null,
            今天一共来了几位: v.list.length,
          };
        }
      } else if (scene === "pick") {
        // where it would like to go today (docs/design/48): the rule's suggestion, said in its voice
        key = s.today;
        const p = todayPick(s, now().getTime());
        if (p) {
          facts = {
            想做: p.kind === "study" ? `去上课：${className(p.id!, lang)}` : p.kind === "work" ? `去打工：${jobName(p.id!, lang)}，${p.hours}小时` : "在家",
            为什么: { slept_well: "昨晚睡得好，今天上课能拿 A", next_job: "多上这门课，能做更好的工作", earn: "今天还没打工，出去走走能赚心跳豆", low: "肚子饿了或者有点闷，想先在家", done: "今天课也上了、工也打了" }[p.why],
          };
          key = `${s.today}:${p.kind}:${p.id ?? ""}`;
        }
      } else if (scene === "battle") {
        // a line after the week's boss fight: Plus's, like the long letter
        key = asked ?? "";
        const b = s.boss;
        if (s.trial === "active" && b && key === b.date) {
          const mine = b.result.log.filter((e) => e.actor === "a");
          const best = mine.reduce<(typeof mine)[number] | null>((m, e) => ((e.damage ?? 0) > (m?.damage ?? 0) ? e : m), null);
          facts = {
            对手: t(speciesMsg(b.opponentName), lang),
            结果: b.result.winner === "a" ? "赢了" : "没赢",
            回合数: b.result.turns,
            最强一击: best ? { 招式: t(skillMsg(best.skill), lang), 伤害: Math.round(best.damage ?? 0) } : null,
            暴击次数: mine.filter((e) => e.crit).length,
            闪避次数: b.result.log.filter((e) => e.actor !== "a" && e.dodged).length,
            属性克制: b.matchup === "petAdvantage" ? "占优" : b.matchup === "bossAdvantage" ? "吃亏" : "均势",
          };
        }
      } else if (scene === "month") {
        // the month's report is Plus's (docs/design/40 §1): the rules' numbers, worded by the pet
        key = asked ?? "";
        const m = monthFacts(s, key);
        if (s.trial === "active" && m && key === prevMonth(monthOf(s.today))) {
          const before = monthFacts(s, prevMonth(key));
          const hm = (n: number) => `${Math.floor(n / 60)}小时${n % 60}分`;
          const side = (x: NonNullable<typeof m>) => ({ 每天步数: x.steps, 每晚睡眠: hm(x.sleep), 运动天数: x.workoutDays, 活跃天: x.activeDays, 坚持周: x.goalWeeks });
          const tryNext = { minutes: "每周动够 150 分钟", strength: "每周练 2 次力量", steps: "每周有 5 天走到 7000 步", nights: "每周睡好 5 晚" } as const;
          facts = { 上个月: side(m), 再上个月: before ? side(before) : null, 下个月可以试试: m.weakest ? tryNext[m.weakest] : "保持现在这样" };
        }
      } else if (scene === "year") {
        // the year's story is Plus's (§2), from the year's book
        key = asked ?? "";
        const y = yearBook(s);
        if (s.trial === "active" && y && key === y.year) {
          const wins = s.bosses.filter((b) => b.date.startsWith(y.year) && b.result.winner === "a").length;
          // dates as numbers and stages as words in the app's language: nothing in another language to copy out
          facts = {
            年份: y.year,
            活跃天: y.activeDays,
            总步数: y.steps,
            坚持周: y.goalWeeks,
            新伙伴: y.caught,
            最勤快的月份: y.bestMonth || null,
            长大: s.album.filter((a) => a.date.startsWith(y.year)).map((a) => ({ 日期: a.date, 阶段: lang.startsWith("zh") ? ({ baby: "幼年", juvenile: "少年", adult: "成年" } as Record<string, string>)[a.stage] ?? a.stage : t(msg(`stage.${a.stage}`), lang) })),
            // none won: left out, not said as a loss
            打赢的对手: wins || undefined,
          };
          // the story follows the numbers: written again when they change
          key = `${y.year}#${y.activeDays}.${y.steps}.${y.goalWeeks}.${y.caught}.${y.litDays}.${wins}`;
        }
      } else if (scene === "weekly") {
        // the long letter is Plus's: free players keep the template letter
        key = asked ?? "";
        const letter = s.letters.find((l) => l.date === key);
        if (s.trial === "active" && letter) {
          // a goal or plan it remembers, for the letter to touch on
          const aim = (await store.talkNotes(userId)).filter((n) => n.kind === "goal" || n.kind === "plan").at(-1);
          facts = { letter: t(letter.text, lang), 记得的事: aim?.text };
        }
      } else {
        // a postcard from an outing: the one it just came home from
        const back = s.world?.back;
        const mail = s.world?.mail;
        key = asked ?? "";
        if (mail && key === String(Math.round(mail.at)))
          facts = {
            what: "旅行",
            name: destName(mail.dest, lang),
            走到了: mail.stop >= 3 ? "终点" : `全程的 ${mail.stop}/3`,
            beans: mail.beans,
            found: mail.souvenir ? t(itemMsg(mail.souvenir), lang) : null,
          };
        else if (back && key === String(Math.round(back.at)))
          facts = {
            what: back.kind === "work" ? "打工" : "上课",
            name: back.kind === "work" ? jobName(back.id, lang) : className(back.id, lang),
            grade: back.grade ?? null,
            beans: back.beans,
            found: back.found ? t(itemMsg(back.found), lang) : null,
            calledBack: back.recalled,
          };
      }
      if (!key) return c.json({ text: null }, 200);
      const lineScene = lang === "zh" ? scene : `${scene}:${lang}`;
      // kept per language: switching the app's language never shows a line written in the old one
      const kept = await store.getLine(userId, key, lineScene);
      if (kept !== null) return c.json({ text: kept || null }, 200);
      // Only once the player has allowed a third-party AI to write (App Review 5.1.2(i)).
      if (!deps.gateway || !facts || s.aiOk !== true) return c.json({ text: null }, 200);
      const text = await say(deps.gateway, scene, s.pet.personality, facts, lang);
      await store.putLine(userId, key, lineScene, text ?? "");
      if (text && recall) await store.putLine(userId, s.today, "recall", recall.note.id);
      return c.json({ text }, 200);
    },
  );

  app.openapi(
    createRoute({
      method: "post",
      path: "/v1/moments",
      operationId: "petMoments",
      summary: "The pet's lines for what may happen today, written ahead in one go (docs/design/48 §6.2)",
      description: "One model call a day per language, then kept; each line checked against its own facts. Empty when AI writing is off.",
      ...authed,
      responses: { 200: json(MomentsView, "Today's lines"), 401: errors[401], 404: errors[404] },
    }),
    async (c) => {
      const userId = c.get("userId");
      const lang = c.get("locale");
      const s = (await load(userId)).state;
      const scene = `moments:${lang}`;
      const kept = await store.getLine(userId, s.today, scene);
      if (kept !== null) return c.json({ lines: kept ? (JSON.parse(kept) as Record<string, string>) : {} }, 200);
      if (!deps.gateway || s.aiOk !== true) return c.json({ lines: {} }, 200);
      const w = s.world;
      const crops = [...new Set(w.plots.filter((p) => p).map((p) => t(itemMsg(p!.crop), lang)))];
      const events: Record<string, Facts> = {
        water: { 事: "主人刚和你一起喝了一杯水" },
        visitor: { 事: "有一位小伙伴来岛上做客了" },
      };
      if (crops.length) events.harvest = { 事: "刚从菜园收了菜", 菜: crops };
      if (!studiedToday(s) && gradeFor(s) === "A") events.classA = { 事: "上完课回来，拿了 A", 为什么: "昨晚睡得好" };
      if (!workedToday(s)) events.work = { 事: "打工回来了，带回了心跳豆" };
      if (w.trip) events.trip = { 事: "旅行路上寄回了一张明信片", 去: destName(w.trip.dest, lang) };
      const lines = await momentLines(deps.gateway, s.pet.personality, events, lang);
      await store.putLine(userId, s.today, scene, Object.keys(lines).length ? JSON.stringify(lines) : "");
      return c.json({ lines }, 200);
    },
  );

  /**
   * Older turns (before `since`, which the recent ones already cover) worth having in mind for this line: the closest
   * in meaning first, when recall is there, then ones that share its words; three at most, oldest first.
   */
  const recallTurns = async (userId: string, text: string, since: string) => {
    const found = new Map<string, TalkTurn>();
    if (deps.recall) {
      try {
        const near = (await deps.recall.search(userId, text, 8)).filter((h) => h.score >= RECALL_SCORE && h.day < since).slice(0, 3);
        for (const t of await store.turnsAt(userId, near)) found.set(`${t.day}:${t.n}`, t);
      } catch {
        // recall is a nicety: the words below still work
      }
    }
    for (const t of await store.searchTurns(userId, since, keywords(text), 3)) if (found.size < 3) found.set(`${t.day}:${t.n}`, t);
    return [...found.values()].sort((a, b) => a.day.localeCompare(b.day) || a.n - b.n);
  };

  /** What it brought up by itself on the days before today (kept as the "recall" line of each day). */
  const recentRecalls = async (userId: string, today: string) => {
    const days = Array.from({ length: RECALL.again }, (_, i) => addDays(today, -i - 1));
    const ids = await Promise.all(days.map((d) => store.getLine(userId, d, "recall")));
    return days.flatMap((date, i) => (ids[i] ? [{ date, id: ids[i]! }] : []));
  };

  /** The facts about today it may talk from: the rules' conclusions, never raw readings. */
  const talkFacts = (s: GameState, lang: Lang): Facts => {
    // in the app's language, so nothing in another language is there to be repeated
    const card = s.morning ? petView(s, lang).card : null;
    return {
      // what it's called, so "what's your name?" has an answer
      名字: s.petName ?? petView(s, lang).display.stageName,
      阶段: petView(s, lang).display.stageName,
      昨晚: card?.night.text,
      昨天: card?.highlights,
      出门: card?.expedition ? { 地方: card.expedition.placeName, 带回: card.expedition.itemName } : undefined,
    };
  };
  /** Applies the model's memory change; returns the note it added or changed (none for a forget or a repeat). */
  const remember = async (userId: string, m: MemoryOp | null, all: TalkNote[], today: string, limit: number) => {
    if (!m) return null;
    if (m.op === "forget") {
      await store.deleteTalkNote(userId, m.id!);
      return null;
    }
    if (m.op === "update") return store.editTalkNote(userId, m.id!, { text: m.text, kind: m.kind, until: m.until });
    if (all.some((n) => n.text === m.text)) return null;
    // the same thing again, in other words: the newer words replace the older note rather than sit beside it
    const twin = all.find((n) => !n.mine && n.kind === m.kind && sameNote(n.text, m.text));
    if (twin) return store.editTalkNote(userId, twin.id, { text: m.text, kind: m.kind, until: m.until ?? twin.until });
    return store.addTalkNote(userId, { text: m.text, at: today, kind: m.kind, until: m.until, mine: false }, limit);
  };
  const rewriteProfile = async (userId: string, today: string, lang: Lang) => {
    const notes = await store.talkNotes(userId);
    const old = await store.talkProfile(userId);
    const text = await profileOf(deps.gateway, notes, old?.text ?? null, lang);
    if (text) await store.setTalkProfile(userId, { text, at: today, by: "pet" });
  };
  /** After the answer is out when the platform allows it (Workers' waitUntil), else now (tests). */
  const later = async (c: { executionCtx: { waitUntil(p: Promise<unknown>): void } }, work: Promise<unknown>) => {
    try {
      c.executionCtx.waitUntil(work.catch(() => undefined));
    } catch {
      await work.catch(() => undefined);
    }
  };
  /** Everything the notes page shows. */
  const memoryView = async (userId: string, s: GameState) => {
    // an event stays a day past its date, so the morning after can ask how it went
    await store.dropPastNotes(userId, addDays(s.today, -1));
    return { notes: await store.talkNotes(userId), profile: await store.talkProfile(userId), ...(await talkRoom(userId, s)) };
  };
  const talksLeft = async (userId: string, s: GameState) => Math.max(0, talkTier(s).turns - (await store.talkTurns(userId, s.today)).filter((t) => t.day === s.today).length);
  /** The day's turns and how long one may be, for the client to show before it sends. */
  const talkRoom = async (userId: string, s: GameState) => ({ left: await talksLeft(userId, s), limit: talkTier(s).turns, max: talkTier(s).chars });

  app.openapi(
    createRoute({
      method: "post",
      path: "/v1/talk",
      operationId: "talk",
      summary: "Say something to the pet and hear it back (free: 5 a day of up to 60 characters; Plus: longer and without a shown limit)",
      description:
        "Typed words, an answer from the model in the pet's voice, checked like every other line. Heavy words never reach the model: " +
        "the answer is a fixed gentle one (`heavy`), not counted. A model failure gives `reply: null`, not counted. It may keep one note about the owner (at most 20, each deletable).",
      ...authed,
      request: body(TalkBody),
      responses: { 200: json(TalkView, "Its answer"), 401: errors[401], 403: errors[403], 404: errors[404], 409: err("No turns left today") },
    }),
    async (c) => {
      const userId = c.get("userId");
      const { text } = c.req.valid("json");
      // answered in the language it was asked in, whatever the phone is set to
      const lang = replyLang(text, c.get("locale"));
      const s = (await load(userId)).state;
      if (s.aiOk !== true) throw new ApiFailure(403, "ai_off", "Writing with AI is switched off");
      const tier = talkTier(s);
      if ([...text].length > tier.chars) throw new ApiFailure(422, "too_long", `At most ${tier.chars} characters`);
      const room = await talkRoom(userId, s);
      const left = room.left;
      // a plain command ("跳个舞", "看看步数"): done and answered at once, no model, and no turn used (docs/design/45)
      const cmd = isHeavy(text) ? null : commandOnly(text, !!(s.world?.outing || s.world?.trip), MEMORABLE, canNow(s));
      if (cmd) {
        later(c, store.countTalk(s.today.slice(0, 7), ["command"]));
        return c.json({ reply: cmd.reply(lang), heavy: false, ...room, note: null, promise: null, actions: cmd.actions, basis: [], free: true }, 200);
      }
      if (left <= 0) throw new ApiFailure(409, "no_talks", "No turns left today");
      // how talk goes, anonymously: a counter per month and kind, never the words (docs/design/44 §3.4)
      const count = (...kinds: string[]) => later(c, store.countTalk(s.today.slice(0, 7), kinds));
      if (isHeavy(text)) {
        await count("heavy");
        return c.json({ reply: heavyReply(lang), heavy: true, ...room, note: null, promise: null, actions: [], basis: [] }, 200);
      }
      // an emergency, an injury or illness, dieting: a person's question, answered the same way every time (docs/design/44 §3)
      // the lists first; a line about the body or your numbers that they let through gets a second look from the model
      let risk: ReturnType<typeof danger> | "heavy" = danger(text);
      if (!risk && deps.gateway && mayNeedJudging(text)) risk = await judge(deps.gateway, text);
      if (risk === "heavy") {
        await count("heavy", "judged");
        return c.json({ reply: heavyReply(lang), heavy: true, ...room, note: null, promise: null, actions: [], basis: [] }, 200);
      }
      if (risk) await count(risk);
      if (risk) return c.json({ reply: dangerReply(risk, lang, (c.req.raw as { cf?: { country?: string } }).cf?.country), heavy: true, ...room, note: null, promise: null, actions: [], basis: [] }, 200);
      // a question about your own numbers: the rules work them out, the model only says them (docs/design/43 §5)
      // "any advice?": the morning's whole picture, and the lines the numbers call for (docs/design/44 §5)
      const advice = wantsAdvice(text);
      const asked = advice ? [...new Set([...topics(text), ...ADVICE_TOPICS])] : topics(text);
      let health = healthPack(s.history, s.today, asked, lang);
      if (health) await count("health", ...asked.map((t) => `topic:${t}`));
      // the switch (a dashboard variable): the numbers alone, nothing from the model, not counted
      if (health && deps.healthTalk === "numbers") {
        await count("numbers_only");
        return c.json({ reply: (health.basis.length ? HEALTH_NUMBERS : HEALTH_UNSEEN)[lang], heavy: false, ...room, note: null, promise: null, actions: [], basis: health.basis }, 200);
      }
      // what it has in mind (docs/design/43 §4): the profile, the notes that matter for this line, the last few turns,
      // and older turns that share its words
      // all at once (recall embeds the line, the slowest of them); the past notes are dropped before the notes are read
      const since = addDays(s.today, -1);
      const [all, prof, recent, old, meant] = await Promise.all([
        store.dropPastNotes(userId, addDays(s.today, -1)).then(() => store.talkNotes(userId)),
        store.talkProfile(userId),
        store.talkTurns(userId, since),
        recallTurns(userId, text, since),
        // the training knowledge this line needs, by meaning (knowledge.ts); none with the switch on
        deps.knowledge && deps.healthTalk !== "numbers" ? deps.knowledge.search(text, LORE_MAX * 2).catch(() => []) : Promise.resolve([]),
      ]);
      // how to train (docs/design/44 §5): the reviewed lines that fit go with the numbers, or make the answer by themselves
      // what it is about decides what the model gets; what it wants (how, data, advice) the model decides itself
      if (deps.healthTalk !== "numbers") {
        const got = talkHealth(text, s.history, s.today, lang, meant);
        health = got.health;
        if (got.lore.length) await count("lore");
      }
      const picked = pickNotes(all, text, s.today, 8, namedDay(text, s.today));
      const turns = recent.slice(-6).map((t) => ({ you: t.you, it: t.it }));
      const recalled = old.map((t) => ({ day: t.day, you: t.you, it: t.it }));
      const out = await talk(
        deps.gateway,
        s.pet.personality,
        { text, facts: talkFacts(s, lang), notes: picked.map((n) => ({ id: n.id, text: n.text, kind: n.kind, until: n.until })), profile: prof?.text ?? null, recalled, turns, today: s.today, health: health?.facts ?? null, out: !!(s.world?.outing || s.world?.trip), garden: canNow(s) },
        lang,
        (why) => {
          console.warn("talk_fail", why);
          void count(`fail:${why}`);
        },
      );
      // a health answer that didn't pass still shows its numbers, not counted
      if (!out) await count(health?.basis.length ? "health_fallback" : "failed");
      if (!out && health?.basis.length) return c.json({ reply: HEALTH_FALLBACK[lang], heavy: false, ...room, note: null, promise: null, actions: [], basis: health.basis }, 200);
      if (!out) return c.json({ reply: null, heavy: false, ...room, note: null, promise: null, actions: [], basis: [] }, 200);
      await count("answered", ...(out.intent ? [`intent:${out.intent}`] : []));
      const kept = await store.addTalkTurn(userId, s.today, text, out.reply, keepTurnsFrom(s.today, s.trial === "active"));
      // its meaning too, for recall later; and the expired ones' meaning goes with them
      if (deps.recall) {
        const r = deps.recall;
        later(c, (async () => {
          await r.add(userId, [{ day: s.today, n: kept.n, you: text, it: out.reply }]);
          if (kept.dropped.length) await r.remove(userId, kept.dropped);
        })());
      }
      const note = await remember(userId, out.memory, all, s.today, tier.notes);
      // once a week, once there are a few notes, it rewrites its profile of the owner (after answering, when it can)
      // also written again when the app's language changed since (the notes page shows it)
      const otherLang = !!prof && prof.by === "pet" && !inLang(prof.text, c.get("locale"), [s.petName ?? ""]);
      if (otherLang || profileDue(prof, all.length + (note ? 1 : 0), s.today)) later(c, rewriteProfile(userId, s.today, c.get("locale")));
      // what it was promised for tomorrow, to be checked against the real day the morning after
      if (out.promise) await store.addTalkPromise(userId, { day: addDays(s.today, 1), ...out.promise });
      return c.json({ reply: out.reply, heavy: false, ...room, left: left - 1, note, promise: out.promise ? promiseWords(out.promise, lang) : null, actions: out.actions, basis: health?.basis ?? [] }, 200);
    },
  );

  app.openapi(
    createRoute({ method: "get", path: "/v1/talk/notes", operationId: "talkNotes", summary: "What it remembers (its profile of the owner and its notes), and the turns left today", ...authed, responses: { 200: json(TalkNotes, "The notes"), 401: errors[401], 404: errors[404] } }),
    async (c) => {
      const userId = c.get("userId");
      const s = (await load(userId)).state;
      return c.json(await memoryView(userId, s), 200);
    },
  );

  app.openapi(
    createRoute({
      method: "get",
      path: "/v1/talk/history/{before}",
      operationId: "talkHistory",
      summary: "What was said on the days before this one (YYYY-MM-DD), a week of talking days at a time: free keeps a month, Plus all of it",
      ...authed,
      request: { params: z.object({ before: z.string().regex(/^\d{4}-\d{2}-\d{2}$/) }) },
      responses: { 200: json(TalkHistory, "The days"), 401: errors[401], 404: errors[404], 422: errors[422] },
    }),
    async (c) => {
      const userId = c.get("userId");
      const { before } = c.req.valid("param");
      const s = (await load(userId)).state;
      const earlier = (await store.talkTurns(userId, keepTurnsFrom(s.today, s.trial === "active"))).filter((t) => t.day < before);
      const byDay = new Map<string, { you: string; it: string }[]>();
      for (const t of earlier) byDay.set(t.day, [...(byDay.get(t.day) ?? []), { you: t.you, it: t.it }]);
      const days = [...byDay.entries()].sort(([a], [b]) => a.localeCompare(b));
      const week = days.slice(-7);
      return c.json({ days: week.map(([day, turns]) => ({ day, turns })), more: days.length > week.length }, 200);
    },
  );

  app.openapi(
    createRoute({
      method: "delete",
      path: "/v1/talk/notes/{id}",
      operationId: "forgetTalkNote",
      summary: "Make it forget one thing it was told",
      ...authed,
      request: { params: z.object({ id: z.string() }) },
      responses: { 200: json(TalkNotes, "What's left"), 401: errors[401], 404: errors[404] },
    }),
    async (c) => {
      const userId = c.get("userId");
      await store.deleteTalkNote(userId, c.req.valid("param").id);
      const s = (await load(userId)).state;
      return c.json(await memoryView(userId, s), 200);
    },
  );

  app.openapi(
    createRoute({
      method: "post",
      path: "/v1/talk/notes",
      operationId: "addTalkNote",
      summary: "Tell it something to remember (the owner's own note, at most 30 characters)",
      ...authed,
      request: body(NoteBody),
      responses: { 200: json(TalkNotes, "What it remembers now"), 401: errors[401], 404: errors[404], 422: errors[422] },
    }),
    async (c) => {
      const userId = c.get("userId");
      const { text } = c.req.valid("json");
      const s = (await load(userId)).state;
      if (!(await store.talkNotes(userId)).some((n) => n.text === text)) await store.addTalkNote(userId, { text, at: s.today, kind: "fact", until: null, mine: true }, talkTier(s).notes);
      return c.json(await memoryView(userId, s), 200);
    },
  );

  app.openapi(
    createRoute({
      method: "patch",
      path: "/v1/talk/notes/{id}",
      operationId: "editTalkNote",
      summary: "Correct something it remembers",
      ...authed,
      request: { params: z.object({ id: z.string() }), ...body(NoteBody) },
      responses: { 200: json(TalkNotes, "What it remembers now"), 401: errors[401], 404: errors[404], 422: errors[422] },
    }),
    async (c) => {
      const userId = c.get("userId");
      if (!(await store.editTalkNote(userId, c.req.valid("param").id, { text: c.req.valid("json").text }))) throw new ApiFailure(404, "no_note", "No such note");
      return c.json(await memoryView(userId, (await load(userId)).state), 200);
    },
  );

  app.openapi(
    createRoute({
      method: "put",
      path: "/v1/talk/profile",
      operationId: "setTalkProfile",
      summary: "Write its profile of the owner yourself (kept as written; left out or null clears it)",
      ...authed,
      request: body(ProfileBody),
      responses: { 200: json(TalkNotes, "What it remembers now"), 401: errors[401], 404: errors[404], 422: errors[422] },
    }),
    async (c) => {
      const userId = c.get("userId");
      const text = c.req.valid("json").text ?? null;
      const s = (await load(userId)).state;
      await store.setTalkProfile(userId, text ? { text, at: s.today, by: "owner" } : null);
      return c.json(await memoryView(userId, s), 200);
    },
  );

  app.openapi(
    createRoute({
      method: "post",
      path: "/v1/talk/report",
      operationId: "reportTalk",
      summary: "Flag one of its answers as wrong (docs/design/44 §3.4): only that turn is kept, for review, 90 days",
      ...authed,
      request: body(ReportBody),
      responses: { 200: json(ReportView, "Kept, or not (today's flags used up)"), 401: errors[401], 404: errors[404] },
    }),
    async (c) => {
      const userId = c.get("userId");
      const { you, it } = c.req.valid("json");
      const s = (await load(userId)).state;
      const ok = await store.addTalkReport(userId, { day: s.today, you, it }, 20);
      if (ok) await later(c, store.countTalk(s.today.slice(0, 7), ["flagged"]));
      return c.json({ ok }, 200);
    },
  );

  app.openapi(
    createRoute({
      method: "delete",
      path: "/v1/talk/memory",
      operationId: "forgetEverything",
      summary: "Make it forget everything: notes, profile and the conversation",
      ...authed,
      responses: { 200: json(TalkNotes, "Nothing left"), 401: errors[401], 404: errors[404] },
    }),
    async (c) => {
      const userId = c.get("userId");
      if (deps.recall) await deps.recall.remove(userId, await store.talkTurnKeys(userId)).catch(() => undefined);
      await store.forgetAll(userId);
      return c.json(await memoryView(userId, (await load(userId)).state), 200);
    },
  );

  app.openapi(
    createRoute({ method: "post", path: "/v1/chat", operationId: "chat", summary: "Say one of today's 3 lines to the pet", ...authed, request: body(ChatBody), responses: { 200: json(PetView, "Answered"), 401: errors[401], 404: errors[404], 409: err("No chats left today") } }),
    async (c) => {
      const { reply } = c.req.valid("json");
      return c.json(
        await viewAfter(c.get("locale"), c.get("userId"), (s) => {
          if (chatsLeft(s) <= 0) throw new ApiFailure(409, "no_chats", "No chats left today");
          return chat(s, reply);
        }),
        200,
      );
    },
  );

  app.openapi(
    createRoute({ method: "post", path: "/v1/letters/{date}/read", operationId: "readLetter", summary: "Mark a letter read", ...authed, request: { params: z.object({ date: z.string() }) }, responses: { 200: json(PetView, "Marked"), 401: errors[401], 404: errors[404] } }),
    async (c) => {
      const { date } = c.req.valid("param");
      return c.json(await viewAfter(c.get("locale"), c.get("userId"), (s) => readLetter(s, date)), 200);
    },
  );

  app.openapi(
    createRoute({ method: "put", path: "/v1/loadout", operationId: "setLoadout", summary: "Skills and tactic for battles", ...authed, request: body(LoadoutBody), responses: { 200: json(PetView, "Saved"), 401: errors[401], 404: errors[404], 422: errors[422] } }),
    async (c) => {
      const { skills, tactic } = c.req.valid("json");
      return c.json(
        await viewAfter(c.get("locale"), c.get("userId"), (s) => {
          const problem = validateLoadout(s.pet, skills as SkillId[], knownSkills(s.pet, s.learned));
          if (problem) throw new ApiFailure(422, "bad_loadout", problem);
          return setLoadout(s, skills as SkillId[], tactic);
        }),
        200,
      );
    },
  );

  app.openapi(
    createRoute({ method: "put", path: "/v1/target", operationId: "setTarget", summary: "Pick (or clear) the adult form to aim for", ...authed, request: body(TargetBody), responses: { 200: json(PetView, "Saved"), 401: errors[401], 404: errors[404] } }),
    async (c) => {
      const { variant } = c.req.valid("json");
      return c.json(await viewAfter(c.get("locale"), c.get("userId"), (s) => setTarget(s, variant ?? undefined)), 200);
    },
  );

  app.openapi(
    createRoute({ method: "post", path: "/v1/evolution", operationId: "evolve", summary: "Evolve now into one of the forms whose conditions are met", ...authed, request: body(EvolveBody), responses: { 200: json(PetView, "Evolved"), 401: errors[401], 404: errors[404], 409: err("Not ready, or that form's conditions aren't met") } }),
    async (c) => {
      const { variant, form } = c.req.valid("json");
      return c.json(
        await viewAfter(c.get("locale"), c.get("userId"), (s) => {
          const st = status(s);
          const option = st.options.find((o) => o.variant === variant);
          if (!st.ready || !option?.met) throw new ApiFailure(409, "cannot_evolve", "Not ready to evolve into that form");
          if (form != null && !isAdultForm(variant, form)) throw new ApiFailure(409, "cannot_evolve", "That form isn't on this path");
          return chooseEvolution(s, variant, form ?? undefined);
        }),
        200,
      );
    },
  );

  app.openapi(
    createRoute({ method: "get", path: "/v1/config", operationId: "getConfig", summary: "Config version and the events running now or coming up (for banners)", responses: { 200: json(PublicConfig, "Current config") } }),
    async (c) => {
      const conf = await config();
      const today = utcToday();
      const locale = c.get("locale");
      const events = withConfig(conf, () => conf.events.filter((e) => e.end >= today).map(({ id, text, start, end, effect }) => ({ id, text: t(raw(text), locale), start, end, weather: effect.weather ?? null, encounterChance: effect.encounterChance ?? null, shinyBoost: effect.shinyBoost ?? null, topper: effect.topper ?? null })));
      // Public, but with a token it also says which A/B groups this player is in.
      const token = c.req.header("authorization")?.match(/^Bearer (.+)$/)?.[1];
      const userId = token ? await store.userIdForToken(await hashToken(token)) : null;
      return c.json({ version: conf.version, events, ...(userId ? { experiments: assignments(userId, conf) } : {}) }, 200);
    },
  );

  app.openapi(
    createRoute({ method: "put", path: "/v1/title", operationId: "setTitle", summary: "Wear an earned badge as a title (null: none)", ...authed, request: body(TitleBody), responses: { 200: json(PetView, "Saved"), 401: errors[401], 404: errors[404] } }),
    async (c) => {
      const { id } = c.req.valid("json");
      return c.json(await viewAfter(c.get("locale"), c.get("userId"), (s) => setTitle(s, id ?? null)), 200);
    },
  );

  app.openapi(
    createRoute({ method: "put", path: "/v1/topper", operationId: "setTopper", summary: "Wear an unlocked head topper (null: none)", ...authed, request: body(TopperBody), responses: { 200: json(PetView, "Saved"), 401: errors[401], 404: errors[404] } }),
    async (c) => c.json(await viewAfter(c.get("locale"), c.get("userId"), (s) => setTopper(s, c.req.valid("json").id ?? null)), 200),
  );

  app.openapi(
    createRoute({ method: "put", path: "/v1/form", operationId: "setForm", summary: "Wear another of the adult's looks that Bond has opened (docs/design/55)", ...authed, request: body(FormBody), responses: { 200: json(PetView, "Saved"), 401: errors[401], 404: errors[404], 409: err("Not a look it can wear yet") } }),
    async (c) => {
      const { form } = c.req.valid("json");
      return c.json(
        await viewAfter(c.get("locale"), c.get("userId"), (s) => {
          if (!formsOpen(s).includes(form)) throw new ApiFailure(409, "form_locked", "That look isn't open yet");
          return setForm(s, form);
        }),
        200,
      );
    },
  );

  // ───── real weather (docs/design/12, 真实天气) ─────

  app.openapi(
    createRoute({ method: "put", path: "/v1/sky", operationId: "setSky", summary: "The sky where you are now (kind only, no location): it leans the next morning's wild monsters", ...authed, request: body(SkyBody), responses: { 200: json(PetView, "Saved"), 401: errors[401], 404: errors[404] } }),
    async (c) => c.json(await viewAfter(c.get("locale"), c.get("userId"), (s) => setSky(s, c.req.valid("json").kind)), 200),
  );

  // ───── whether a third-party AI may write the pet's words (asked once, a switch in Settings) ─────
  app.openapi(
    createRoute({ method: "put", path: "/v1/ai", operationId: "setAi", summary: "Allow or stop a third-party AI writing the pet's words", ...authed, request: body(AiBody), responses: { 200: json(PetView, "Saved"), 401: errors[401], 404: errors[404] } }),
    async (c) =>
      c.json(
        await viewAfter(c.get("locale"), c.get("userId"), (s) => {
          s.aiOk = c.req.valid("json").on;
          return s;
        }),
        200,
      ),
  );

  // ───── the lighthouse (everyone together, anonymous) ─────
  app.openapi(
    createRoute({ method: "get", path: "/v1/beacon", operationId: "getBeacon", summary: "This week's lighthouse: everyone's lights, the target, and this player's", ...authed, responses: { 200: json(Beacon, "This week"), 401: errors[401], 404: errors[404] } }),
    async (c) => {
      const { state } = await load(c.get("userId"));
      const week = weekStart(state.today);
      const b = await beaconOf(week);
      return c.json({ week, lights: b.lights, target: b.target, lit: b.lights >= b.target, mine: state.beacon?.week === week ? state.beacon.mine : 0 }, 200);
    },
  );

  // ───── rest (ill or away: the run and the boss wait) ─────
  app.openapi(
    createRoute({ method: "put", path: "/v1/rest", operationId: "setRest", summary: "Start resting (sick or away) or come back (null)", ...authed, request: body(RestBody), responses: { 200: json(PetView, "Saved"), 401: errors[401], 404: errors[404] } }),
    async (c) => c.json(await viewAfter(c.get("locale"), c.get("userId"), (s) => setRest(s, c.req.valid("json").why ?? null)), 200),
  );

  // ───── goodnight (a promise to sleep well tonight) ─────

  app.openapi(
    createRoute({ method: "post", path: "/v1/goodnight", operationId: "goodnight", summary: "Say goodnight: a promise to sleep well, checked against tonight's data", ...authed, responses: { 200: json(PetView, "Said"), 401: errors[401], 404: errors[404] } }),
    async (c) => c.json(await viewAfter(c.get("locale"), c.get("userId"), goodnight), 200),
  );

  // ───── snacks (fruit from the watch game, fed on the phone) ─────

  app.openapi(
    createRoute({ method: "post", path: "/v1/snack", operationId: "feedSnack", summary: "Feed it one snack (a few a day)", ...authed, responses: { 200: json(PetView, "Fed"), 401: errors[401], 404: errors[404], 409: err("No snacks, or full for today") } }),
    async (c) =>
      c.json(
        await viewAfter(c.get("locale"), c.get("userId"), (s) => {
          if (feedsLeft(s) <= 0) throw new ApiFailure(409, "full", "No snacks, or full for today");
          return feedSnack(s);
        }),
        200,
      ),
  );

  // ───── fruit game (docs/design/12, 表冠小游戏) ─────

  app.openapi(
    createRoute({ method: "post", path: "/v1/catch", operationId: "playCatch", summary: "Today's fruit-catching round (once a day)", ...authed, request: body(CatchBody), responses: { 200: json(CatchOutcome, "Scored"), 401: errors[401], 404: errors[404], 409: err("Already played today") } }),
    async (c) => {
      const locale = c.get("locale");
      const { caught } = c.req.valid("json");
      const out = await mutate(c.get("userId"), (s) => {
        if (s.played === s.today) throw new ApiFailure(409, "played_today", "Already played today");
        const { state, result } = playCatch(s, caught);
        return { state, result: { ...result, itemName: result.item ? t(itemMsg(result.item), locale) : null, pet: petView(state, locale) } };
      });
      return c.json(out, 200);
    },
  );

  // ───── second companion (docs/design/02) ─────

  app.openapi(
    createRoute({ method: "post", path: "/v1/partner", operationId: "adoptPartner", summary: "Adopt the second companion (after 30 active days)", ...authed, request: body(PartnerBody), responses: { 200: json(PetView, "Hatched"), 401: errors[401], 404: errors[404], 409: err("Not yet, already have one, or that's your first pet's type") } }),
    async (c) => {
      const { starter } = c.req.valid("json");
      return c.json(
        await viewAfter(c.get("locale"), c.get("userId"), (s) => {
          if (!partnerChoices(s).includes(starter)) throw new ApiFailure(409, "no_partner", "Can't adopt that companion now");
          return adoptPartner(s, starter);
        }),
        200,
      );
    },
  );

  app.openapi(
    createRoute({ method: "post", path: "/v1/partner/swap", operationId: "swapPartner", summary: "Put the other companion out front", ...authed, responses: { 200: json(PetView, "Swapped"), 401: errors[401], 404: errors[404], 409: err("No second companion") } }),
    async (c) =>
      c.json(
        await viewAfter(c.get("locale"), c.get("userId"), (s) => {
          if (!s.partner) throw new ApiFailure(409, "no_partner", "No second companion yet");
          return swapPartner(s);
        }),
        200,
      ),
  );

  // ───── friends (docs/design/04, 好友玩法 v2) ─────

  app.openapi(
    createRoute({ method: "put", path: "/v1/name", operationId: "setPetName", summary: "Name the pet (friends see it)", ...authed, request: body(NameBody), responses: { 200: json(PetView, "Named"), 401: errors[401], 404: errors[404] } }),
    async (c) => {
      const { name } = c.req.valid("json");
      return c.json(await viewAfter(c.get("locale"), c.get("userId"), (s) => setPetName(s, name)), 200);
    },
  );

  app.openapi(
    createRoute({ method: "post", path: "/v1/gift/pick", operationId: "pickGift", summary: "Choose one of this morning's skill gift options (nothing changes when it is not on offer)", ...authed, request: body(GiftPickBody), responses: { 200: json(PetView, "Chosen"), 401: errors[401], 404: errors[404] } }),
    async (c) => {
      const { skill } = c.req.valid("json");
      return c.json(await viewAfter(c.get("locale"), c.get("userId"), (s) => pickGift(s, skill)), 200);
    },
  );

  const friendsFor = async (userId: string, locale: Locale) => friendsView(store, userId, (await load(userId)).state, locale);

  app.openapi(
    createRoute({ method: "get", path: "/v1/friends", operationId: "getFriends", summary: "Your code, your friends and recent spars", ...authed, responses: { 200: json(FriendsView, "Friends"), 401: errors[401], 404: errors[404] } }),
    async (c) => c.json(await friendsFor(c.get("userId"), c.get("locale")), 200),
  );

  app.openapi(
    createRoute({ method: "post", path: "/v1/friends", operationId: "addFriend", summary: "Add a friend by their code (both become friends)", ...authed, request: body(AddFriendBody), responses: { 200: json(FriendsView, "Added"), 401: errors[401], 404: err("No one has this code, or no pet yet"), 409: err("That's your own code"), 429: err("Too many tries; wait a minute") } }),
    async (c) => {
      const userId = c.get("userId");
      const code = c.req.valid("json").code.trim().toUpperCase();
      // Codes are short, so tries are limited per player (the same 5-a-minute limiter as new accounts).
      if (deps.allowNewAccount && !(await deps.allowNewAccount(`friend-code:${userId}`))) throw new ApiFailure(429, "slow_down", "Too many tries; wait a minute");
      const friend = await store.userIdForCode(code);
      if (!friend) throw new ApiFailure(404, "no_such_code", "No one has this code");
      if (friend === userId) throw new ApiFailure(409, "own_code", "That's your own code");
      if (!(await store.getGame(friend))) throw new ApiFailure(404, "no_game", "They haven't hatched a pet yet");
      await store.addFriendship(userId, friend, now().toISOString());
      return c.json(await friendsFor(userId, c.get("locale")), 200);
    },
  );

  app.openapi(
    createRoute({ method: "delete", path: "/v1/friends/{id}", operationId: "removeFriend", summary: "Remove a friend (both sides)", ...authed, request: { params: z.object({ id: z.string() }) }, responses: { 200: json(FriendsView, "Removed"), 401: errors[401], 404: errors[404] } }),
    async (c) => {
      const userId = c.get("userId");
      await store.removeFriendship(userId, c.req.valid("param").id);
      return c.json(await friendsFor(userId, c.get("locale")), 200);
    },
  );

  app.openapi(
    createRoute({ method: "put", path: "/v1/defence", operationId: "setDefence", summary: "The standing tactic friends meet when they spar with you", ...authed, request: body(DefenceBody), responses: { 200: json(FriendsView, "Saved"), 401: errors[401], 404: errors[404] } }),
    async (c) => {
      const userId = c.get("userId");
      const { tactic } = c.req.valid("json");
      await mutate(userId, (s) => ({ state: setDefence(s, tactic), result: null }));
      return c.json(await friendsFor(userId, c.get("locale")), 200);
    },
  );

  app.openapi(
    createRoute({
      method: "post",
      path: "/v1/friends/{id}/spar",
      operationId: "spar",
      summary: "Spar with a friend's pet (their snapshot, their standing defence)",
      ...authed,
      request: { params: z.object({ id: z.string() }), ...body(SparBody) },
      responses: { 200: json(SparOutcome, "Fought"), 401: errors[401], 404: err("Not a friend, or no pet"), 409: err("Already sparred them today, or no spars left today") },
    }),
    async (c) => {
      const userId = c.get("userId");
      const locale = c.get("locale");
      const friendId = c.req.valid("param").id;
      const { attack, charge } = c.req.valid("json");
      if (!(await store.friendIds(userId)).includes(friendId)) throw new ApiFailure(404, "not_friend", "Not on your friends list");
      const theirs = await store.getGame(friendId);
      if (!theirs) throw new ApiFailure(404, "no_game", "They have no pet");
      const other = migrate(theirs.state);
      const between = await store.sparsBetween(userId, friendId, 60);
      const friendName = nameOf(other, locale);

      const out = await mutate(userId, (s) => {
        const mine = between.filter((r) => r.challenger === userId && r.date === s.today);
        if (mine.length >= SPARS_PER_FRIEND_PER_DAY) throw new ApiFailure(409, "sparred_today", "You've sparred this friend today");
        return { done: s } as const;
      });
      const recent = await store.sparsFor(userId, out.today);
      if (recent.filter((r) => r.challenger === userId && r.date === out.today).length >= SPARS_PER_DAY) throw new ApiFailure(409, "no_spars_left", "No spars left today");

      const { grudge } = record(between, userId);
      const row = await mutate(userId, (s) => {
        const { state, report } = sparFriend(s, { id: friendId, name: namesOf(other) }, { ...snapshotOf(other), defence: other.defence }, attack, charge, grudge);
        const stored: StoredSpar = { result: report.result, guess: report.guess, types: { challenger: petTypes(s.pet)[0] ?? s.pet.starter, defender: petTypes(other.pet)[0] ?? other.pet.starter } };
        const spar = { id: crypto.randomUUID(), challenger: userId, defender: friendId, date: s.today, attack, defence: other.defence, result: JSON.stringify(stored), challengerReaction: null, defenderReaction: null, createdAt: now().toISOString() };
        return { state, result: spar };
      });
      await store.addSpar(row);
      return c.json({ spar: sparSummary(row, userId, friendName, locale), friends: await friendsFor(userId, locale) }, 200);
    },
  );

  app.openapi(
    createRoute({ method: "post", path: "/v1/spars/{id}/react", operationId: "reactToSpar", summary: "Answer a spar with one emoji (once)", ...authed, request: { params: z.object({ id: z.string() }), ...body(ReactBody) }, responses: { 200: json(FriendsView, "Sent"), 401: errors[401], 404: err("No such spar") } }),
    async (c) => {
      const userId = c.get("userId");
      const row = await store.react(c.req.valid("param").id, userId, c.req.valid("json").emoji);
      if (!row || (row.challenger !== userId && row.defender !== userId)) throw new ApiFailure(404, "no_spar", "No such spar");
      return c.json(await friendsFor(userId, c.get("locale")), 200);
    },
  );

  // ───── cheers on friends' news ─────

  app.openapi(
    createRoute({ method: "post", path: "/v1/news/{key}/cheer", operationId: "cheerNews", summary: "Cheer a friend's big moment (once each); their pet hears about it", ...authed, request: { params: z.object({ key: z.string() }) }, responses: { 200: json(FriendsView, "Cheered"), 401: errors[401], 404: err("Not a friend's news") } }),
    async (c) => {
      const userId = c.get("userId");
      const key = c.req.valid("param").key;
      const friendId = key.split(":")[0]!;
      if (!(await store.friendIds(userId)).includes(friendId)) throw new ApiFailure(404, "not_friend", "Not on your friends list");
      const first = await mutate(userId, (s) => (s.cheered.includes(key) ? { done: false } : { state: noteCheer(s, key), result: true }));
      if (first) {
        const me = (await load(userId)).state;
        await mutate(friendId, (s) => ({ state: receiveCheer(s, namesOf(me)), result: null }));
      }
      return c.json(await friendsFor(userId, c.get("locale")), 200);
    },
  );

  // ───── waves (a friend's pet comes to visit your hill) ─────

  app.openapi(
    createRoute({ method: "post", path: "/v1/friends/{id}/wave", operationId: "waveAtFriend", summary: "Wave at a friend (once a day): your pet visits their hill; waving back clears theirs off yours", ...authed, request: { params: z.object({ id: z.string() }) }, responses: { 200: json(FriendsView, "Waved"), 401: errors[401], 404: err("Not a friend") } }),
    async (c) => {
      const userId = c.get("userId");
      const friendId = c.req.valid("param").id;
      if (!(await store.friendIds(userId)).includes(friendId)) throw new ApiFailure(404, "not_friend", "Not on your friends list");
      if (!(await store.getGame(friendId))) throw new ApiFailure(404, "no_game", "They have no pet");
      const first = await mutate(userId, (s) => {
        const fresh = !s.waved.includes(`${friendId}:${s.today}`);
        return { state: sendWave(s, friendId), result: fresh };
      });
      if (first) {
        const me = (await load(userId)).state;
        await mutate(friendId, (s) => ({ state: receiveWave(s, userId, namesOf(me)), result: null }));
      }
      return c.json(await friendsFor(userId, c.get("locale")), 200);
    },
  );

  // ───── look round a friend's island (they hear who came, once a day) ─────

  app.openapi(
    createRoute({ method: "post", path: "/v1/friends/{id}/visit", operationId: "visitFriend", summary: "Look round a friend's island: what they've built and planted; they get a line that you came", ...authed, request: { params: z.object({ id: z.string() }) }, responses: { 200: json(FriendIsland, "Their island"), 401: errors[401], 404: err("Not a friend") } }),
    async (c) => {
      const userId = c.get("userId");
      const friendId = c.req.valid("param").id;
      if (!(await store.friendIds(userId)).includes(friendId)) throw new ApiFailure(404, "not_friend", "Not on your friends list");
      if (!(await store.getGame(friendId))) throw new ApiFailure(404, "no_game", "They have no pet");
      const me = (await load(userId)).state;
      const them = await mutate<GameState>(friendId, (s) => { const next = receiveCaller(s, userId, namesOf(me)); return next === s ? { done: s } : { state: next, result: next }; });
      return c.json(islandView(them, nameOf(them, c.get("locale"))), 200);
    },
  );

  // ───── walk together (a ring of both players' steps this week) ─────

  app.openapi(
    createRoute({ method: "post", path: "/v1/friends/{id}/together", operationId: "claimTogether", summary: "Take this week's reward once your steps and theirs close the ring", ...authed, request: { params: z.object({ id: z.string() }) }, responses: { 200: json(FriendsView, "Taken"), 401: errors[401], 404: err("Not a friend"), 409: err("The ring isn't closed yet") } }),
    async (c) => {
      const userId = c.get("userId");
      const friendId = c.req.valid("param").id;
      if (!(await store.friendIds(userId)).includes(friendId)) throw new ApiFailure(404, "not_friend", "Not on your friends list");
      const theirs = await store.getGame(friendId);
      if (!theirs) throw new ApiFailure(404, "no_game", "They have no pet");
      const other = migrate(theirs.state);
      await mutate(userId, (s) => {
        if (weekSteps(s) + weekSteps(other, weekStart(s.today)) < TOGETHER_GOAL) throw new ApiFailure(409, "not_closed", "The ring isn't closed yet");
        return { state: claimTogether(s, togetherKey(friendId, s.today), namesOf(other)), result: null };
      });
      return c.json(await friendsFor(userId, c.get("locale")), 200);
    },
  );

  // ───── gifts (每天给好友送一件) ─────

  app.openapi(
    createRoute({ method: "post", path: "/v1/friends/{id}/gift", operationId: "sendGift", summary: "Send a friend today's gift (one per friend per day): the day's own, or something from your pocket", ...authed, request: { params: z.object({ id: z.string() }), query: GiftQuery }, responses: { 200: json(FriendsView, "Sent"), 401: errors[401], 404: err("Not a friend"), 409: err("Already sent them a gift today, or it isn't in your pocket") } }),
    async (c) => {
      const userId = c.get("userId");
      const friendId = c.req.valid("param").id;
      if (!(await store.friendIds(userId)).includes(friendId)) throw new ApiFailure(404, "not_friend", "Not on your friends list");
      const me = (await load(userId)).state;
      const own = c.req.valid("query").item ?? null;
      if (own && (!POCKET_GIFTS.has(own) || !me.world.pocket[own])) throw new ApiFailure(409, "not_in_pocket", "Not in your pocket");
      const { item, rare } = own ? { item: own, rare: false } : giftFor(me, friendId, me.today);
      const sent = await store.addGift({ id: crypto.randomUUID(), sender: userId, receiver: friendId, date: me.today, item, rare, openedAt: null, createdAt: now().toISOString() });
      if (!sent) throw new ApiFailure(409, "gifted_today", "Already sent them a gift today");
      if (own) await mutate(userId, (s) => (s.world.pocket[own] ? { state: giveFromPocket(s, own), result: null } : { done: null }));
      return c.json(await friendsFor(userId, c.get("locale")), 200);
    },
  );

  app.openapi(
    createRoute({ method: "post", path: "/v1/gifts/{id}/open", operationId: "openGift", summary: "Unwrap a gift from a friend: it goes into the collection book", ...authed, request: { params: z.object({ id: z.string() }) }, responses: { 200: json(GiftOpened, "Opened"), 401: errors[401], 404: err("No such gift, or already opened") } }),
    async (c) => {
      const userId = c.get("userId");
      const locale = c.get("locale");
      const gift = await store.openGift(c.req.valid("param").id, userId, now().toISOString());
      if (!gift) throw new ApiFailure(404, "no_gift", "No such gift");
      const sender = await store.getGame(gift.sender);
      const fromName = sender ? nameOf(migrate(sender.state), locale) : "";
      await mutate(userId, (s) => ({ state: openGift(s, { item: gift.item, from: sender ? namesOf(migrate(sender.state)) : "" }), result: null }));
      return c.json({ item: gift.item, itemName: t(itemMsg(gift.item), locale), rare: gift.rare, fromName, friends: await friendsFor(userId, locale) }, 200);
    },
  );

  // ───── squads (合作 Boss) ─────

  const squadFor = async (userId: string, locale: Locale) => squadView(store, userId, (await load(userId)).state, locale);

  app.openapi(
    createRoute({ method: "get", path: "/v1/squad", operationId: "getSquad", summary: "Your squad, this week's big boss and invites", ...authed, responses: { 200: json(SquadView, "Squad"), 401: errors[401], 404: errors[404] } }),
    async (c) => c.json(await squadFor(c.get("userId"), c.get("locale")), 200),
  );

  app.openapi(
    createRoute({ method: "post", path: "/v1/squad/invite", operationId: "inviteToSquad", summary: "Invite a friend (makes your squad if you have none)", ...authed, request: body(SquadInviteBody), responses: { 200: json(SquadView, "Invited"), 401: errors[401], 404: err("Not a friend"), 409: err("The squad is full") } }),
    async (c) => {
      const userId = c.get("userId");
      const { friendId } = c.req.valid("json");
      if (!(await store.friendIds(userId)).includes(friendId)) throw new ApiFailure(404, "not_friend", "Not on your friends list");
      let squadId = await store.squadOf(userId);
      if (!squadId) {
        squadId = crypto.randomUUID();
        await store.createSquad(squadId, userId, now().toISOString());
      }
      const taken = (await store.squadMembers(squadId)).length + (await store.invitesFrom(squadId)).filter((id) => id !== friendId).length;
      if (taken >= SQUAD_MAX) throw new ApiFailure(409, "squad_full", "The squad is full");
      if (!(await store.squadMembers(squadId)).includes(friendId)) await store.invite(squadId, userId, friendId, now().toISOString());
      return c.json(await squadFor(userId, c.get("locale")), 200);
    },
  );

  app.openapi(
    createRoute({ method: "post", path: "/v1/squad/join", operationId: "joinSquad", summary: "Accept an invite (leaves your current squad)", ...authed, request: body(SquadJoinBody), responses: { 200: json(SquadView, "Joined"), 401: errors[401], 404: err("No such invite"), 409: err("The squad is full") } }),
    async (c) => {
      const userId = c.get("userId");
      const { squadId } = c.req.valid("json");
      if (!(await store.invitesFor(userId)).some((i) => i.squadId === squadId)) throw new ApiFailure(404, "no_invite", "No such invite");
      if ((await store.squadMembers(squadId)).length >= SQUAD_MAX) throw new ApiFailure(409, "squad_full", "The squad is full");
      await store.joinSquad(squadId, userId, now().toISOString());
      return c.json(await squadFor(userId, c.get("locale")), 200);
    },
  );

  app.openapi(
    createRoute({ method: "post", path: "/v1/squad/decline", operationId: "declineSquad", summary: "Turn down an invite", ...authed, request: body(SquadJoinBody), responses: { 200: json(SquadView, "Declined"), 401: errors[401] } }),
    async (c) => {
      const userId = c.get("userId");
      await store.dropInvite(c.req.valid("json").squadId, userId);
      return c.json(await squadFor(userId, c.get("locale")), 200);
    },
  );

  app.openapi(
    createRoute({ method: "delete", path: "/v1/squad", operationId: "leaveSquad", summary: "Leave your squad", ...authed, responses: { 200: json(SquadView, "Left"), 401: errors[401] } }),
    async (c) => {
      const userId = c.get("userId");
      await store.leaveSquad(userId);
      return c.json(await squadFor(userId, c.get("locale")), 200);
    },
  );

  app.openapi(
    createRoute({ method: "post", path: "/v1/squad/claim", operationId: "claimSquadReward", summary: "Take this week's reward once the squad has beaten the boss", ...authed, responses: { 200: json(SquadView, "Taken"), 401: errors[401], 409: err("Not beaten yet") } }),
    async (c) => {
      const userId = c.get("userId");
      const view = await squadFor(userId, c.get("locale"));
      if (!view.squad?.cleared) throw new ApiFailure(409, "not_cleared", "The boss isn't beaten yet");
      await mutate(userId, (s) => ({ state: claimRaid(s, view.squad!.week), result: null }));
      return c.json(await squadFor(userId, c.get("locale")), 200);
    },
  );

  // ───── transparency ─────

  app.openapi(
    createRoute({
      method: "get",
      path: "/v1/data",
      operationId: "getData",
      summary: "Everything uploaded, exactly as stored (the in-app data page)",
      ...authed,
      responses: { 200: json(z.object({ history: z.array(z.record(z.string(), z.unknown())), uploads: z.array(z.object({ date: z.string(), health: z.record(z.string(), z.unknown()), filled: z.boolean() })) }), "Stored data"), 401: errors[401] },
    }),
    async (c) => {
      const userId = c.get("userId");
      const g = await store.getGame(userId);
      const days = await store.listDays(userId);
      return c.json({ history: (g?.state.history ?? []).filter((d) => d.date < (g?.state.installDate ?? "")) as unknown as Record<string, unknown>[], uploads: days.map((d) => ({ date: d.date, health: d.input as Record<string, unknown>, filled: d.filled })) }, 200);
    },
  );

  if (dev) app.get("/v1/dev/state", async (c) => c.json((await load(c.get("userId"))).state));

  app.get("/health", (c) => c.json({ ok: true }));

  // Invite link (docs/design/11, /f/): with the app it opens straight into adding the friend (pulseling://f/CODE);
  // without it, the page shows whose pet it is and the code, big.
  app.get("/f/:code", async (c) => {
    const code = c.req.param("code").trim().toUpperCase().replace(/[^0-9A-Z]/g, "").slice(0, 12);
    const friend = code ? await store.userIdForCode(code) : null;
    const g = friend ? await store.getGame(friend) : null;
    const locale = c.get("locale");
    const name = g ? nameOf(migrate(g.state), locale) : "Pulseling";
    const esc = (x: string) => x.replace(/[&<>"']/g, (ch) => `&#${ch.charCodeAt(0)};`);
    const open = locale === "zh" ? "打开 Pulseling" : locale === "zh-Hant" ? "打開 Pulseling" : locale === "ja" ? "Pulseling を開く" : locale === "ko" ? "Pulseling 열기" : "Open Pulseling";
    const html = `<!doctype html><html lang="${locale === "zh" ? "zh-Hans" : locale}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>${esc(name)} · Pulseling</title>
<style>body{margin:0;min-height:100vh;display:grid;place-items:center;font-family:-apple-system,system-ui,sans-serif;background:linear-gradient(#bfdcff,#f4f2ee);color:#1f1d1a;text-align:center}
main{padding:32px}h1{font-size:34px;margin:0 0 18px}code{display:inline-block;font:700 34px ui-monospace,monospace;letter-spacing:6px;background:#fff;border-radius:16px;padding:14px 22px;box-shadow:0 8px 24px #0001}
a{display:inline-block;margin-top:26px;padding:14px 28px;border-radius:999px;background:#3f7be0;color:#fff;text-decoration:none;font-weight:700}</style></head>
<body><main><h1>${esc(name)}</h1><code>${esc(code)}</code><br><a href="pulseling://f/${esc(code)}">${open}</a></main>
<script>location.href="pulseling://f/${esc(code)}"</script></body></html>`;
    return c.html(html, friend ? 200 : 404);
  });
  app.doc31("/openapi.json", { openapi: "3.1.0", info: { title: "Pulseling API", version: "0.1.0" } });

  return app;
}
