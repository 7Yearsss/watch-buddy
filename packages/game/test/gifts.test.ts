import { describe, expect, it } from "vitest";
import { createGame, liveDay, pickGift, type GameState, type GiftReport } from "../src";
import { STEP_GROWTH, stepsOf } from "@pulseling/engine";

const fresh = () => createGame({ userId: "t-gifts", starter: "fire", installDate: "2026-01-05", history: [] });
/** A runner's weeks: cardio most days, some better than others. */
const day = (i: number) => ({ worn: true, steps: 6000 + (i % 5) * 1500, sleepMinutes: 420 + (i % 3) * 20, standHours: 9, cardioMinutes: i % 7 < 4 ? 30 + (i % 4) * 10 : 0, activeEnergyKcal: 350 + (i % 6) * 60 });

/**
 * Play `days` days. `choose` picks among a skill gift's options (default: the first, which is also what happens when
 * nobody chooses); every gift is collected as it stood once settled.
 */
function play(s: GameState, days: number, choose: (g: GiftReport) => number = () => 0): { s: GameState; gifts: GiftReport[] } {
  const gifts: GiftReport[] = [];
  for (let i = 0; i < days; i++) {
    s = liveDay(s, day(i));
    for (const g of s.gifts) if (g.options) s = pickGift(s, g.options[choose(g)]!.skill);
    gifts.push(...structuredClone(s.gifts));
  }
  return { s, gifts };
}

describe("growth steps and gifts (docs/design/33)", () => {
  const { s, gifts } = play(fresh(), 60);

  it("one gift per 30 growth, none lost, none repeated", () => {
    expect(gifts.length).toBe(stepsOf(s.pet.totalGrowth));
    expect(s.steps.done).toBe(stepsOf(s.pet.totalGrowth));
    expect(gifts.length).toBeGreaterThan(10);
    expect(STEP_GROWTH).toBe(30);
  });

  it("after an item the next gift is never an item", () => {
    for (let i = 1; i < gifts.length; i++) if (gifts[i - 1]!.kind === "item") expect(gifts[i]!.kind).not.toBe("item");
  });

  it("each gift carries what it gave", () => {
    for (const g of gifts) {
      if (g.kind === "skill") expect(g.skill).toBeTruthy();
      if (g.kind === "item") expect(g.item).toBeTruthy();
    }
  });

  it("skills learned are known, and repeats become stars that make the pet stronger", () => {
    for (const g of gifts) if (g.kind === "skill" && g.learned) expect(s.learned).toContain(g.skill);
    const starred = gifts.filter((g) => g.kind === "skill" && !g.learned);
    for (const g of starred) expect(s.pet.skillStars?.[g.skill!]).toBeGreaterThanOrEqual(g.stars!);
  });

  it("is deterministic", () => {
    const again = play(fresh(), 60);
    expect(again.gifts).toEqual(gifts);
  });
});

describe("choosing a skill gift (two options)", () => {
  /** The first morning with a skill gift waiting. */
  function waiting(): GameState {
    let s = fresh();
    for (let i = 0; i < 80; i++) {
      s = liveDay(s, day(i));
      if (s.gifts.some((g) => g.options)) return s;
    }
    throw new Error("no skill gift in 80 days");
  }

  it("waits with two options, nothing applied yet", () => {
    const s = waiting();
    const g = s.gifts.find((x) => x.options)!;
    expect(g.options!.length).toBe(2);
    expect(g.skill).toBeUndefined();
    for (const o of g.options!) if (o.learn) expect(s.learned).not.toContain(o.skill);
  });

  it("choosing takes that one (and only once)", () => {
    const s = waiting();
    const g = s.gifts.find((x) => x.options)!;
    const second = g.options![1]!;
    const after = pickGift(s, second.skill);
    const done = after.gifts.find((x) => x.skill === second.skill)!;
    expect(done.options).toBeUndefined();
    expect(done.learned).toBe(second.learn);
    if (second.learn) expect(after.learned).toContain(second.skill);
    else expect(after.pet.skillStars?.[second.skill]).toBe(done.stars);
    // the first option is untouched, and a second pick does nothing
    expect(pickGift(after, g.options![0]!.skill)).toBe(after);
    // the original state is not changed
    expect(s.gifts.find((x) => x.options)).toBeTruthy();
  });

  it("an unknown skill changes nothing", () => {
    const s = waiting();
    expect(pickGift(s, "no-such-skill")).toBe(s);
  });

  it("left unchosen, the next morning takes the first option", () => {
    const s = waiting();
    const first = s.gifts.find((x) => x.options)!.options![0]!;
    let next = s;
    for (let i = 0; i < 3; i++) {
      next = liveDay(next, day(100 + i));
      if (next.learned.includes(first.skill) || (next.pet.skillStars?.[first.skill] ?? 0) > 0) break;
    }
    expect(next.learned.includes(first.skill) || (next.pet.skillStars?.[first.skill] ?? 0) > 0).toBe(true);
  });

  it("at most one choice a morning", () => {
    let s = fresh();
    for (let i = 0; i < 60; i++) {
      s = liveDay(s, day(i));
      expect(s.gifts.filter((g) => g.options).length).toBeLessThanOrEqual(1);
    }
  });
});
