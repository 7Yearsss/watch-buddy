import { describe, expect, it } from "vitest";
import {
  addDays,
  adultForm,
  ADULT_FORMS,
  conditionMultiplier,
  dayGrowth,
  defaultConfig as cfg,
  evolutionStatus,
  evolve,
  hatch,
  lifestyleAffinity,
  processDay,
  type DailyHealth,
  type PetState,
} from "../src";
import { lifter, runner, series, START } from "./helpers";

function simulate(days: DailyHealth[], fromIndex: number, pet: PetState, stopWhen?: (p: PetState, day: string) => boolean) {
  let p = pet;
  for (let i = fromIndex; i < days.length; i++) {
    const day = days[i]!;
    p = processDay(p, day, days.slice(0, i), { active: true }, cfg).pet;
    const status = evolutionStatus(p, days.slice(0, i + 1), day.date, cfg);
    if (status.auto) p = evolve(p, status, status.auto, day.date);
    // The player picks the target path as soon as it is open (a juvenile never grows up on its own).
    else if (status.ready && p.target && status.options.find((o) => o.variant === p.target)?.met) p = evolve(p, status, p.target, day.date);
    if (stopWhen?.(p, day.date)) return { pet: p, day: day.date };
  }
  return { pet: p, day: days[days.length - 1]!.date };
}

describe("growth", () => {
  it("earns the base plus an ordinary night for having data, and at most double", () => {
    const ordinary = cfg.growth.base + (cfg.growth.bonus * cfg.growth.ordinaryNightEcho) / cfg.growth.topEchoes;
    expect(dayGrowth({}, cfg).gain).toBeCloseTo(ordinary);
    expect(dayGrowth({ grass: 1, flying: 0.5 }, cfg).gain).toBeCloseTo(cfg.growth.base + (cfg.growth.bonus * 2) / 3);
    expect(dayGrowth({ grass: 1, flying: 1, water: 1, fire: 0.2 }, cfg).gain).toBe(20);
  });

  it("treats a night without sleep data as an ordinary night, and wearing the watch to bed never hurts", () => {
    const day = { grass: 0.4, flying: 0.6 };
    const offAtNight = dayGrowth(day, cfg);
    const poorNight = dayGrowth({ ...day, water: -1 }, cfg);
    const goodNight = dayGrowth({ ...day, water: 1 }, cfg);
    expect(poorNight.gain).toBeCloseTo(offAtNight.gain);
    expect(poorNight.quality).toBeCloseTo(offAtNight.quality);
    expect(poorNight.statGains.recovery).toBeCloseTo(offAtNight.statGains.recovery);
    expect(goodNight.gain).toBeGreaterThan(offAtNight.gain);
    expect(goodNight.quality).toBeGreaterThan(offAtNight.quality);
  });

  it("never drops condition below 1", () => {
    expect(conditionMultiplier([], cfg)).toBe(1);
    expect(conditionMultiplier([0, 0, 0], cfg)).toBe(1);
    expect(conditionMultiplier([1, 1, 1], cfg)).toBeCloseTo(1 + cfg.condition.max);
  });

  it("gives nothing on unworn days or while hibernating", () => {
    const history = series(30);
    const { pet } = hatch({ id: "p", starter: "fire", date: addDays(START, 28), history }, cfg);
    const today = history[28]!;
    expect(processDay(pet, { ...today, worn: false }, history.slice(0, 28), { active: true }, cfg).result.gain).toBe(0);
    expect(processDay(pet, today, history.slice(0, 28), { active: false }, cfg).result.gain).toBe(0);
  });
});

