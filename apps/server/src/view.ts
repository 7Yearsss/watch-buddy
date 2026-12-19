import {
  bossPrep,
  bossLevel,
  chatsLeft,
  condition,
  currentLoadout,
  dayNumber,
  itemMsg,
  ITEMS,
  badges,
  PARTNER_ACTIVE_DAYS,
  partnerChoices,
  activeConfig,
  CHALLENGE_GOAL,
  CHALLENGE_ITEMS,
  RAID_ITEM,
  feedsLeft,
  digSpots,
  walkedBefore,
  grownBefore,
  STAGE_STEPS,
  GROW_STEPS,
  cropOrder,
  SHOP,
  FURNITURE,
  roomOf,
  roomSlots,
  worldStage,
  FEEDS_PER_DAY,
  eventsOn,
  toppersUnlocked,
  TOPPERS,
  saidGoodnight,
  REST_MAX_DAYS,
  TOGETHER_ITEM,
  challengeKind,
  weekOf,
  PLACES,
  PLACE_ITEMS,
  TREASURE_ITEMS,
  morningCard,
  msg,
  replyLabel,
  skillMsg,
  nextBossType,
  weaknessOn,
  speciesMsg,
  status,
  t,
  trialInvite,
  type GameState,
  type Locale,
  type ReplyId,
  wavesNow,
  WAVE_DAYS,
  COURSE_COST,
  COURSE_GAIN,
  COURSE_HOURS,
  coursesTaken,
  cupsToday,
  FORAGE_EVERY,
  FORAGE_MAX,
  foragedToday,
  CUPS_MAX,
  todayPick,
  todayChoices,
  freshNeeds,
  gradeFor,
  JOBS,
  jobOpen,
  needDrift,
  roomCare,
  FURNITURE_CARE,
  needsAt,
  studiedToday,
  workedToday,
  WORK_HOURS,
  workCost,
  DESTS,
  destOf,
  roadSettled,
  gatheredToday,
  greetedToday,
  LAND_RESIDENTS,
  landItem,
  landOf,
  landOpen,
  LANDS,
  guideStreak,
  LANDMARKS,
  lit as landmarkLit,
  winterOf,
  snowballs,
  snowStage,
  SNOW_STAGES,
  yearBook,
  monthFacts,
  monthOf,
  prevMonth,
  FREEZE_MAX,
  FREEZE_PRICE,
  power,
  bondRewardFor,
  bondRewardMsg,
} from "@pulseling/game";
import { BOND_FIRST, BOND_STEP, bondLevel, bondProgress, formOpensAt, openLooks, pathForms, starCap, adultForm, levelProgress, ADULT_FORMS, computeBaseline, ECHO_TYPES, STEP_GROWTH, TYPE_SKILL, WEAKNESS_BONUS, addDays, getSkill, stageThreshold, knownSkills, petStats, petTypes, RARITIES, ALL_WILD, LIKES, LURE_SPOTS, SPOT_STAGE, weeklyEnergy, weeklyEnergyFraction, prepEffects, PREP, chargeOf, WEAK_CHARGE, usualSleep, dayBeans, BEAN_RULES, goodNightAt, workoutMinutes, GUIDE, GUIDE_BEANS, guideOf, readiness, REST_BELOW, bedtimeSpread, trainingLoad, weekStart, sleepMix, VO2_STEP, VO2_BEANS, stimulusLines, grewFrom, formLine, usualRange, STIM_PER_MIN, evolutionEta, dayCounts, KEEP_DAYS, daysBetween, bodyWeather, afterTraining } from "@pulseling/engine";

const REPLY_IDS: ReplyId[] = ["pet", "cheer", "sleep-early", "move", "tired"];
const STAT_IDS = ["hp", "recovery", "attack", "speed", "defense"] as const;
const TACTICS = ["aggressive", "balanced", "cautious"] as const;

/** The last boss fight as a replay the client can play turn by turn (side "a" in the engine is always the pet). */
function battle(s: GameState, T: (x: Parameters<typeof t>[0]) => string) {
  const b = s.boss;
  if (!b) return null;
  return {
    date: b.date,
    opponentName: T(speciesMsg(b.opponentName)),
    opponentType: b.opponentType as string,
    opponentTypeName: T(msg(`type.${b.opponentType}`)),
    matchup: b.matchup,
    weakness: b.weakness ? { echo: b.weakness.echo as string, bonus: Math.round(WEAKNESS_BONUS * b.weakness.fill * 100) } : undefined,
    won: b.result.winner === "a",
    turns: b.result.turns,
    maxHp: [...b.result.maxHp],
    log: b.result.log.map((e) => ({
      turn: e.turn,
      side: e.actor === "a" ? ("pet" as const) : ("boss" as const),
      skill: e.skill,
      skillName: T(skillMsg(e.skill)),
      kind: e.kind as string,
      damage: e.damage ?? 0,
      heal: e.heal ?? 0,
      dodged: !!e.dodged,
      crit: !!e.crit,
      effectiveness: e.effectiveness ?? 1,
      hp: [...e.hp],
    })),
  };
}

