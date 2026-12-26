import { z } from "@hono/zod-openapi";
import { AFFINITY_FEEDS } from "@pulseling/engine";

const date = z.string().regex(/^\d{4}-\d{2}-\d{2}$/, "YYYY-MM-DD").openapi({ example: "2026-11-24" });
const n = (max: number, min = 0) => z.number().min(min).max(max).optional();

/**
 * One day of health data, summarised on the phone (docs/design/03, 11). Mirrors `DailyHealth` in packages/engine.
 * Bounds only reject values no real day can have; the engine applies its own per-metric caps on top.
 */
export const DayHealth = z
  .object({
    worn: z.boolean().openapi({ description: "Watch worn ~4 h in the daytime, or ≥ 1,500 steps on any device" }),
    steps: n(150_000),
    standHours: n(24),
    activeEnergyKcal: n(15_000),
    flightsClimbed: n(1_000),
    sleepMinutes: n(1_440),
    bedtimeMinutes: n(720, -720).openapi({ description: "First sleep relative to midnight, 23:30 → -30" }),
    deepSleepRatio: n(1),
    nightHrvMs: n(400),
    restingHr: n(250, 20),
    highHrZoneMinutes: n(1_440),
    intervalMinutes: n(1_440),
    strengthMinutes: n(1_440),
    highIntensityMinutes: n(1_440),
    cardioMinutes: n(1_440),
    distanceKm: n(500),
    remSleepRatio: n(1),
    nightRespiratoryRate: n(60).openapi({ description: "Mean breaths a minute while asleep" }),
    vo2Max: n(100).openapi({ description: "Cardio fitness estimate (mL/kg/min), on days the watch made one" }),
    trimp: n(5_000).openapi({ description: "Training load: minutes weighted by heart-rate reserve band (1 at 50–60% … 5 at 90%+)" }),
    workouts: z
      .array(
        z.object({
          activity: z.string().max(40),
          kind: z.enum(["cardio", "strength", "interval", "walk", "other"]),
          start: n(1_440).openapi({ description: "Minutes after midnight it started" }),
          minutes: z.number().min(0).max(1_440),
          avgHr: n(250),
          trimp: n(5_000),
        }),
      )
      .max(20)
      .optional()
      .openapi({ description: "The day's workouts one by one" }),
    daylightMinutes: n(1_440).openapi({ description: "Minutes in daylight (watch)" }),
    mindfulMinutes: n(1_440).openapi({ description: "Mindful minutes" }),
    moodLogged: z.boolean().optional().openapi({ description: "A mood or emotion was logged" }),
    easyDay: z.boolean().optional().openapi({ description: "An easy day (the phone saw a period day); no other detail is sent" }),
    hrRecovery: n(120).openapi({ description: "Heart rate drop one minute after a workout (bpm), the day's average" }),
  })
  .strict()
  .openapi("DayHealth");

export const DatedHealth = DayHealth.extend({ date }).openapi("DatedHealth");

export const NewGame = z
  .object({
    starter: z.enum(["grass", "water", "fire"]),
    installDate: date.openapi({ description: "The phone's local date at hatch" }),
    history: z.array(DatedHealth).max(28).openapi({ description: "Up to 28 days before installDate. Missing days count as not worn (Health access denied → send [])" }),
  })
  .openapi("NewGame");

export const DayUpload = z.object({ date, health: DayHealth }).openapi("DayUpload");

export const Charge = z.object({ charge: z.number().min(0).max(1).openapi({ description: "The watch tap, 0–1" }) }).openapi("Charge");
export const LineBody = z
  .object({
    scene: z.enum(["morning", "postcard", "weekly", "insight", "battle", "visit", "month", "year", "pick"]),
    key: z.string().max(40).optional().openapi({ description: "Which one: a postcard's outing (its return time), a weekly letter's date, the Monday of the week an insight is about, a boss fight's date, the day of the visitors, the month (YYYY-MM) of a month's report, the year of the year's story. Morning needs none." }),
  })
  .openapi("LineRequest");
export const LineView = z.object({ text: z.string().nullable().openapi({ description: "The pet's line for today, or null: nothing extra to show" }) }).openapi("Line");
export const MomentsView = z
  .object({ lines: z.record(z.string(), z.string()).openapi({ description: "A line per moment that may happen today (harvest, classA, work, visitor, trip, water): absent when there's none" }) })
  .openapi("Moments");
export const TalkBody = z.object({ text: z.string().trim().min(1).max(500) }).openapi("TalkRequest");
const TalkNoteView = z.object({
  id: z.string(),
  text: z.string(),
  at: z.string(),
  kind: z.enum(["fact", "like", "goal", "plan", "event"]).openapi({ description: "What it's about: a fact, a like, a goal, a plan of theirs, or an event that passes" }),
  until: z.string().nullable().openapi({ description: "When an event is over (it's forgotten the day after); null for the rest" }),
  mine: z.boolean().openapi({ description: "The owner wrote it themself" }),
});
const TalkProfileView = z.object({ text: z.string(), at: z.string(), by: z.enum(["pet", "owner"]) });
export const NoteBody = z.object({ text: z.string().trim().min(1).max(30) }).openapi("NoteRequest");
export const ProfileBody = z.object({ text: z.string().trim().min(1).max(300).nullable().optional() }).openapi("ProfileRequest");
export const ReportBody = z
  .object({
    you: z.string().max(500).openapi({ description: "What the owner said (empty when it spoke first)" }),
    it: z.string().min(1).max(600).openapi({ description: "Its answer, the one flagged" }),
  })
  .openapi("ReportRequest");
export const ReportView = z.object({ ok: z.boolean().openapi({ description: "False once today's flags are used up (20)" }) }).openapi("Report");
export const TalkView = z
  .object({
    reply: z.string().nullable().openapi({ description: "What it says back; null if it didn't catch that (not counted)" }),
    heavy: z.boolean().openapi({ description: "True when the reply is the fixed, gentle one for heavy words: the model never saw them" }),
    left: z.number().int().openapi({ description: "Turns left today" }),
    limit: z.number().int().openapi({ description: "Turns a day (free 5; Plus a quiet ceiling)" }),
    max: z.number().int().openapi({ description: "Characters one turn may have (free 60, Plus 500)" }),
    note: TalkNoteView.nullable().openapi({ description: "Something it kept from this turn" }),
    promise: z.string().nullable().openapi({ description: "A promise it wrote down for tomorrow, in words ('走 8000 步'), checked the morning after" }),
    actions: z
      .array(
        z
          .object({
            tool: z.string().openapi({ description: "go (walk somewhere on the island), do (a move), open (a page): docs/design/45; garden (plant or pick): docs/design/46" }),
            arg: z.string().openapi({ description: "go: pond fire tent board mailbox come; do: hop dance sleep swim pet; open: today steps pet dex friends keepsakes data board room; garden: plant harvest; work: a job id; study: a course (stat id); trip: a place" }),
            confirm: z.boolean().optional().openapi({ description: "Not done yet: shown as a card under the answer, done only if the owner says yes (work, study, trip)" }),
          })
          .openapi("TalkAction"),
      )
      .openapi({ description: "What it was told to do and will, in order (at most 2); empty when nothing" }),
    free: z.boolean().optional().openapi({ description: "A plain command, answered without the model: it didn't use up a turn" }),
    basis: z
      .array(z.object({ label: z.string().openapi({ description: "The number it was given: 'HRV 58 ms · 昨晚'" }), detail: z.string().nullable().openapi({ description: "Your usual, when there is one: '平常 52–64 ms'" }) }).openapi("TalkBasis"))
      .openapi({ description: "Where the numbers in a health answer came from (docs/design/43 §5); empty otherwise" }),
  })
  .openapi("Talk");
export const TalkNotes = z.object({ notes: z.array(TalkNoteView), profile: TalkProfileView.nullable().openapi({ description: "Its profile of the owner, if it has one" }), left: z.number().int(), limit: z.number().int(), max: z.number().int() }).openapi("TalkNotes");
export const TalkHistory = z
  .object({
    days: z.array(z.object({ day: z.string(), turns: z.array(z.object({ you: z.string(), it: z.string() })) }).openapi("TalkDay")).openapi({ description: "Up to a week of days with talk, oldest first" }),
    more: z.boolean().openapi({ description: "There are earlier days still kept" }),
  })
  .openapi("TalkHistory");