describe("hatch", () => {
  it("is deterministic for the same seed and reports the history", () => {
    const history = series(28, runner);
    const a = hatch({ id: "abc", starter: "water", date: addDays(START, 28), history }, cfg);
    const b = hatch({ id: "abc", starter: "water", date: addDays(START, 28), history }, cfg);
    expect(a.pet).toEqual(b.pet);
    expect(a.facts.historyDays).toBe(28);
    expect(a.facts.weeklyCardioMinutes).toBeCloseTo(135);
  });

  it("works with no history", () => {
    const { facts } = hatch({ id: "new", starter: "grass", date: START, history: [] }, cfg);
    expect(facts.historyDays).toBe(0);
    expect(facts.topLifestyle).toBeNull();
  });
});

describe("lifestyle affinity", () => {
  it("recognises a habitual runner and lifter against absolute guidelines", () => {
    expect(lifestyleAffinity(series(21, runner), cfg).flying).toBeGreaterThan(0.6);
    expect(lifestyleAffinity(series(21, lifter), cfg).fighting).toBeGreaterThan(0.6);
    expect(lifestyleAffinity(series(21), cfg).fighting).toBe(0);
  });
});

describe("evolution", () => {
  it("takes about two weeks for a typical user and never fewer than 10 days", () => {
    const days = series(28 + 40);
    const { pet } = hatch({ id: "t", starter: "fire", date: addDays(START, 28), history: days.slice(0, 28) }, cfg);
    const res = simulate(days, 28, pet, (p) => p.stage === "juvenile");
    const took = (Date.parse(res.day) - Date.parse(addDays(START, 28))) / 86_400_000;
    expect(res.pet.stage).toBe("juvenile");
    expect(took).toBeGreaterThanOrEqual(cfg.evolution.juvenile.minDays);
    expect(took).toBeLessThanOrEqual(20);
  });

  it("charges until the target is met, and pure is always a fallback", () => {
    const days = series(28 + 120, runner);
    const { pet } = hatch({ id: "r", starter: "water", date: addDays(START, 28), history: days.slice(0, 28) }, cfg);
    const juvenile = simulate(days, 28, pet, (p) => p.stage === "juvenile");
    const wantsFighting = { ...juvenile.pet, target: "fighting" as const };
    const startIndex = days.findIndex((d) => d.date === juvenile.day) + 1;
    const after = simulate(days, startIndex, wantsFighting);
    expect(after.pet.stage).toBe("juvenile");

    const status = evolutionStatus(after.pet, days, after.day, cfg);
    expect(status.ready).toBe(true);
    expect(status.options.find((o) => o.variant === "fighting")?.met).toBe(false);
    expect(status.options.find((o) => o.variant === "flying")?.met).toBe(true);
    expect(() => evolve(after.pet, status, "fighting", after.day)).toThrow();
    expect(evolve(after.pet, status, "pure", after.day).adultVariant).toBe("pure");
  });

  it("can evolve into the target once its lifestyle condition holds, as the default form", () => {
    const days = series(28 + 120, lifter);
    const { pet } = hatch({ id: "l", starter: "grass", date: addDays(START, 28), history: days.slice(0, 28) }, cfg);
    const res = simulate(days, 28, { ...pet, target: "fighting" }, (p) => p.stage === "adult");
    expect(res.pet.stage).toBe("adult");
    expect(res.pet.adultVariant).toBe("fighting");
    expect(res.pet.adultForm).toBe("bear");
  });

  it("reports what is missing for the dragon form", () => {
    const days = series(28 + 14, runner);
    const juvenile: PetState = { ...hatch({ id: "d", starter: "fire", date: addDays(START, 28), history: [] }, cfg).pet, stage: "juvenile" };
    const status = evolutionStatus(juvenile, days, days[days.length - 1]!.date, cfg);
    const dragon = status.options.find((o) => o.variant === "dragon")!;
    expect(dragon.met).toBe(false);
    expect(dragon.gaps[0]?.kind).toBe("dragon");
  });
});