/** The usual day (docs/design/32): what the watch's today page measures today against. */
function usual(s: GameState) {
  const b = computeBaseline(s.history, s.today, activeConfig().engine);
  const nights = s.history.filter((d) => d.worn && d.date >= addDays(s.today, -28) && typeof d.sleepMinutes === "number").map((d) => d.sleepMinutes!);
  const r = (n: number, k = 1) => Math.round(n * k) / k;
  return {
    steps: r(b.daily.steps),
    standHours: r(b.daily.standHours, 10),
    activeEnergyKcal: r(b.daily.activeEnergyKcal),
    flightsClimbed: r(b.daily.flightsClimbed, 10),
    strengthMinutes: r(b.weekly.strengthMinutes / 7, 10),
    cardioMinutes: r(b.weekly.cardioMinutes / 7, 10),
    highHrZoneMinutes: r(b.weekly.highHrZoneMinutes / 7, 10),
    // The same usual night the rules use (engine night.ts), so "more than usual" means one thing everywhere.
    sleepMinutes: r(usualSleep(s.history, s.today) ?? (nights.length ? nights.reduce((a, x) => a + x, 0) / nights.length : 450)),
    deepSleepRatio: r(b.daily.deepSleepRatio, 1000),
    nightHrvMs: r(b.nightHrvMs, 10),
  };
}

/** Against the guidelines and yourself (engine fitness.ts): this week so far (settled days; the phone adds today),
 * this morning's readiness, how regular bedtimes are, and this week's load against the four before. */
function fitnessView(s: GameState) {
  const from = weekStart(s.today);
  const ready = readiness(s.history.filter((d) => d.date < s.today));
  return {
    week: guideOf(s.history.filter((d) => d.date >= from && d.date < s.today), usualSleep(s.history, from)),
    targets: { ...GUIDE, beans: GUIDE_BEANS },
    readiness: ready ? { ...ready, rest: ready.score < REST_BELOW } : null,
    bedtimeSpread: bedtimeSpread(s.history) ?? null,
    load: trainingLoad(s.history, addDays(s.today, -1)) ?? null,
    sleepMix: sleepMix(s.history) ?? null,
    vo2: s.history.filter((d) => d.date >= addDays(s.today, -90) && typeof d.vo2Max === "number").map((d) => ({ date: d.date, value: d.vo2Max! })),
    vo2Best: s.vo2Best ?? null,
    vo2Step: VO2_STEP,
    vo2Beans: VO2_BEANS,
    workouts: s.history
      .filter((d) => d.date >= addDays(s.today, -14))
      .flatMap((d) => (d.workouts ?? []).map((w) => ({ date: d.date, activity: w.activity, kind: w.kind, minutes: w.minutes, avgHr: w.avgHr ?? null, trimp: w.trimp ?? null, recovery: d.hrRecovery ?? null })))
      .reverse(),
    stimulus: { ...stimulusLines(s.history, s.today, ready?.grade), perMinute: STIM_PER_MIN },
    weather: bodyWeather(s.history, s.today),
    after: afterTraining(s.history, s.today, ready?.grade),
    grew: grewFrom(s.history.filter((d) => d.date < s.today), usualSleep(s.history, addDays(s.today, -1))),
    form: (() => {
      const f = formLine(s.history, s.today);
      return { ...f, days: f.days.map((d) => ({ ...d, kind: d.kind ?? null })) };
    })(),
    usualRange: usualRange(s.history, s.today),
    streak: {
      weeks: guideStreak(s),
      keepDays: KEEP_DAYS,
      freezes: s.freezes ?? 0,
      freezeMax: FREEZE_MAX,
      freezePrice: FREEZE_PRICE,
      // This week's settled days and whether each helped a ring; the phone adds today.
      days: s.history.filter((d) => d.date >= from && d.date < s.today).map((d) => ({ date: d.date, lit: dayCounts(d, usualSleep(s.history, from)) })),
    },
  };
}