export const ChatBody = z.object({ reply: z.enum(["pet", "cheer", "sleep-early", "move", "tired"]) }).openapi("Chat");
export const LoadoutBody = z.object({ skills: z.array(z.string()).length(4), tactic: z.enum(["aggressive", "balanced", "cautious"]) }).openapi("Loadout");
const variant = z.enum(["pure", "flying", "fighting", "electric", "ground", "shadow", "dragon"]);
export const TargetBody = z.object({ variant: variant.nullable() }).openapi("Target");
export const EvolveBody = z.object({ variant, form: z.string().nullable().optional().openapi({ description: "Who it grows into on that path; left out, the path's first" }) }).openapi("Evolve");
// assault beats ambush beats guard beats assault. Registered without a description: a described $ref becomes an allOf wrapper in the Swift client.
export const SparTactic = z.enum(["assault", "ambush", "guard"]).openapi("SparTactic");
export const NameBody = z.object({ name: z.string().max(40) }).openapi("PetName");
export const GiftQuery = z.object({ item: z.string().max(40).optional().openapi({ description: "Something from your pocket (food, a seed or a keepsake) instead of the day's gift: it goes into their pocket" }) });
export const GiftPickBody = z.object({ skill: z.string().max(40) }).openapi("GiftPick");
export const DefenceBody =z.object({ tactic: SparTactic }).openapi("Defence");
export const AddFriendBody = z.object({ code: z.string().min(4).max(12) }).openapi("AddFriend");
export const SparBody = z.object({ attack: SparTactic, charge: z.number().min(0).max(1) }).openapi("Spar");
export const ReactBody = z.object({ emoji: z.enum(["grr", "respect", "lol"]) }).openapi("React");

export const Account = z.object({ userId: z.string(), token: z.string() }).openapi("Account");

/** The small world's things (docs/design/14): the pocket, what's put down, the garden, today's mounds. */
/** A friend's island as a guest sees it: what they've built and planted, and how far it has grown. */
export const friendIslandFields = { placed: true, plots: true, walked: true, grown: true, stageSteps: true, growSteps: true, spots: true } as const;
const PondPlan = z.object({
  kind: z.string().max(16), target: z.number().int().positive(), minimum: z.number().int().positive(),
  weekdays: z.array(z.number().int().min(1).max(7)).min(1).max(7), hour: z.number().int().min(0).max(23),
}).openapi("PondPlan");

const PracticeReport = z.object({
  move: z.string(), foe: z.string(), date: z.string(), won: z.boolean(), turns: z.number().int(),
  hp: z.number().int(), enemy: z.number().int(), blocked: z.number().int(), bonus: z.number().int(),
  opening: z.string(), shields: z.number().int(), borrowed: z.boolean(), learned: z.string().optional(),
}).openapi("PracticeReport");

const PetBond = z.object({
  answers: z.number().int().optional(), days: z.number().int(), last: z.string(), favorite: z.string(), wish: z.string(), first: z.string(),
  form: z.string().optional(), evolved: z.string().optional(),
  play: z.number().int(), nest: z.number().int(), sing: z.number().int(),
  wins: z.number().int(), rivals: z.number().int(), streak: z.number().int(), bouts: z.number().int(), previous: z.string().optional(),
}).openapi("PetBond");

const PartnerDuel = z.object({
  foe: z.number().int(), turn: z.number().int(), hp: z.number().int(), enemy: z.number().int(),
  energy: z.number().int(), rage: z.number().int(), intent: z.string(), form: z.string(), move: z.string().optional(),
  used: z.boolean(), done: z.boolean(), won: z.boolean(),
  log: z.array(z.object({ order: z.string(), rival: z.string(), dealt: z.number().int(), taken: z.number().int(),
    saved: z.number().int(), gift: z.boolean(), skill: z.boolean() })),
}).openapi("PartnerDuel");

const PondState = z.object({
  bond: PetBond.optional(), duel: PartnerDuel.optional(),
  equipped: z.string().optional(), report: PracticeReport.optional(),
  lessons: z.array(z.object({ style: z.string(), first: z.string(), learned: z.string().optional(), days: z.number().int(), last: z.string() })).optional(),
  misses: z.array(z.object({ date: z.string(), kind: z.string(), amount: z.number().int(), target: z.number().int() })).optional(),
  revision: z.number().int(), plan: PondPlan.optional(), since: z.string().optional(), skip: z.string().optional(),
  records: z.array(z.object({
    date: z.string(), kind: z.string(), target: z.number().int(), amount: z.number().int(), source: z.string(), short: z.boolean(),
  })),
  outings: z.number().int(), leaf: z.string().optional(), rope: z.string().optional(),
  dock: z.string().optional(), boat: z.string().optional(), deliveries: z.number().int(),
}).openapi("PondState");