describe("evolution path progress", () => {
  const juvenileOn = (days: DailyHealth[]) => {
    const pet: PetState = { ...hatch({ id: "p", starter: "water", date: START, history: [] }, cfg).pet, stage: "juvenile" };
    return evolutionStatus(pet, days, days[days.length - 1]!.date, cfg).options;
  };
  const option = (days: DailyHealth[], variant: string) => juvenileOn(days).find((o) => o.variant === variant)!;

  it("is 1 when met and in [0, 1) otherwise", () => {
    for (const o of juvenileOn(series(21, runner))) {
      if (o.met) expect(o.progress).toBe(1);
      else {
        expect(o.progress).toBeGreaterThanOrEqual(0);
        expect(o.progress).toBeLessThan(1);
      }
    }
    expect(option(series(21, runner), "flying").met).toBe(true);
    expect(option(series(21, runner), "pure").progress).toBe(1);
    expect(option(series(21, runner), "pure").feeds).toEqual([]);
  });

  it("rises with more of the driving activity, and names what drives it", () => {
    const strength = (mins: number) => series(21, (i) => (i % 7 === 1 ? { strengthMinutes: mins } : {}));
    const fighting = [5, 10, 20, 30].map((m) => option(strength(m), "fighting"));
    for (let i = 1; i < fighting.length; i++) expect(fighting[i]!.progress).toBeGreaterThan(fighting[i - 1]!.progress);
    expect(fighting[3]!.progress).toBeLessThan(1);
    expect(fighting[0]!.feeds.map((f) => f.key)).toEqual(["strength"]);
    expect(fighting[3]!.feeds[0]!.progress).toBeGreaterThan(fighting[0]!.feeds[0]!.progress);
    expect(option(strength(60), "fighting")).toMatchObject({ met: true, progress: 1 });

    const floors = [0, 5, 10].map((n) => option(series(21, (i) => ({ flightsClimbed: n, steps: i % 7 < 2 ? 9000 : 2000 })), "ground"));
    expect(floors[1]!.progress).toBeGreaterThan(floors[0]!.progress);
    expect(floors[2]!.progress).toBeGreaterThan(floors[1]!.progress);
    expect(floors[0]!.feeds.map((f) => f.key)).toEqual(["activeDays", "floors"]);
    expect(floors[2]!.feeds.find((f) => f.key === "floors")!.progress).toBe(1);

    expect(option(series(21, runner), "flying").feeds.map((f) => f.key)).toEqual(["cardio", "distance"]);
  });

  it("dragon climbs toward 1 as more exercise lifestyles get strong", () => {
    const athlete = (extra: Partial<DailyHealth>) => series(14, () => ({ cardioMinutes: 30, distanceKm: 3, ...extra }));
    const a = option(athlete({}), "dragon");
    const b = option(athlete({ strengthMinutes: 15 }), "dragon");
    const c = option(athlete({ strengthMinutes: 15, highHrZoneMinutes: 15, steps: 9000, standHours: 12 }), "dragon");
    expect(a.met).toBe(false);
    expect(b.progress).toBeGreaterThan(a.progress);
    expect(c.progress).toBeGreaterThanOrEqual(b.progress);
    for (const o of [a, b, c]) {
      expect(o.progress).toBeGreaterThan(0);
      expect(o.progress).toBeLessThanOrEqual(1);
      expect(o.progress === 1).toBe(o.met);
      expect(o.feeds.length).toBeGreaterThan(0);
    }
  });
});