/** The Data page's calendar: each settled day's score, what was measured and what it earned (beans, growth). */
function calendarView(s: GameState) {
  const byDate = new Map(s.history.map((d) => [d.date, d]));
  return s.results.slice(-84).map((r) => {
    const d = byDate.get(r.date);
    // Same sum as the usual day (cardio + strength), so a day and the usual line read on one footing.
    const move = d ? workoutMinutes(d) : 0;
    return {
      date: r.date,
      quality: r.worn ? Math.round(Math.max(0, Math.min(1, r.quality)) * 100) : -1,
      ...(d?.worn
        ? {
            steps: Math.round(d.steps ?? 0),
            ...(typeof d.sleepMinutes === "number" ? { sleep: Math.round(d.sleepMinutes) } : {}),
            move: Math.round(move),
            beans: dayBeans(d, usualSleep(s.history, r.date)),
            gain: Math.round(r.gain),
          }
        : {}),
    };
  });
}

/** Yesterday's strongest echo, if it stood out (docs/design/49 §C1): the pet carries it all day. */
export const AURA_AT = 0.3;
function auraOf(s: GameState): string | null {
  const r = s.results.at(-1);
  if (!r?.worn) return null;
  const top = Object.entries(r.echoes).sort((a, b) => b[1] - a[1])[0];
  return top && top[1] >= AURA_AT ? top[0] : null;
}

/** Getting ready for the boss (board ㊿): three charges from the last worn days and what each gives on the day. */
function prepView(s: GameState) {
  const date = s.bossPending?.date ?? s.today;
  const c = bossPrep(s, date);
  const type = s.bossPending?.type ?? nextBossType(s);
  const weak = chargeOf(weaknessOn(s, type, date).echo);
  const fx = prepEffects(c, weak);
  const pct = (v: number) => Math.round(v * 100);
  return {
    bonus: pct(fx.damage - 1),
    max: pct(PREP.damage * (weak === "power" ? WEAK_CHARGE : 1)),
    counted: s.results.filter((r) => r.worn && r.date < date).slice(-PREP.days).map((r) => r.date),
    charges: { rest: pct(c.rest), power: pct(c.power), walk: pct(c.walk) },
    heal: pct(fx.heal),
    lead: fx.lead,
    weak,
    level: bossLevel(s, date),
  };
}

/** This week's weakness (docs/design/31) for the weekly boss: the habit, the gauge and what it adds on boss day. */
function weakness(s: GameState) {
  const type = s.bossPending?.type ?? nextBossType(s);
  const date = s.bossPending?.date ?? s.today;
  const w = weaknessOn(s, type, date);
  // The weakness is a charge now (prep.ts): its gauge is that charge's, and it counts half again.
  const fill = bossPrep(s, date)[chargeOf(w.echo)];
  return {
    bossType: type as string,
    echo: w.echo as string,
    blocks: Math.round(fill * 10),
    bonus: Math.round((WEAK_CHARGE - 1) * 100),
    max: Math.round((WEAK_CHARGE - 1) * 100),
    days: w.days.map((d) => Math.round(d * 100)),
  };
}

/** Growth steps (docs/design/33): how far to the next gift, and this morning's gifts with their names. */
function steps(s: GameState, T: (x: Parameters<typeof t>[0]) => string) {
  const into = Math.max(0, s.pet.totalGrowth) % STEP_GROWTH;
  return {
    blocks: Math.floor((into / STEP_GROWTH) * 10),
    togo: Math.ceil(STEP_GROWTH - into),
    pity: s.steps.pity,
    opened: s.steps.done,
    gifts: s.gifts.map((g) => ({
      date: g.date,
      kind: g.kind,
      echo: g.echo as string,
      skill: g.skill as string | undefined,
      skillName: g.skill ? T(skillMsg(g.skill)) : undefined,
      stars: g.stars,
      learned: g.learned,
      item: g.item,
      itemName: g.item ? T(itemMsg(g.item)) : undefined,
      beans: g.beans,
      options: g.options?.map((o) => ({
        skill: o.skill as string,
        skillName: T(skillMsg(o.skill)),
        echo: o.echo as string,
        learn: o.learn,
        stars: s.pet.skillStars?.[o.skill] ?? 0,
      })),
    })),
  };
}