export const WorldView = z
  .object({
    pond: PondState.optional(),
    pocket: z.array(z.object({ item: z.string(), count: z.number().int() })),
    placed: z.array(z.object({ id: z.number().int(), item: z.string(), x: z.number(), y: z.number() })),
    plots: z
      .array(z.object({ crop: z.string().nullable(), at: z.number(), seed: z.boolean().optional().openapi({ description: "Picking it brings a seed too (docs/design/46)" }) }))
      .openapi({ description: "The vegetable beds; `at` is the step count (since hatching) when it was planted, moved back by a good night or rain" }),
    digs: z.array(z.object({ spot: z.number().int(), u: z.number(), side: z.number().int(), item: z.string() })).openapi({ description: "Today's undug mounds: `u` along the path (0 bottom … 1 camp), on which side" }),
    walked: z.number().openapi({ description: "Steps since hatching, before today; crops grow with this plus today's" }),
    grown: z.number().openapi({ description: "Growth steps since hatching, before today (past 15,000 a day count half); the world's stage follows" }),
    stageSteps: z.array(z.number()).openapi({ description: "Growth steps each stage opens at (stage 0 is 0)" }),
    growSteps: z.number().int().openapi({ description: "Steps from seed to harvest" }),
    sow: z.string().nullable().optional().openapi({ description: "The crop chosen to plant (world action sow, item carrot / radish / beet); null: any (docs/design/46)" }),
    bitesLeft: z.number().int().openapi({ description: "How many more things it can eat today (snacks and crops share it)" }),
    cups: z
      .object({ n: z.number().int(), max: z.number().int(), at: z.number().nullable().openapi({ description: "When the last one was (ms), today" }) })
      .optional()
      .openapi({ description: "Cups of water drunk with it today (world action drink; docs/design/48 H)" }),
    landmarks: z
      .array(z.object({ id: z.enum(["sunflower", "lantern", "vane"]), price: z.number().int(), built: z.boolean(), litYesterday: z.boolean() }))
      .optional()
      .openapi({ description: "Landmarks (docs/design/39 §3): buy with the world action buy, item landmark-<id>; the body lights them" }),
    spots: z.array(z.object({ spot: z.string(), items: z.array(z.string()), open: z.boolean() })).optional().openapi({ description: "Newer servers only. The four places to set things out for visitors (fire, pond, garden, rock), what's there, and whether the world has grown to it" }),
    beans: z.number().int().optional().openapi({ description: "Heartbeat beans to spend in the shop" }),
    forage: z
      .object({
        every: z.number().int().openapi({ description: "Steps per drop" }),
        max: z.number().int().openapi({ description: "Drops a day at most" }),
        finds: z.array(z.object({ item: z.string(), n: z.number().int() })).openapi({ description: "Today's drops picked up so far, in order; item \"bean\" is n beans" }),
      })
      .optional()
      .openapi({ description: "Newer servers only. Walking drops (docs/design/53): one every `every` steps today, picked up with the world action forage" }),
    hearts: z.array(z.object({ species: z.string(), n: z.number().int() })).optional().openapi({ description: "Hearts from visits per species; three befriend it" }),
    visits: z
      .array(z.object({ species: z.string(), spot: z.string(), hour: z.number(), shiny: z.boolean(), date: z.string(), ate: z.string().nullable(), took: z.string().nullable().optional().openapi({ description: "The keepsake from its home it came for" }), beans: z.number().int(), item: z.string().nullable() }))
      .optional()
      .openapi({ description: "The last settled day's visitors: when, where, what they ate and left" }),
    shop: z.array(z.object({ item: z.string(), price: z.number().int() })).optional(),
    room: z
      .object({
        pieces: z.array(z.object({ id: z.number().int(), item: z.string(), x: z.number(), y: z.number() })).openapi({ description: "What stands in the room: a floor piece's point is the middle of its base, a wall piece's its middle (room pixels, 128 × 176)" }),
        owned: z.array(z.object({ item: z.string(), count: z.number().int() })).openapi({ description: "Furniture bought (account-wide), standing or not" }),
        slots: z.number().int().openapi({ description: "How many pieces the room holds now (it grows with the world)" }),
        catalog: z.array(z.object({ item: z.string(), price: z.number().int(), stage: z.number().int(), w: z.number().int(), h: z.number().int(), wall: z.boolean(), flat: z.boolean(), care: z.enum(["full", "clean", "mood", "find"]).nullable().optional().openapi({ description: "What it does standing in the room (docs/design/28): slows that need's drop, or (find) one more mound a day; null: only looks nice" }) })).openapi({ description: "Every piece for sale, with its size and the world stage it opens at" }),
      })
      .optional()
      .openapi({ description: "Newer servers only. The room inside the tent: buy furniture with beans and put it where you like" }),
    seed: z.string().optional().openapi({ description: "Seeds the visitor draw (this save's id), so the phone's draw during the day is the server's" }),
    weekly: z.number().optional().openapi({ description: "0…1, this week's energy so far: the phone's visitor draw needs it to match the server's" }),
    shinyOdds: z.number().optional().openapi({ description: "One visitor in this many is shiny today (lower during a shiny event)" }),
    needs: z
      .object({
        full: z.number(),
        clean: z.number(),
        mood: z.number(),
        at: z.number().openapi({ description: "ms since the epoch: the values are as of then" }),
        drift: z.object({ full: z.number(), clean: z.number(), mood: z.number() }).openapi({ description: "How much each drops an hour (the room's furniture slows some)" }),
        care: z
          .object({ full: z.array(z.string()), clean: z.array(z.string()), mood: z.array(z.string()), find: z.array(z.string()) })
          .optional()
          .openapi({ description: "The pieces standing that help with each (at most two count): the first three slow that need, find adds a mound a day" }),
      })
      .optional()
      .openapi({ description: "Newer servers only (docs/design/19). Full, clean and happy, 0–100; they only change how it looks" }),
    outing: z
      .object({ kind: z.enum(["work", "study"]), id: z.string(), hours: z.number(), start: z.number(), end: z.number(), lunch: z.string().nullable().optional().openapi({ description: "The food packed for the way" }) })
      .nullable()
      .optional()
      .openapi({ description: "Out working or at class (ms since the epoch)" }),
    back: z
      .object({ kind: z.enum(["work", "study"]), id: z.string(), at: z.number(), beans: z.number().int(), grade: z.enum(["A", "B", "C"]).nullable(), gain: z.number().int(), recalled: z.boolean(), found: z.string().nullable().optional().openapi({ description: "Something it picked up on the way (already in the pocket)" }) })
      .nullable()
      .optional()
      .openapi({ description: "What the last outing brought back" }),
    trip: z
      .object({
        dest: z.string(),
        goal: z.number().int().openapi({ description: "Steps the whole way takes" }),
        walked: z.number().int().openapi({ description: "Road on settled days from the day it left (workout minutes counted). The road so far is max(0, walked + today's live steps − stepsAt)" }),
        stepsAt: z.number().int().openapi({ description: "Today's steps when it left (they were walked before it set off)" }),
        got: z.number().int().openapi({ description: "Stops that have already written home (of 3)" }),
        startedAt: z.number(),
      })
      .nullable()
      .optional()
      .openapi({ description: "The trip it is on (docs/design/25): the steps you walk are its road" }),
    mail: z
      .object({ dest: z.string(), stop: z.number().int(), at: z.number(), beans: z.number().int(), souvenir: z.string().nullable(), egg: z.string().nullable().optional() })
      .nullable()
      .optional()
      .openapi({ description: "The last card it sent from the road; `stop` 3 is the arrival" }),
    trips: z.number().int().optional().openapi({ description: "Trips finished" }),
    rod: z
      .object({ date: z.string(), tier: z.number().int(), reeled: z.boolean(), fish: z.string().nullable(), first: z.boolean() })
      .nullable()
      .optional()
      .openapi({ description: "Last night's line at the pond (board ㊽): `tier` 0…3 from the night's sleep; the fish shows once reeled in" }),
    tank: z.array(z.string()).optional().openapi({ description: "Fish caught, one of each, in the room's tank" }),
    places: z
      .array(z.object({ id: z.string(), goal: z.number().int(), souvenir: z.string(), beans: z.number().int() }))
      .optional()
      .openapi({ description: "Where it can go" }),
    lands: z
      .array(
        z.object({
          id: z.string(),
          open: z.boolean().openapi({ description: "A trip has arrived here: the boat goes any time" }),
          item: z.string().openapi({ description: "The keepsake to pick up here once a day" }),
          gathered: z.boolean().openapi({ description: "Today's is picked up" }),
          residents: z.array(
            z.object({
              species: z.string(),
              name: z.string().nullable().openapi({ description: "Null until met" }),
              hearts: z.number().int(),
              greeted: z.boolean().openapi({ description: "Greeted today (a heart a day)" }),
              captured: z.boolean(),
            }),
          ),
        }),
      )
      .optional()
      .openapi({ description: "The places to walk around in (docs/design/35): trip destinations, opened by arriving" }),
    board: z
      .object({
        jobs: z.array(z.object({ id: z.string(), rate: z.number().int(), open: z.boolean(), needs: z.array(z.object({ course: z.string(), n: z.number().int() })) })),
        courses: z.array(z.object({ id: z.string(), taken: z.number().int() })),
        work: z.array(z.object({ hours: z.number().int(), full: z.number().int(), mood: z.number().int() })).openapi({ description: "The lengths a job can be, and what each costs" }),
        course: z.object({ hours: z.number().int(), full: z.number().int(), mood: z.number().int() }),
        studiedToday: z.boolean(),
        workedToday: z.boolean().openapi({ description: "A shift already set out today (one a day)" }),
        grade: z.enum(["A", "B", "C"]).openapi({ description: "A class today would get this grade (last night's sleep)" }),
        gain: z.object({ A: z.number().int(), B: z.number().int(), C: z.number().int() }),
        moodToGo: z.number().int().openapi({ description: "Kept for older phones: always 0, it never refuses to go" }),
        pick: z
          .object({
            kind: z.enum(["study", "work", "home"]),
            id: z.string().nullable(),
            hours: z.number().int().nullable(),
            why: z.enum(["slept_well", "next_job", "earn", "low", "done"]),
          })
          .nullable()
          .optional()
          .openapi({ description: "Where it would like to go today, and why (docs/design/48): a suggestion, null while it's out" }),
        order: z
          .object({ need: z.number().int(), beans: z.number().int(), done: z.boolean() })
          .nullable()
          .optional()
          .openapi({ description: "The stall (docs/design/46): today's order of crops, any kind, for beans; the world action sell fills it. Null until the garden opens" }),
      })
      .optional()
      .openapi({ description: "The notice board: jobs, classes and what going out costs" }),
  })
  .openapi("WorldView");