describe("rarity progress", () => {
  it("is how near the next evolution is to earning a tier, 1 only when it would", () => {
    const hatched = (days: DailyHealth[], rarity: PetState["rarity"] = "common") => ({ ...hatch({ id: "rp", starter: "grass", date: addDays(START, 28), history: [] }, cfg).pet, rarity, hatchRarity: rarity });
    const runs = series(28 + 14, runner);
    const lazy = series(28 + 14, () => ({}));
    const last = (d: DailyHealth[]) => d[d.length - 1]!.date;
    const baby = hatched(runs);
    expect(evolutionStatus(baby, runs, last(runs), cfg).rarityProgress).toBe(1);
    const part = evolutionStatus(baby, lazy, last(lazy), cfg).rarityProgress!;
    expect(part).toBeGreaterThanOrEqual(0);
    expect(part).toBeLessThan(1);
    // juvenile: the nearest non-pure form
    const juvenile: PetState = { ...baby, stage: "juvenile" };
    const j = evolutionStatus(juvenile, runs, last(runs), cfg);
    expect(j.rarityProgress).toBe(Math.max(...j.options.filter((o) => o.variant !== "pure").map((o) => o.progress)));
    // nothing left to earn: an epic pet, and an adult
    expect(evolutionStatus(hatched(runs, "epic"), runs, last(runs), cfg).rarityProgress).toBeNull();
    expect(evolutionStatus({ ...baby, stage: "adult", adultVariant: "pure" }, runs, last(runs), cfg).rarityProgress).toBeNull();
  });
});

describe("adult forms", () => {
  const ready = () => {
    const days = series(28 + 14, runner);
    const juvenile: PetState = { ...hatch({ id: "f", starter: "water", date: addDays(START, 28), history: [] }, cfg).pet, stage: "juvenile", progress: cfg.evolution.adult.threshold, stageStartedOn: "2025-01-01" };
    const day = days[days.length - 1]!.date;
    return { juvenile, status: evolutionStatus(juvenile, days, day, cfg), day };
  };

  it("never grows a juvenile up on its own", () => {
    const { status } = ready();
    expect(status.ready).toBe(true);
    expect(status.auto).toBeNull();
  });

  it("grows into the form picked on that path, and only one on it", () => {
    const { juvenile, status, day } = ready();
    expect(evolve(juvenile, status, "pure", day, "capybara").adultForm).toBe("capybara");
    expect(() => evolve(juvenile, status, "pure", day, "owl")).toThrow();
    expect(evolve(juvenile, status, "pure", day).adultForm).toBe(ADULT_FORMS.pure[0]);
  });

  it("gives older adults without a form their path's first", () => {
    const { juvenile } = ready();
    expect(adultForm({ ...juvenile, stage: "adult", adultVariant: "ground" })).toBe("rhino");
    expect(adultForm({ ...juvenile, stage: "adult", adultVariant: "ground", adultForm: "owl" })).toBe("rhino");
    expect(adultForm(juvenile)).toBeNull();
  });
});

describe("adult forms", () => {
  const ready = () => {
    const days = series(28 + 14, runner);
    const juvenile: PetState = { ...hatch({ id: "f", starter: "water", date: addDays(START, 28), history: [] }, cfg).pet, stage: "juvenile", progress: cfg.evolution.adult.threshold, stageStartedOn: "2025-01-01" };
    const day = days[days.length - 1]!.date;
    return { juvenile, status: evolutionStatus(juvenile, days, day, cfg), day };
  };

  it("never grows a juvenile up on its own", () => {
    const { status } = ready();
    expect(status.ready).toBe(true);
    expect(status.auto).toBeNull();
  });

  it("grows into the form picked on that path, and only one on it", () => {
    const { juvenile, status, day } = ready();
    expect(evolve(juvenile, status, "pure", day, "capybara").adultForm).toBe("capybara");
    expect(() => evolve(juvenile, status, "pure", day, "owl")).toThrow();
    expect(evolve(juvenile, status, "pure", day).adultForm).toBe(ADULT_FORMS.pure[0]);
  });

  it("gives older adults without a form their path's first", () => {
    const { juvenile } = ready();
    expect(adultForm({ ...juvenile, stage: "adult", adultVariant: "ground" })).toBe("rhino");
    expect(adultForm({ ...juvenile, stage: "adult", adultVariant: "ground", adultForm: "owl" })).toBe("rhino");
    expect(adultForm(juvenile)).toBeNull();
  });
});