/** About how many days until adult: the eta to the next stage, plus (for a baby) the juvenile stage at the same pace. */
function adultEta(st: ReturnType<typeof status>, s: GameState): number | null {
  const fallback = activeConfig().engine.growth.base + activeConfig().engine.growth.bonus * 0.5;
  const eta = evolutionEta(st, s.results.filter((r) => r.worn).slice(-7).map((r) => r.gain), fallback);
  if (!eta) return null;
  if (st.nextStage === "adult") return eta.days;
  const a = activeConfig().engine.evolution.adult;
  return eta.days + Math.max(Math.ceil(a.threshold / Math.max(1, eta.avgGain)), a.minDays);
}

/**
 * Bond after it grows up (docs/design/55), null before: the level reached, the bar to the next one, what the next one
 * gives and about when (from the last seven worn days, like evolutionEta), and the path's looks in the order they open.
 * A level already earned but not yet reached (one a morning) shows as a full bar due tomorrow.
 */
function bondView(s: GameState, T: (x: Parameters<typeof t>[0]) => string) {
  const b = s.bond;
  if (!b || s.pet.stage !== "adult") return null;
  const since = s.pet.totalGrowth - b.from;
  const owed = bondLevel(since) > b.seen;
  const p = bondProgress(since);
  const need = owed ? (b.seen === 0 ? BOND_FIRST : BOND_STEP) : p.need;
  const into = owed ? need : p.into;
  const gains = s.results.filter((r) => r.worn).slice(-7).map((r) => r.gain);
  const avg = gains.length ? gains.reduce((a, g) => a + g, 0) / gains.length : 0;
  const etaDays = owed ? 1 : avg > 0 ? Math.max(1, Math.ceil((need - into) / avg)) : null;
  const next = bondRewardFor(s, b.seen + 1);
  const worn = adultForm(s.pet);
  return {
    level: b.seen,
    into: Math.round(into),
    need,
    next: { kind: next.kind, n: next.n, name: T(bondRewardMsg(next)) },
    etaDays,
    forms: pathForms(s.pet.adultVariant ?? "pure", b.look).map((id, i) => ({ id, name: T(msg(`form.${id}`)), open: i < openLooks(b.seen), at: formOpensAt(i), worn: id === worn })),
  };
}

/** Everything the pet page shows, typed and already in `locale` (the raw `pet` and `evolution` stay for debugging). */
function display(s: GameState, T: (x: Parameters<typeof t>[0]) => string) {
  const p = s.pet;
  const st = status(s);
  const stats = petStats(p);
  const types = petTypes(p);
  return {
    starter: p.starter,
    types: types as string[],
    typeNames: types.map((x) => T(msg(`type.${x}`))),
    stage: p.stage,
    stageName: T(msg(`stage.${p.stage}`)),
    adultVariant: p.adultVariant ?? null,
    variantName: p.adultVariant ? T(msg(`variant.${p.adultVariant}`)) : null,
    adultForm: adultForm(p),
    formName: adultForm(p) ? T(msg(`form.${adultForm(p)}`)) : null,
    rarity: p.rarity,
    rarityName: T(msg(`rarity.${p.rarity}`)),
    rarityStars: RARITIES.indexOf(p.rarity) + 1,
    personality: p.personality,
    personalityName: T(msg(`personality.${p.personality}`)),
    shiny: p.shiny,
    hatchedOn: p.hatchedOn,
    activeDays: p.activeDays,
    stats: STAT_IDS.map((id) => ({ id, name: T(msg(`stat.${id}`)), value: Math.round(stats[id]) })),
    level: (({ level, into, need }) => ({ value: level, into, need }))(levelProgress(p.totalGrowth)),
    bond: bondView(s, T),
    power: power(s),
    evolution: {
      nextStage: st.nextStage,
      nextStageName: st.nextStage ? T(msg(`stage.${st.nextStage}`)) : null,
      progress: st.threshold ? Math.min(1, st.progress / st.threshold) : 1,
      points: Math.round(st.progress),
      threshold: Math.round(st.threshold),
      rarityProgress: st.rarityProgress,
      barFull: st.barFull,
      ready: st.ready,
      daysInStage: st.daysInStage,
      minDays: st.minDays,
      eta: evolutionEta(st, s.results.filter((r) => r.worn).slice(-7).map((r) => r.gain), activeConfig().engine.growth.base + activeConfig().engine.growth.bonus * 0.5),
      adultEta: adultEta(st, s),
      todayGain: s.results.length ? Math.round(s.results[s.results.length - 1]!.gain) : null,
      target: p.target ?? null,
      options: st.options.map((o) => ({ variant: o.variant, name: T(msg(`variant.${o.variant}`)), met: o.met, raisesRarity: o.earnsRarityUpgrade, forms: ADULT_FORMS[o.variant].map((id) => ({ id, name: T(msg(`form.${id}`)) })), progress: o.progress, feeds: o.feeds })),
      // Every path it could take one day, shown from the egg on so you can see what it may grow into.
      paths: (["pure", "flying", "fighting", "ground", "dragon"] as const).map((v) => ({ variant: v, name: T(msg(`variant.${v}`)), forms: ADULT_FORMS[v].map((id) => ({ id, name: T(msg(`form.${id}`)) })) })),
    },
  };
}