export const WorldActionBody = z
  .object({
    action: z.enum(["dig", "place", "pickup", "plant", "harvest", "eat", "set", "unset", "buy", "furnish", "move", "stow", "pet", "bathe", "drink", "go", "recall", "claim", "travel", "mail", "home", "greet", "gather", "reel", "sell", "sow", "forage", "pond"]),
    shiftSteps: z.number().min(0).max(100000).optional(),
    command: z.object({
      revision: z.number().int(), date: z.string().max(10), op: z.string().max(16),
      choice: z.string().max(24).optional(), amount: z.number().int().min(0).max(100000).optional(),
      plan: PondPlan.optional(),
    }).optional(),
    kind: z.enum(["work", "study"]).optional().openapi({ description: "Going out to work or to a class (go)" }),
    job: z.string().max(20).optional().openapi({ description: "The job or the class (go)" }),
    hours: z.number().int().optional().openapi({ description: "How long a job (go)" }),
    lunch: z.string().max(20).nullable().optional().openapi({ description: "A food from the pocket packed for the way (go)" }),
    dest: z.string().max(20).optional().openapi({ description: "Where to (travel), or the place you're in (greet, gather)" }),
    place: z.enum(["fire", "pond", "garden", "rock"]).optional().openapi({ description: "Where to set something out, or take it from (set, unset)" }),
    index: z.number().int().optional().openapi({ description: "Which of the things at `place` (unset)" }),
    spot: z.number().int().optional(),
    item: z.string().max(20).optional().openapi({ description: "The item; the resident's species (greet)" }),
    x: z.number().optional(),
    y: z.number().optional(),
    id: z.number().int().optional(),
    plot: z.number().int().optional(),
    todaySteps: z.number().min(0).optional().openapi({ description: "Steps so far today (plant, harvest, go, recall, claim, travel, mail, forage)" }),
  })
  .openapi("WorldActionBody");

export const AccountInfo = z
  .object({
    userId: z.string(),
    apple: z.boolean().openapi({ description: "Linked to an Apple account (Sign in with Apple): the save survives a new phone" }),
    plus: z.object({ product: z.string(), expires: z.string().nullable() }).nullable().openapi({ description: "Pulseling Plus from a verified App Store subscription, while it lasts" }),
  })
  .openapi("AccountInfo");

export const AppleSignInBody = z.object({ identityToken: z.string().min(10).max(8000) }).openapi("AppleSignInBody");

export const PlusSyncBody = z
  .object({ transactions: z.array(z.string().max(20000)).max(20).openapi({ description: "StoreKit 2 jwsRepresentation of every current entitlement" }) })
  .openapi("PlusSyncBody");

export const AppleNoticeBody = z
  .object({ signedPayload: z.string().max(60000).openapi({ description: "App Store Server Notifications V2: the signed payload, as Apple posts it" }) })
  .openapi("AppleNoticeBody");

export const ApiError = z
  .object({ error: z.object({ code: z.string(), message: z.string() }) })
  .openapi("Error");


const MorningCard = z
  .object({
    date,
    night: z.object({ icon: z.enum(["good", "ok", "short", "none"]), text: z.string() }),
    highlights: z.array(z.string()).openapi({ description: "Up to 2; only the first carries a number" }),
    headline: z.string().openapi({ description: "Watch-sized first highlight" }),
    gain: z.number(),
    levelFrom: z.number().int().optional().openapi({ description: "Level before yesterday's growth" }),
    levelTo: z.number().int().optional().openapi({ description: "Level after it (higher: it levelled up)" }),
    from: z.number().openapi({ description: "Evolution bar before, 0–1" }),
    to: z.number().openapi({ description: "Evolution bar after, 0–1" }),
    surprise: z.object({ kind: z.enum(["capture", "seen", "escaped", "small"]), label: z.string(), text: z.string(), short: z.string(), species: z.string().optional(), move: z.string().optional().openapi({ description: "A move it just learned (stretch, hop, spin, wave, dance)" }) }),
    extras: z.array(z.object({ text: z.string(), good: z.boolean() })),
    wish: z.object({ label: z.string(), text: z.string(), short: z.string() }).optional(),
    expedition: z
      .object({ place: z.string(), placeName: z.string(), item: z.string(), itemName: z.string(), tier: z.number().int(), minutes: z.number().int(), line: z.string() })
      .optional()
      .openapi({ description: "Back from last night's expedition (after a workout): the place, the keepsake (tier 1–3), the pet's line" }),
  })
  .openapi("MorningCard");

const PetDisplay = z
  .object({
    starter: z.enum(["grass", "water", "fire"]),
    types: z.array(z.string()),
    typeNames: z.array(z.string()),
    stage: z.enum(["baby", "juvenile", "adult"]),
    stageName: z.string(),
    adultVariant: z.string().nullable(),
    variantName: z.string().nullable(),
    adultForm: z.string().nullable().openapi({ description: "Which creature the adult grew into (its sheets are pet-<starter>-adult-<form>-…)" }),
    formName: z.string().nullable(),
    rarity: z.enum(["common", "uncommon", "rare", "epic", "legendary"]),
    rarityName: z.string(),
    rarityStars: z.number().int(),
    personality: z.string(),
    personalityName: z.string(),
    shiny: z.boolean(),
    hatchedOn: date,
    activeDays: z.number().int(),
    stats: z.array(z.object({ id: z.string(), name: z.string(), value: z.number().int() })),
    level: z
      .object({ value: z.number().int(), into: z.number().int(), need: z.number().int().openapi({ description: "Growth this level takes; 0 at the top" }) })
      .optional()
      .openapi({ description: "Lv 1–100: total growth read as a level (docs/design/49 §A)" }),
    power: z
      .object({ value: z.number().int(), gain: z.number().int().openapi({ description: "Added this week (Monday on)" }), parts: z.array(z.object({ id: z.string().openapi({ description: "A stat id, evolve or skill" }), n: z.number().int() })) })
      .optional()
      .openapi({ description: "战力: the stats plus skills learned and stars, from health data only (packages/game power.ts)" }),
    evolution: z.object({
      nextStage: z.enum(["juvenile", "adult"]).nullable(),
      nextStageName: z.string().nullable(),
      progress: z.number().openapi({ description: "0–1 toward the next stage" }),
      points: z.number().int().openapi({ description: "Growth points in this stage" }),
      threshold: z.number().int().openapi({ description: "Growth points the next stage needs; 0 when there is none" }),
      rarityProgress: z.number().min(0).max(1).nullable().openapi({ description: "0–1 toward the rarity tier the next evolution could earn; null when none is left" }),
      barFull: z.boolean(),
      ready: z.boolean(),
      daysInStage: z.number().int(),
      minDays: z.number().int(),
      eta: z.object({ days: z.number().int(), by: z.enum(["points", "days"]), avgGain: z.number().int() }).nullable().openapi({ description: "About how many days to the next stage (0 when ready) and what holds it back; null when there is none" }),
      adultEta: z.number().int().nullable().openapi({ description: "About how many days until adult, counting the stage between; null once there" }),
      todayGain: z.number().int().nullable().openapi({ description: "Growth the last settled day gave" }),
      target: z.string().nullable(),
      options: z.array(
        z.object({
          variant: z.string(),
          name: z.string(),
          met: z.boolean(),
          raisesRarity: z.boolean(),
          forms: z.array(z.object({ id: z.string(), name: z.string() })).openapi({ description: "Who it can grow into on this path, the default first" }),
          progress: z.number().min(0).max(1).openapi({ description: "0–1 toward this path's conditions; 1 exactly when met" }),
          feeds: z
            .array(
              z.object({
                key: z.enum(AFFINITY_FEEDS),
                progress: z.number().min(0).max(1).openapi({ description: "0–1 toward this input's guideline" }),
              }),
            )
            .openapi({ description: "The health inputs that drive this path, strongest type first; empty for pure" }),
        }),
      ),
      paths: z
        .array(z.object({ variant: z.string(), name: z.string(), forms: z.array(z.object({ id: z.string(), name: z.string() })) }))
        .openapi({ description: "Every path it may take one day and who it can grow into on each (shown before it can choose)" }),
    }),
  })
  .openapi("PetDisplay");

