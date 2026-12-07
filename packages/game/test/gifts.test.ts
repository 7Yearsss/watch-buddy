import { describe, expect, it } from "vitest";
import { createGame, liveDay, type GameState, type GiftReport } from "../src";
import { STEP_GROWTH, stepsOf } from "@pulseling/engine";

const fresh = () => createGame({ userId: "t-gifts", starter: "fire", installDate: "2026-01-05", history: [] });
/** A runner's weeks: cardio most days, some better than others. */
const day = (i: number) => ({ worn: true, steps: 6000 + (i % 5) * 1500, sleepMinutes: 420 + (i % 3) * 20, standHours: 9, cardioMinutes: i % 7 < 4 ? 30 + (i % 4) * 10 : 0, activeEnergyKcal: 350 + (i % 6) * 60 });

function play(s: GameState, days: number): { s: GameState; gifts: GiftReport[] } {
  const gifts: GiftReport[] = [];
  for (let i = 0; i < days; i++) {
    s = liveDay(s, day(i));
    gifts.push(...s.gifts);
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
      if (g.kind === "power") expect(g.amount).toBeGreaterThan(0);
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