/**
 * The slice of GameState a client shows, with every stored copy key rendered as text in `locale`. Raw health history
 * stays out (it has its own endpoint, GET /v1/data). Call inside rules() so remote copy overrides apply.
 */
export function petView(s: GameState, locale: Locale = "zh") {
  const st = status(s);
  const T = (x: Parameters<typeof t>[0]) => t(x, locale);
  const wish = s.wishes[0]?.date === s.today ? s.wishes[0] : null;
  return {
    today: s.today,
    dayNumber: dayNumber(s),
    locale,
    pet: s.pet as unknown as Record<string, unknown>,
    evolution: st as unknown as Record<string, unknown>,
    condition: condition(s),
    card: morningCard(s, st.progress, st.threshold, locale) ?? undefined,
    display: display(s, T),
    line: s.pendingLine ? T(s.pendingLine) : null,
    short: s.pendingShort ? T(s.pendingShort) : null,
    bossPending: s.bossPending,
    aura: auraOf(s),
    lastBoss: s.boss as unknown as Record<string, unknown> | null,
    lastBossName: s.boss ? T(speciesMsg(s.boss.opponentName)) : null,
    bossNames: Object.fromEntries((["grass", "water", "fire", "shadow", "ground", "flying", "fighting", "electric"] as const).map((t) => [t, T(speciesMsg(`boss-${t}`))])),
    wish: wish ? { date: wish.date, kind: wish.kind, target: wish.target, label: T(msg(`wish.${wish.kind}`)), text: T(wish.text), short: T(wish.short), kept: wish.kept } : null,
    letters: s.letters.map((l) => ({ date: l.date, text: T(l.text), read: l.read })),
    feed: s.feed.slice(0, 30).map((f) => ({ date: f.date, text: T(f.text), kind: f.kind })),
    chat: s.chat.log.filter((l) => l.date === s.today).map((l) => ({ from: l.from, text: T(l.text) })),
    replies: REPLY_IDS.map((id) => ({ id, label: T(replyLabel(id)) })),
    memories: s.memories.map((m) => ({ date: m.date, text: T(m.text) })),
    dex: s.dex as Record<string, unknown>,
    growth: s.results.slice(-14).map((r) => ({ date: r.date, gain: Math.round(r.gain), worn: r.worn })),
    roster: ALL_WILD.map((sp) => {
      const e = s.dex[sp.id];
      return { id: sp.id, element: sp.type as string, typeName: T(msg(`type.${sp.type}`)), rarity: sp.rarity, rarityStars: RARITIES.indexOf(sp.rarity) + 1, name: e ? T(speciesMsg(sp.id)) : null, seen: !!e, captured: !!e?.captured, shiny: !!e?.shiny, seenOn: e?.seen ?? null, caughtOn: e?.captured ?? null, how: e?.how ?? null, hearts: s.world.hearts[sp.id] ?? 0, likes: LIKES[sp.id] ?? null, land: landOf(sp.id) ?? null, teaches: sp.teaches as string, teachesName: T(skillMsg(sp.teaches)), bio: e?.captured ? T(msg(`bio.${sp.id}`)) : null };
    }),
    dexNames: Object.fromEntries(Object.keys(s.dex).map((id) => [id, T(speciesMsg(id))])),
    collection: Object.entries(s.collection).map(([id, count]) => ({ id, name: T(itemMsg(id)), count })),
    itemBook: [
      ...Object.entries(ITEMS).flatMap(([kind, ids]) => ids.map((id) => ({ id, kind }))),
      ...PLACES.flatMap((place) => PLACE_ITEMS[place].map((id) => ({ id, kind: place }))),
      ...TREASURE_ITEMS.map((id) => ({ id, kind: "treasure" })),
      ...Object.values(CHALLENGE_ITEMS).map((id) => ({ id, kind: "challenge" })),
      ...[RAID_ITEM, TOGETHER_ITEM].map((id) => ({ id, kind: "friends" })),
    ].map(({ id, kind }) => ({ id, name: T(itemMsg(id)), kind, count: s.collection[id] ?? 0 })),
    battle: battle(s, T),
    loadout: currentLoadout(s) as string[],
    tactic: s.tactic as string,
    knownSkills: knownSkills(s.pet, s.learned) as string[],
    skillNames: Object.fromEntries(knownSkills(s.pet, s.learned).map((id) => [id, T(skillMsg(id))])),
    starCap: starCap(s.bond?.seen ?? 0),
    skillStars: Object.fromEntries(knownSkills(s.pet, s.learned).filter((id) => (ECHO_TYPES.map((t) => TYPE_SKILL[t]) as string[]).includes(id)).map((id) => [id, s.pet.skillStars?.[id] ?? 0])),
    ownTypeSkills: knownSkills(s.pet, s.learned).filter((id) => { const t = getSkill(id).type; return t !== null && (petTypes(s.pet) as string[]).includes(t); }) as string[],
    tacticNames: Object.fromEntries(TACTICS.map((x) => [x, T(msg(`tactic.${x}`))])),
    challenge: (() => {
      const week = weekOf(s.today);
      const c = s.challenge?.week === week ? s.challenge : { week, kind: challengeKind(week), days: [] as string[], done: false };
      const item = CHALLENGE_ITEMS[c.kind as keyof typeof CHALLENGE_ITEMS];
      return {
        kind: c.kind,
        name: T(msg(`challenge.${c.kind}`)),
        goal: CHALLENGE_GOAL,
        week: [0, 1, 2, 3, 4, 5, 6].map((i) => c.days.includes(addDays(week, i))),
        done: c.done,
        item,
        itemName: T(itemMsg(item)),
        today: Math.max(0, Math.min(6, Math.round((Date.parse(s.today) - Date.parse(week)) / 86400000))),
      };
    })(),
    partner: s.partner
      ? {
          starter: s.partner.starter as string,
          stage: s.partner.stage as string,
          stageName: T(msg(`stage.${s.partner.stage}`)),
          variant: s.partner.adultVariant ?? null,
          form: adultForm(s.partner),
          shiny: s.partner.shiny,
          progress: (() => {
            const th = stageThreshold(s.partner!.stage, activeConfig().engine);
            return th ? Math.min(1, s.partner!.progress / th.threshold) : 1;
          })(),
        }
      : null,
    partnerChoices: partnerChoices(s) as string[],
    partnerDaysNeeded: PARTNER_ACTIVE_DAYS,
    // Secret badges travel without their name or progress until they're earned.
    badges: badges(s).map((b, i) => (b.hidden && b.progress < 1 ? { id: `secret-${i}`, name: "", have: 0, need: 1, progress: 0, hidden: true } : { ...b, name: T(msg(`badge.${b.id}`)) })),
    title: s.title,
    sky: s.sky && s.sky.date === s.today ? s.sky.kind : null,
    cheers: s.cheers ?? 0,
    waves: wavesNow(s, addDays(s.today, -(WAVE_DAYS - 1))).map((w) => w.from),
    snacks: s.snacks ?? 0,
    topper: s.topper ?? null,
    festiveTopper: eventsOn(s.today).find((e) => e.effect.topper)?.effect.topper ?? null,
    toppers: toppersUnlocked(s),
    allToppers: TOPPERS,
    weeks: weeks(s.history),
    usualBedtime: usualBedtime(s.history),
    saidGoodnight: saidGoodnight(s),
    rest: s.rest ? { why: s.rest.why, since: s.rest.since, days: daysBetween(s.rest.since, s.today) + 1, maxDays: REST_MAX_DAYS } : null,
    restBack: s.restBack === s.today,
    aiOk: s.aiOk ?? null,
    snow: winterOf(s.today) ? (() => {
      const balls = snowballs(s), stage = snowStage(balls);
      return { balls, stage, next: stage < SNOW_STAGES.length ? SNOW_STAGES[stage].at - balls : null };
    })() : null,
    year: yearBook(s),
    lastMonth: monthFacts(s, prevMonth(monthOf(s.today))),
    album: s.album ?? [],
    feedsLeft: feedsLeft(s),
    world: {
      pocket: Object.entries(s.world.pocket).map(([item, count]) => ({ item, count })),
      placed: s.world.placed,
      plots: s.world.plots.map((p) => ({ crop: p?.crop ?? null, at: p?.at ?? 0, seed: !!p?.seed })),
      digs: digSpots(s).filter((d) => !d.dug).map((d) => ({ spot: d.i, u: d.u, side: d.side, item: d.item })),
      walked: walkedBefore(s),
      grown: grownBefore(s),
      stageSteps: STAGE_STEPS,
      growSteps: GROW_STEPS,
      sow: s.world.sow ?? null,
      bitesLeft: Math.max(0, FEEDS_PER_DAY - (s.fed?.date === s.today ? s.fed.n : 0)),
      cups: { n: cupsToday(s), max: CUPS_MAX, at: s.world.drank?.date === s.today ? s.world.drank.at : null },
      forage: { every: FORAGE_EVERY, max: FORAGE_MAX, finds: foragedToday(s) },
      spots: LURE_SPOTS.map((spot) => ({ spot, items: s.world.spots[spot] ?? [], open: worldStage(s) >= SPOT_STAGE[spot] })),
      beans: s.world.beans,
      hearts: Object.entries(s.world.hearts).map(([species, n]) => ({ species, n })),
      visits: s.world.visits.list.map((v) => ({ ...v, date: s.world.visits.date, ate: v.ate ?? null, took: v.took ?? null, beans: v.gift && "beans" in v.gift ? v.gift.beans : 0, item: v.gift && "item" in v.gift ? v.gift.item : null, gift: undefined })),
      shop: SHOP,
      landmarks: LANDMARKS.map((l) => {
        const y = s.history.filter((d) => d.date < s.today).at(-1);
        return { id: l.id, price: l.price, built: (s.world.landmarks ?? []).includes(l.id), litYesterday: y ? landmarkLit(l.id, y) : false };
      }),
      room: (() => {
        const r = roomOf(s.world);
        return {
          pieces: r.room,
          owned: Object.entries(r.furniture).map(([item, count]) => ({ item, count })),
          slots: roomSlots(worldStage(s)),
          catalog: FURNITURE.map((f) => ({ item: f.id, price: f.price, stage: f.stage, w: f.w, h: f.h, wall: !!f.wall, flat: !!f.flat, care: FURNITURE_CARE[f.id] ?? null })),
        };
      })(),
      seed: s.userId,
      weekly: weeklyEnergyFraction(weeklyEnergy(s.results, s.today), activeConfig().engine),
      shinyOdds: Math.max(4, activeConfig().engine.encounter.shinyOdds / eventsOn(s.today).reduce((m, e) => m * Math.max(1, e.effect.shinyBoost ?? 1), 1)),
      ...board(s, T),
    },
    playedToday: s.played === s.today,
    bestCatch: s.bestCatch ?? 0,
    moves: s.moves as string[],
    prep: prepView(s),
    calendar: calendarView(s),
    weakness: weakness(s),
    usual: usual(s),
    fitness: fitnessView(s),
    milestones: (s.milestones ?? []).filter((m) => m.date && m.date >= addDays(s.today, -30)),
    beanRules: { ...BEAN_RULES, loadTiers: [...BEAN_RULES.loadTiers], goodNightAt: goodNightAt(usualSleep(s.history, s.today)) },
    steps: steps(s, T),
    petName: s.petName,
    defence: s.defence,
    chatsLeft: chatsLeft(s),
    trial: s.trial,
    invite: trialInvite(s),
  };
}