/** The last boss fight, ready to replay turn by turn: who acted, with what, and both HP bars after each action. */
export const BattleReplay = z
  .object({
    date,
    opponentName: z.string(),
    opponentType: z.string(),
    opponentTypeName: z.string(),
    matchup: z.enum(["petAdvantage", "neutral", "bossAdvantage"]),
    weakness: z.object({ echo: z.string(), bonus: z.number().int().openapi({ description: "Extra damage that fight, in percent, from the weakness gauge" }) }).optional().openapi({ description: "The week's weakness at that fight (docs/design/31)" }),
    won: z.boolean(),
    turns: z.number().int(),
    maxHp: z.array(z.number()).openapi({ description: "[pet, boss]" }),
    log: z.array(
      z.object({
        turn: z.number().int(),
        side: z.enum(["pet", "boss"]),
        skill: z.string(),
        skillName: z.string(),
        kind: z.string(),
        damage: z.number(),
        heal: z.number(),
        dodged: z.boolean(),
        crit: z.boolean(),
        effectiveness: z.number(),
        hp: z.array(z.number()).openapi({ description: "[pet, boss] after this action" }),
      }),
    ),
  })
  .openapi("BattleReplay");

/**
 * What the phone, watch and widgets render. All game text is already sentences in the request's language (?lang= or
 * Accept-Language; see `locale`). Fixed UI words (buttons, titles) are the app's own String Catalog.
 */