export type PetView = ReturnType<typeof petView>;

/** A friend's island as a guest sees it (docs/design/14): built, planted, grown. Nothing of their health. */
export function islandView(s: GameState, name: string) {
  return {
    name,
    placed: s.world.placed,
    plots: s.world.plots.map((p) => ({ crop: p?.crop ?? null, at: p?.at ?? 0, seed: !!p?.seed })),
    walked: walkedBefore(s),
    grown: grownBefore(s),
    stageSteps: STAGE_STEPS,
    growSteps: GROW_STEPS,
    spots: LURE_SPOTS.map((spot) => ({ spot, items: s.world.spots[spot] ?? [], open: worldStage(s) >= SPOT_STAGE[spot] })),
  };
}

/** The middle bedtime of the last 14 worn nights that have one (at least 4), for the bedtime nudge. */
function usualBedtime(history: { worn: boolean; bedtimeMinutes?: number }[]): number | null {
  const beds = history.slice(-14).filter((d) => d.worn && typeof d.bedtimeMinutes === "number").map((d) => d.bedtimeMinutes!).sort((a, b) => a - b);
  return beds.length >= 4 ? Math.round(beds[Math.floor(beds.length / 2)]!) : null;
}

/** The last 7 settled days against the 7 before them, for the data page (worn days only; averages per worn day). */
export function weeks(history: { worn: boolean; steps?: number; sleepMinutes?: number; standHours?: number; cardioMinutes?: number; strengthMinutes?: number; highIntensityMinutes?: number }[]) {
  const a = history.slice(-7).filter((d) => d.worn);
  const b = history.slice(-14, -7).filter((d) => d.worn);
  const avg = (days: typeof a, f: (d: (typeof a)[number]) => number | undefined) => {
    const v = days.map(f).filter((n): n is number => typeof n === "number");
    return v.length ? Math.round(v.reduce((x, y) => x + y, 0) / v.length) : 0;
  };
  const workouts = (days: typeof a) => days.filter((d) => (d.cardioMinutes ?? 0) + (d.strengthMinutes ?? 0) + (d.highIntensityMinutes ?? 0) >= 20).length;
  return [
    { metric: "steps" as const, thisWeek: avg(a, (d) => d.steps), lastWeek: avg(b, (d) => d.steps) },
    { metric: "sleep" as const, thisWeek: avg(a, (d) => d.sleepMinutes), lastWeek: avg(b, (d) => d.sleepMinutes) },
    { metric: "workouts" as const, thisWeek: workouts(a), lastWeek: workouts(b) },
    { metric: "stand" as const, thisWeek: avg(a, (d) => d.standHours), lastWeek: avg(b, (d) => d.standHours) },
  ];
}