export const PetView = z
  .object({
    today: date.openapi({ description: "The next day the server expects data for" }),
    dayNumber: z.number().int(),
    pet: z.record(z.string(), z.unknown()),
    evolution: z.record(z.string(), z.unknown()),
    condition: z.number(),
    card: MorningCard.optional().openapi({ description: "This morning's card; absent before the first day is settled" }),
    display: PetDisplay.openapi({ description: "The pet page, typed and in `locale`" }),
    locale: z.enum(["zh", "zh-Hant", "en", "ja", "ko"]).openapi({ description: "Language of every text field in this view" }),
    line: z.string().nullable().openapi({ description: "Something the pet wants to say first thing" }),
    short: z.string().nullable().openapi({ description: "Watch-sized line" }),
    bossPending: z.object({ date, type: z.string() }).nullable(),
    aura: z.string().nullable().optional().openapi({ description: "Yesterday's strongest echo when it stood out (docs/design/49 §C1): drawn as motes rising round the pet all day" }),
    lastBoss: z.record(z.string(), z.unknown()).nullable(),
    lastBossName: z.string().nullable(),
    bossNames: z.record(z.string(), z.string()).optional().openapi({ description: "Each weekly boss by type: its own name" }),
    wish: z
      .object({ date, kind: z.string(), target: z.number(), label: z.string(), text: z.string(), short: z.string(), kept: z.boolean().optional() })
      .nullable()
      .openapi({ description: "Today's optional wish" }),
    letters: z.array(z.object({ date, text: z.string(), read: z.boolean() })),
    feed: z.array(z.object({ date, text: z.string(), kind: z.string() })),
    chat: z.array(z.object({ from: z.enum(["me", "pet"]), text: z.string() })).openapi({ description: "Today's exchanges" }),
    replies: z.array(z.object({ id: z.string(), label: z.string() })).openapi({ description: "The quick replies, for POST /v1/chat" }),
    memories: z.array(z.object({ date, text: z.string() })),
    dex: z.record(z.string(), z.unknown()),
    growth: z.array(z.object({ date, gain: z.number().int(), worn: z.boolean() })).openapi({ description: "The last 14 settled days, oldest first" }),
    roster: z
      .array(z.object({ id: z.string(), element: z.string(), typeName: z.string(), rarity: z.string(), rarityStars: z.number().int(), name: z.string().nullable(), seen: z.boolean(), captured: z.boolean(), shiny: z.boolean(), seenOn: z.string().nullable(), caughtOn: z.string().nullable(), how: z.enum(["beat", "visit", "greet", "egg"]).nullable().optional().openapi({ description: "How it joined" }), hearts: z.number().int().optional().openapi({ description: "Hearts with it (three befriend)" }), bio: z.string().nullable().openapi({ description: "A line about it, once caught" }), likes: z.object({ items: z.array(z.string()), spot: z.string().nullable(), when: z.string() }).nullable().openapi({ description: "What brings it to the island: things, a place (null: anywhere) and a time of day" }), land: z.string().nullable().optional().openapi({ description: "The place it lives in (met there, not lured home)" }), teaches: z.string().optional().openapi({ description: "The skill it teaches once befriended" }), teachesName: z.string().optional() }))
      .openapi({ description: "Every wild species in dex order; name is null until first seen" }),
    dexNames: z.record(z.string(), z.string()).openapi({ description: "Species id → name" }),
    collection: z.array(z.object({ id: z.string(), name: z.string(), count: z.number().int() })),
    itemBook: z
      .array(z.object({ id: z.string(), name: z.string(), kind: z.string().openapi({ description: "Element, or \"treasure\"" }), count: z.number().int() }))
      .openapi({ description: "Every collectible in book order, count 0 = not found yet (shown as a silhouette)" }),
    battle: BattleReplay.nullable().openapi({ description: "The last boss fight, for the replay" }),
    loadout: z.array(z.string()),
    tactic: z.string(),
    knownSkills: z.array(z.string()).openapi({ description: "Skills it can take into a fight (PUT /v1/loadout)" }),
    skillNames: z.record(z.string(), z.string()).openapi({ description: "Skill id → name, for every known skill" }),
    skillStars: z.record(z.string(), z.number().int()).optional().openapi({ description: "Stars (0–5) of the known skills that can gain them (the eight type skills); others are missing" }),
    ownTypeSkills: z.array(z.string()).openapi({ description: "Known skills of the pet's own type; a loadout needs at least 2" }),
    tacticNames: z.record(z.string(), z.string()).openapi({ description: "aggressive / balanced / cautious → name" }),
    challenge: z
      .object({
        kind: z.string(),
        name: z.string(),
        goal: z.number().int(),
        week: z.array(z.boolean()).openapi({ description: "Monday to Sunday: did that day count" }),
        done: z.boolean(),
        item: z.string().openapi({ description: "The keepsake in this week's chest" }),
        itemName: z.string(),
        today: z.number().int().openapi({ description: "Index of today in week (0 = Monday)" }),
      })
      .nullable()
      .openapi({ description: "This week's challenge: one theme for everyone, four days beating your own usual open a chest" }),
    partner: z
      .object({ starter: z.string(), stage: z.string(), stageName: z.string(), variant: z.string().nullable(), form: z.string().nullable(), shiny: z.boolean(), progress: z.number() })
      .nullable()
      .openapi({ description: "The second companion, growing on the same days (swap to put it out front)" }),
    partnerChoices: z.array(z.string()).openapi({ description: "Starters you can adopt as a second companion now (empty until 30 active days, and after)" }),
    partnerDaysNeeded: z.number().int().openapi({ description: "Active days needed to adopt one" }),
    badges: z
      .array(z.object({ id: z.string(), name: z.string(), have: z.number().int(), need: z.number().int(), progress: z.number(), hidden: z.boolean().optional() }))
      .openapi({ description: "Milestones with progress (earned at progress 1); hidden ones are secret until earned" }),
    title: z.string().nullable().openapi({ description: "The badge worn as a title (id)" }),
    sky: z.enum(["clear", "cloudy", "rain", "snow", "storm"]).nullable().openapi({ description: "This morning's real sky, if the phone sent it" }),
    cheers: z.number().int().openapi({ description: "Cheers from friends, all time" }),
    waves: z.array(z.string()).openapi({ description: "Friends (ids) who waved at this pet today or yesterday, newest first: they visit the hill" }),
    snacks: z.number().int().openapi({ description: "Fruit saved from the watch game" }),
    topper: z.string().nullable().openapi({ description: "What it wears on its head" }),
    festiveTopper: z.string().nullable().openapi({ description: "The running event's festive topper (worn when none is picked)" }),
    toppers: z.array(z.string()).openapi({ description: "Toppers unlocked so far (one per earned badge), in order" }),
    allToppers: z.array(z.string()).openapi({ description: "Every topper, in unlock order" }),
    weeks: z
      .array(z.object({ metric: z.enum(["steps", "sleep", "workouts", "stand"]), thisWeek: z.number(), lastWeek: z.number() }))
      .openapi({ description: "The last 7 settled days against the 7 before: steps/day, sleep minutes/night, workouts, stand hours/day" }),
    saidGoodnight: z.boolean().openapi({ description: "Tonight's goodnight is said (a promise to sleep well)" }),
    rest: z
      .object({ why: z.enum(["sick", "away"]), since: z.string(), days: z.number().int(), maxDays: z.number().int() })
      .nullable()
      .openapi({ description: "Resting (docs/design/39 §5.1): the run and the boss wait; null when not" }),
    restBack: z.boolean().openapi({ description: "It came back from a rest today (the welcome)" }),
    aiOk: z.boolean().nullable().openapi({ description: "The player allowed a third-party AI to write the pet's words; null until asked" }),
    snow: z
      .object({ balls: z.number().int(), stage: z.number().int(), next: z.number().int().nullable() })
      .nullable()
      .openapi({ description: "This winter's snowman (docs/design/39 §6.1): snowballs, stage 0–3, snowballs to the next stage; null outside winter" }),
    lastMonth: z
      .object({
        month: z.string(),
        worn: z.number().int(),
        activeDays: z.number().int(),
        steps: z.number().int(),
        sleep: z.number().int(),
        workoutDays: z.number().int(),
        goalWeeks: z.number().int(),
        weakest: z.enum(["minutes", "strength", "steps", "nights"]).nullable(),
      })
      .nullable()
      .openapi({ description: "Last month's numbers for the month's report (docs/design/40 §1); null with under 7 worn days" }),
    year: z
      .object({
        year: z.string(),
        activeDays: z.number().int(),
        steps: z.number().int(),
        goalWeeks: z.number().int(),
        caught: z.number().int(),
        litDays: z.number().int(),
        bestMonth: z.number().int(),
      })
      .nullable()
      .openapi({ description: "The year's book (§6.2): this year's in December, last year's in January; null otherwise" }),
    usualBedtime: z.number().int().nullable().openapi({ description: "Usual bedtime, minutes from midnight (negative = before), from the last two weeks; null with too few nights" }),
    album: z.array(z.object({ stage: z.string(), variant: z.string().nullable(), form: z.string().nullable().optional(), date })).openapi({ description: "Each form it has had and when, oldest first" }),
    feedsLeft: z.number().int().openapi({ description: "Snacks it can still eat today" }),
    world: WorldView.optional().openapi({ description: "Always sent; optional so apps keep decoding older servers" }),
    playedToday: z.boolean().openapi({ description: "Today's fruit game is done" }),
    bestCatch: z.number().int().openapi({ description: "Most fruit ever caught in one round" }),
    calendar: z
      .array(
        z.object({
          date,
          quality: z.number().int().openapi({ description: "0–100 against its own usual; -1 = watch not worn" }),
          steps: z.number().int().optional().openapi({ description: "That day's steps" }),
          sleep: z.number().int().optional().openapi({ description: "The night's sleep, minutes (none: no data)" }),
          move: z.number().int().optional().openapi({ description: "Workout minutes (cardio, strength, high intensity)" }),
          beans: z.number().int().optional().openapi({ description: "Heartbeat beans the day's living earned" }),
          gain: z.number().int().optional().openapi({ description: "Growth the day earned" }),
        }),
      )
      .openapi({ description: "The last 84 settled days, oldest first (the Data page's calendar)" }),
    prep: z
      .object({
        bonus: z.number().int().openapi({ description: "Extra damage in a fight now, in percent, from how the last worn days went" }),
        max: z.number().int().openapi({ description: "The most that can be (percent)" }),
        counted: z.array(date).openapi({ description: "The days that count (the last few worn ones)" }),
        charges: z
          .object({ rest: z.number().int(), power: z.number().int(), walk: z.number().int() })
          .optional()
          .openapi({ description: "The three charges, 0–100: sleep (a rest held back), workouts (attack), walking (first move)" }),
        heal: z.number().int().optional().openapi({ description: "Max HP it gets back once when low, in percent" }),
        lead: z.number().int().optional().openapi({ description: "Turns it moves first" }),
        weak: z.enum(["rest", "power", "walk"]).optional().openapi({ description: "The charge this week's boss is weak to: it counts half again" }),
        level: z.number().int().optional().openapi({ description: "The weekly boss's level: where an ordinary player would be by its day (docs/design/49 §C3)" }),
      })
      .optional()
      .openapi({ description: "Getting ready for the weekly boss (docs/design/26): what the days before it add to the fight" }),
    steps: z
      .object({
        blocks: z.number().int().openapi({ description: "How far to the next growth step, 0–9 of 10 blocks" }),
        togo: z.number().int().openapi({ description: "Growth still to earn for the next step" }),
        pity: z.boolean().openapi({ description: "The last gift was an item, so the next one is a skill for sure" }),
        opened: z.number().int().openapi({ description: "Steps opened so far" }),
        gifts: z
          .array(
            z.object({
              date,
              kind: z.enum(["skill", "item"]),
              echo: z.string().openapi({ description: "The habit it followed (echo type)" }),
              skill: z.string().optional(),
              skillName: z.string().optional(),
              stars: z.number().int().optional().openapi({ description: "Stars of the skill after this gift (0 = just learned)" }),
              learned: z.boolean().optional().openapi({ description: "A skill it did not know before" }),
              item: z.string().optional(),
              itemName: z.string().optional(),
              beans: z.number().int().optional().openapi({ description: "Beans, when the book already had the item" }),
              options: z
                .array(
                  z.object({
                    skill: z.string(),
                    skillName: z.string(),
                    echo: z.string().openapi({ description: "The habit it follows (echo type)" }),
                    learn: z.boolean().openapi({ description: "Not known yet (learned), else one more star" }),
                    stars: z.number().int().openapi({ description: "Stars it has now (before this gift)" }),
                  }),
                )
                .optional()
                .openapi({ description: "A skill gift still to choose (pick one with POST /v1/gift/pick); present until chosen. The first is taken when the next morning comes unchosen" }),
            }),
          )
          .openapi({ description: "This morning's gifts, oldest first; empty most days" }),
      })
      .openapi({ description: "Growth steps (docs/design/33): every 30 growth opens a gift the next morning" }),
    weakness: z
      .object({
        bossType: z.string().openapi({ description: "The week's boss type" }),
        echo: z.string().openapi({ description: "The habit (echo type) that makes this boss easier" }),
        blocks: z.number().int().openapi({ description: "Gauge, 0–10 blocks" }),
        bonus: z.number().int().openapi({ description: "Extra damage on boss day at the current gauge, in percent" }),
        max: z.number().int().openapi({ description: "The most that can be (percent)" }),
        days: z.array(z.number().int()).openapi({ description: "The last seven days of that habit, 0–100 each (0 = no better than usual), oldest first" }),
      })
      .openapi({ description: "This week's weakness for the weekly boss (docs/design/31): do more of this and the boss is easier" }),
    fitness: z
      .object({
        week: z.object({ minutes: z.number().int(), strengthDays: z.number().int(), stepDays: z.number().int(), nights: z.number().int() }).openapi({ description: "This week's settled days against the guidelines; the phone adds today's" }),
        targets: z.object({ minutes: z.number().int(), strengthDays: z.number().int(), strengthAt: z.number().int(), stepDays: z.number().int(), stepsAt: z.number().int(), nights: z.number().int(), beans: z.number().int() }),
        readiness: z
          .object({
            score: z.number().int(),
            grade: z.enum(["high", "ok", "low"]),
            rest: z.boolean().openapi({ description: "Low enough that resting today earns the workout beans" }),
            parts: z.array(
              z.object({
                key: z.enum(["hrv", "rhr", "sleep", "breath"]),
                value: z.number(),
                usual: z.number(),
                score: z.number().int(),
                band: z.array(z.number()).nullable().openapi({ description: "Your usual range, [25th, 75th percentile] of the month before; null under seven readings" }),
                week: z.array(z.number()).openapi({ description: "The last seven worn nights' readings, oldest first, last night last" }),
              }),
            ),
            date: z.string().openapi({ description: "The night it reads" }),
            deep: z.number().nullable().openapi({ description: "That night's deep share of sleep (0–1), when staged" }),
            rem: z.number().nullable().openapi({ description: "That night's REM share of sleep (0–1), when staged" }),
          })
          .nullable(),
        bedtimeSpread: z.number().int().nullable().openapi({ description: "How far bedtimes wandered over the last seven nights (minutes, standard deviation)" }),
        load: z.object({ unit: z.enum(["trimp", "min"]), week: z.number().int(), usual: z.number().int(), ratio: z.number(), trend: z.enum(["spike", "steady", "dip"]) }).nullable(),
        sleepMix: z.object({ deep: z.number(), rem: z.number() }).nullable().openapi({ description: "Deep and REM shares of sleep, averaged over the last seven staged nights" }),
        vo2: z.array(z.object({ date: z.string(), value: z.number() })).openapi({ description: "VO2max readings over the last 90 days, oldest first" }),
        vo2Best: z.number().nullable().openapi({ description: "The best VO2max so far; beating it by vo2Step earns vo2Beans" }),
        vo2Step: z.number(),
        vo2Beans: z.number().int(),
        workouts: z
          .array(
            z.object({
              date: z.string(),
              activity: z.string(),
              kind: z.enum(["cardio", "strength", "interval", "walk", "other"]),
              minutes: z.number(),
              avgHr: z.number().nullable(),
              trimp: z.number().nullable(),
              recovery: z.number().nullable().openapi({ description: "That day's heart-rate drop a minute after a workout (bpm)" }),
            }),
          )
          .openapi({ description: "Workouts over the last 14 days, newest first" }),
        stimulus: z
          .object({ unit: z.enum(["trimp", "min"]), effective: z.number().int(), enough: z.number().int(), over: z.number().int(), factor: z.number(), estimate: z.boolean(), perMinute: z.number().int() })
          .openapi({ description: "Today's training stimulus lines (docs/design/39 §1.1), in TRIMP or guide minutes × perMinute" }),
        weather: z
          .object({
            level: z.number().int().min(0).max(3),
            signals: z.array(z.object({ id: z.enum(["hr", "hrv", "resp"]), delta: z.number() })),
            date: z.string(),
          })
          .nullable()
          .openapi({ description: "Body weather from last night against your four weeks (§5.2): 0 clear … 3 blanket; null without enough readings" }),
        after: z
          .object({ plaster: z.boolean(), spring: z.boolean() })
          .openapi({ description: "After yesterday's training (§5.3): a plaster after strength, the hot spring after an over day" }),
        grew: z.object({ date: z.string(), level: z.enum(["full", "half"]) }).nullable().openapi({ description: "Last night turned yesterday's training into strength" }),
        form: z
          .object({
            unit: z.enum(["trimp", "min"]),
            need: z.number().int().openapi({ description: "Worn days still needed before the line is drawn" }),
            days: z.array(z.object({ date: z.string(), value: z.number().int(), low: z.number().int(), high: z.number().int(), kind: z.enum(["cardio", "strength", "interval", "walk", "other"]).nullable() })),
          })
          .openapi({ description: "The form line: 7-day average load against the band from the four weeks before (§1.2)" }),
        usualRange: z
          .object({ steps: z.array(z.number().int()).nullable(), sleepMinutes: z.array(z.number().int()).nullable(), moveMinutes: z.array(z.number().int()).nullable() })
          .openapi({ description: "Usual range, [25th, 75th percentile] of the last 28 worn days; null under seven (§1.4)" }),
        streak: z
          .object({
            weeks: z.number().int().openapi({ description: "Weeks in a row with all four rings closed (or saved by a freeze)" }),
            freezes: z.number().int(),
            freezeMax: z.number().int(),
            freezePrice: z.number().int().openapi({ description: "Beans for a freeze (buy it with the world action buy, item freeze)" }),
            days: z.array(z.object({ date: z.string(), lit: z.boolean() })).openapi({ description: "This week's settled days: whether each helped a ring" }),
          })
          .openapi({ description: "Keeping it up (docs/design/39 §2.1)" }),
      })
      .optional()
      .openapi({ description: "Fitness against WHO guidelines and yourself (docs/design/36)" }),
    milestones: z
      .array(z.object({ id: z.string(), n: z.number().int(), date: z.string() }))
      .optional()
      .openapi({ description: "Milestones reached in the last 30 days, oldest first: a balloon on the morning each came (docs/design/39 §2.2)" }),
    beanRules: z
      .object({
        stepsPer: z.number().int(),
        stepsMax: z.number().int(),
        night: z.number().int(),
        workout: z.number().int(),
        workoutAt: z.number().int().openapi({ description: "Workout minutes (cardio + strength) that earn the workout beans" }),
        goodNightAt: z.number().int().openapi({ description: "Minutes of sleep a good night needs for this player (seven hours, less for a short sleeper)" }),
        loadTiers: z.array(z.object({ at: z.number().int(), beans: z.number().int() })).openapi({ description: "Training load (TRIMP) that earns more workout beans; the best of these and the flat rule counts" }),
      })
      .optional()
      .openapi({ description: "How a day turns into beans: a bean per stepsPer steps (up to stepsMax), night for a good night, workout for workoutAt minutes" }),
    usual: z
      .object({
        steps: z.number(),
        standHours: z.number(),
        activeEnergyKcal: z.number(),
        flightsClimbed: z.number(),
        strengthMinutes: z.number(),
        cardioMinutes: z.number(),
        highHrZoneMinutes: z.number(),
        sleepMinutes: z.number(),
        deepSleepRatio: z.number(),
        nightHrvMs: z.number(),
      })
      .optional()
      .openapi({ description: "Its owner's usual day (the personal baseline, per day; weekly totals divided by 7): the watch's today page draws today against it (docs/design/32)" }),
    moves: z.array(z.string()).openapi({ description: "Idle moves it has learned (stretch, hop, spin, wave, dance), in order" }),
    petName: z.string().nullable().openapi({ description: "What its owner calls it (friends see this); null until named" }),
    defence: SparTactic.openapi({ description: "The standing tactic friends meet when they spar with this pet" }),
    chatsLeft: z.number().int(),
    trial: z.enum(["none", "active"]),
    invite: z.enum(["talk", "letter", "evolve"]).nullable().openapi({ description: "Show a soft Plus invitation today (never blocks play)" }),
  })
  .openapi("PetView");