/** The needs as of now, the outing, and the notice board (docs/design/19). */
function board(s: GameState, T: (x: Parameters<typeof t>[0]) => string) {
  const now = Date.now();
  const drift = needDrift(s);
  const n = needsAt(s.world.needs ?? freshNeeds(now), now, drift);
  const care = roomCare(roomOf(s.world).room);
  const taken = coursesTaken(s);
  const o = s.world.outing;
  return {
    needs: { full: Math.round(n.full), clean: Math.round(n.clean), mood: Math.round(n.mood), at: now, drift, care },
    outing: o ? { kind: o.kind, id: o.id, hours: o.hours, start: o.start, end: o.end, lunch: o.lunch ?? null } : null,
    back: s.world.back ?? null,
    trip: s.world.trip ? { dest: s.world.trip.dest, goal: destOf(s.world.trip.dest)?.goal ?? 0, walked: roadSettled(s, s.world.trip), stepsAt: s.world.trip.stepsAt, got: s.world.trip.got, startedAt: s.world.trip.startedAt } : null,
    mail: s.world.mail ?? null,
    rod: s.world.rod ? { date: s.world.rod.date, tier: s.world.rod.tier, reeled: !!s.world.rod.reeled, fish: s.world.rod.reeled ? s.world.rod.fish : null, first: !!s.world.rod.first } : null,
    tank: s.world.tank ?? [],
    trips: s.world.trips ?? 0,
    places: DESTS.map((d) => ({ id: d.id, goal: d.goal, souvenir: d.souvenir, beans: d.beans })),
    lands: LANDS.map((l) => ({
      id: l,
      open: landOpen(s, l),
      item: landItem(l),
      gathered: gatheredToday(s, l),
      residents: LAND_RESIDENTS[l].map((sp) => ({
        species: sp,
        name: s.dex[sp] ? T(speciesMsg(sp)) : null,
        hearts: s.world.hearts[sp] ?? 0,
        greeted: greetedToday(s, sp),
        captured: !!s.dex[sp]?.captured,
      })),
    })),
    board: {
      jobs: JOBS.map((j) => ({ id: j.id, rate: j.rate, open: jobOpen(s, j.id), needs: Object.entries(j.needs).map(([course, k]) => ({ course, n: k! })) })),
      courses: Object.entries(taken).map(([id, k]) => ({ id, taken: k })),
      work: WORK_HOURS.map((hours) => ({ hours, ...workCost(hours) })),
      course: { hours: COURSE_HOURS, ...COURSE_COST },
      studiedToday: studiedToday(s),
      workedToday: workedToday(s),
      grade: gradeFor(s),
      gain: { ...COURSE_GAIN },
      moodToGo: 0,
      pick: todayPick(s, now),
      choices: todayChoices(s, now),
      order: cropOrder(s),
    },
  };
}