export const DayResponse = z.object({ date, card: PetView.shape.card, view: PetView }).openapi("DayResponse");

const localeText = z.union([z.string().min(1).max(80), z.object({ zh: z.string().min(1).max(80), "zh-Hant": z.string().min(1).max(80).optional(), en: z.string().min(1).max(120).optional(), ja: z.string().min(1).max(120).optional(), ko: z.string().min(1).max(120).optional() })]);

const eventSchema = z.object({
  id: z.string().min(1),
  text: localeText.openapi({ description: "One string (Chinese) or one per language" }),
  start: date,
  end: date,
  effect: z.object({
    encounterChance: z.number().min(0.5).max(3).optional(),
    weather: z.enum(["grass", "water", "fire", "electric", "ground", "fighting", "flying", "shadow"]).optional(),
    shinyBoost: z.number().min(1).max(8).optional().openapi({ description: "Shiny wild monsters this many times as often" }),
    topper: z.string().optional().openapi({ description: "A festive topper pets wear while it runs, unless one is picked" }),
  }),
});

/** A remote config file (apps/server/config/*.json). `engine` overrides only the numbers it names. */
export const ConfigBody = z.object({
  engine: z.record(z.string(), z.unknown()).optional(),
  events: z.array(eventSchema).default([]),
  flags: z
    .record(z.string(), z.object({ variants: z.record(z.string(), z.unknown()), weights: z.record(z.string(), z.number().min(0)).optional() }))
    .default({}),
  /** Copy overrides: language → key → template (keys and params as in packages/game/src/copy). */
  copy: z.object({ zh: z.record(z.string(), z.string()).optional(), "zh-Hant": z.record(z.string(), z.string()).optional(), en: z.record(z.string(), z.string()).optional(), ja: z.record(z.string(), z.string()).optional(), ko: z.record(z.string(), z.string()).optional() }).optional(),
});

export const PublicConfig = z
  .object({
    version: z.string(),
    events: z.array(
      z.object({
        id: z.string(),
        text: z.string(),
        start: date,
        end: date,
        weather: z.string().nullable().openapi({ description: "Wild type that shows up more" }),
        encounterChance: z.number().nullable(),
        shinyBoost: z.number().nullable(),
        topper: z.string().nullable(),
      }),
    ),
    experiments: z.record(z.string(), z.string()).optional().openapi({ description: "With a token: flag → this player's variant" }),
  })
  .openapi("Config");

/** A friend's pet as the friends page shows it, and the history between the two of you. */
export const Friend = z
  .object({
    id: z.string(),
    name: z.string().openapi({ description: "The pet's name, or its stage name if not named" }),
    title: z.string().nullable().openapi({ description: "Their title (a badge's name), if they wear one" }),
    starter: z.string(),
    stage: z.string(),
    variant: z.string().nullable(),
    form: z.string().nullable(),
    types: z.array(z.string()),
    dayNumber: z.number().int(),
    wins: z.number().int().openapi({ description: "Your wins against this friend (either side challenging)" }),
    losses: z.number().int(),
    streak: z.number().int().openapi({ description: "Current run from your side: +3 = you won the last 3, −2 = lost the last 2" }),
    grudge: z.number().int().openapi({ description: "0–3 stacks: your losses to them since your last win (+5% damage each)" }),
    rival: z.boolean().openapi({ description: "Sparred 7 days in a row" }),
    defenceHistory: z.array(SparTactic).openapi({ description: "Their defence tactic in their last spars as defender, newest first (up to 5)" }),
    sparredToday: z.boolean(),
    giftedToday: z.boolean().openapi({ description: "You already sent this friend today's gift" }),
    wavedToday: z.boolean().openapi({ description: "You already waved at this friend today" }),
    bestCatch: z.number().int().openapi({ description: "Their best fruit-game round" }),
    topper: z.string().nullable(),
    togetherSteps: z.number().int().openapi({ description: "Your steps and theirs this week (settled days since Monday), added up" }),
    togetherGoal: z.number().int(),
    weekGrowth: z.number().int().openapi({ description: "Growth their pet gained since Monday" }),
    previousReward: z.boolean().optional(),
    togetherClaimed: z.boolean().openapi({ description: "You took this week's reward for the ring with them" }),
  })
  .openapi("Friend");

/** A wrapped gift from a friend; what's inside shows once it's opened. */
export const Gift = z
  .object({
    id: z.string(),
    fromId: z.string(),
    fromName: z.string(),
    date,
    rare: z.boolean().openapi({ description: "A treasure: the wrapping is gold" }),
  })
  .openapi("Gift");

/** One spar, from the viewer's side: `replay.side` "pet" is always the viewer's pet. */
export const SparSummary = z
  .object({
    id: z.string(),
    date,
    friendId: z.string(),
    friendName: z.string(),
    challenged: z.boolean().openapi({ description: "True if the viewer started it" }),
    won: z.boolean().nullable().openapi({ description: "null for a draw" }),
    attack: SparTactic,
    defence: SparTactic,
    guess: z.enum(["me", "them"]).nullable().openapi({ description: "Who read the other's tactic" }),
    myReaction: z.string().nullable(),
    theirReaction: z.string().nullable(),
    replay: BattleReplay,
  })
  .openapi("SparSummary");

/** Something a friend's pet did lately (evolved, caught a monster, rarer), for a cheer. */
export const FriendNews = z
  .object({
    key: z.string(),
    friendId: z.string(),
    date,
    text: z.string(),
    kind: z.string(),
    cheered: z.boolean(),
  })
  .openapi("FriendNews");

export const FriendsView = z
  .object({
    code: z.string().openapi({ description: "Your friend code" }),
    defence: SparTactic,
    sparsLeft: z.number().int().openapi({ description: "Spars you can still start today" }),
    tacticNames: z.record(z.string(), z.string()).openapi({ description: "assault / ambush / guard → name" }),
    friends: z.array(Friend),
    recent: z.array(SparSummary).openapi({ description: "Spars in the last 3 days, both directions, newest first" }),
    gifts: z.array(Gift).openapi({ description: "Unopened gifts from friends, newest first" }),
    weekGrowth: z.number().int().openapi({ description: "Growth your pet gained since Monday" }),
    news: z.array(FriendNews).openapi({ description: "Friends' big moments in the last 3 days, newest first" }),
  })
  .openapi("FriendsView");

export const GiftOpened = z
  .object({ item: z.string(), itemName: z.string(), rare: z.boolean(), fromName: z.string(), friends: FriendsView })
  .openapi("GiftOpened");

export const SparOutcome = z.object({ spar: SparSummary, friends: FriendsView }).openapi("SparOutcome");

const PetLook = { starter: z.string(), stage: z.string(), variant: z.string().nullable(), form: z.string().nullable() };

/** The squad page: this week's big boss, its HP, your own hits, who's in, and invites waiting for you. */
export const SquadView = z
  .object({
    squad: z
      .object({
        id: z.string(),
        week: date.openapi({ description: "Monday of this week" }),
        bossType: z.string(),
        bossTypeName: z.string(),
        bossSpecies: z.string().openapi({ description: "Wild species drawn as the boss" }),
        bossName: z.string(),
        hp: z.number().int(),
        damage: z.number().int(),
        cleared: z.boolean(),
        claimed: z.boolean().openapi({ description: "You took this week's reward" }),
        mine: z.array(z.number().int()).openapi({ description: "Your hits Monday to Sunday (only yours: nobody is ranked)" }),
        members: z.array(z.object({ id: z.string(), name: z.string(), ...PetLook, topper: z.string().nullable(), me: z.boolean(), inToday: z.boolean() })),
        pending: z.array(z.object({ id: z.string(), name: z.string(), ...PetLook })).openapi({ description: "Invited, not joined yet" }),
      })
      .nullable(),
    invites: z.array(z.object({ squadId: z.string(), fromName: z.string(), ...PetLook })),
  })
  .openapi("SquadView");

// Nullable fields are optional too: the Swift client leaves a nil out rather than sending null.
export const TitleBody = z.object({ id: z.string().nullable().optional() }).openapi("Title");
export const TopperBody = z.object({ id: z.string().nullable().optional() }).openapi("Topper");
export const Beacon = z
  .object({
    week: z.string().openapi({ description: "Monday of this week" }),
    lights: z.number().int().openapi({ description: "Lights everyone added this week" }),
    target: z.number().int().openapi({ description: "Lights to light it this week" }),
    lit: z.boolean(),
    mine: z.number().int().openapi({ description: "Lights this player added this week" }),
  })
  .openapi("Beacon", { description: "The lighthouse everyone lights together (docs/design/39 §6.3)" });

export const AiBody = z.object({ on: z.boolean() }).openapi("AiBody");

export const RestBody = z.object({ why: z.enum(["sick", "away"]).nullable().optional() }).openapi("RestBody");
export const PartnerBody = z.object({ starter: z.enum(["grass", "water", "fire"]) }).openapi("Partner");
export const SkyBody = z.object({ kind: z.enum(["clear", "cloudy", "rain", "snow", "storm"]) }).openapi("Sky");
export const CatchBody = z.object({ caught: z.number().int().min(0).max(100) }).openapi("Catch");
export const SquadInviteBody = z.object({ friendId: z.string() }).openapi("SquadInvite");
export const SquadJoinBody = z.object({ squadId: z.string() }).openapi("SquadJoin");

export const CatchOutcome = z
  .object({ item: z.string().nullable(), itemName: z.string().nullable(), growth: z.number().int(), best: z.boolean(), pet: PetView })
  .openapi("CatchOutcome");

export const FriendIsland = WorldView.pick(friendIslandFields)
  .extend({ name: z.string().openapi({ description: "Whose island (their pet's name)" }) })
  .openapi("FriendIsland");
