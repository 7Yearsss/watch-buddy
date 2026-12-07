import { describe, expect, it } from "vitest";
import {
  defaultConfig as cfg,
  echoRanking,
  giftKind,
  giftSkill,
  hatch,
  petCombatant,
  powerAmount,
  STAR_MAX,
  starMultiplier,
  statFedMost,
  stepsOf,
  STEP_GROWTH,
  TYPE_SKILL,
  type EchoScores,
} from "../src";

const days = (e: EchoScores, n = 7): EchoScores[] => Array.from({ length: n }, () => e);

describe("growth steps and gifts (docs/design/33)", () => {
  it("a step is every 30 growth", () => {
    expect(stepsOf(0)).toBe(0);
    expect(stepsOf(STEP_GROWTH - 1)).toBe(0);
    expect(stepsOf(STEP_GROWTH)).toBe(1);
    expect(stepsOf(STEP_GROWTH * 3 + 5)).toBe(3);
  });

  it("kinds follow 30/30/40, and after an item it is never an item", () => {
    const n = 10000;
    const count = { skill: 0, power: 0, item: 0 };
    for (let i = 0; i < n; i++) count[giftKind(i / n, false)]++;
    expect(count.skill / n).toBeCloseTo(0.3, 2);
    expect(count.power / n).toBeCloseTo(0.3, 2);
    expect(count.item / n).toBeCloseTo(0.4, 2);
    for (let i = 0; i < n; i++) expect(giftKind(i / n, true)).not.toBe("item");
  });

  it("a skill gift follows the habit that ran highest: learns it, then stars, never past five", () => {
    const ranking = echoRanking(days({ flying: 0.8, fire: 0.3 }));
    expect(ranking[0]).toBe("flying");
    expect(giftSkill(ranking, ["tackle"], {})).toEqual({ skill: TYPE_SKILL.flying, echo: "flying", learn: true });
    // flying known: the next habit down is learned before any star
    expect(giftSkill(ranking, [TYPE_SKILL.flying], {})?.echo).toBe("fire");
    // everything known: the top habit gains a star
    const all = ranking.map((t) => TYPE_SKILL[t]);
    expect(giftSkill(ranking, all, {})).toEqual({ skill: TYPE_SKILL.flying, echo: "flying", learn: false });
    // maxed top skill: the next one gets the star
    expect(giftSkill(ranking, all, { [TYPE_SKILL.flying]: STAR_MAX })?.echo).toBe("fire");
    expect(giftSkill(ranking, all, Object.fromEntries(all.map((s) => [s, STAR_MAX])))).toBeNull();
  });

  it("a power gift goes to the stat the days fed most, and gives less to adults", () => {
    expect(statFedMost(days({ fire: 0.9 }), cfg)).toBe("attack");
    expect(statFedMost(days({ grass: 0.9 }), cfg)).toBe("hp");
    expect(powerAmount("baby")).toBe(6);
    expect(powerAmount("adult")).toBe(3);
  });

  it("stars add 2% power each, five at most, and only to a pet's own skills in a fight", () => {
    expect(starMultiplier(0)).toBe(1);
    expect(starMultiplier(5)).toBeCloseTo(1.1);
    expect(starMultiplier(9)).toBeCloseTo(1.1);
    const pet = hatch({ id: "pet-fire", starter: "fire", date: "2026-03-01", history: [] }, cfg).pet;
    const plain = petCombatant(pet, { loadout: ["tackle"] }, cfg).skills[0]!.power;
    const starred = petCombatant({ ...pet, skillStars: { tackle: 5 } }, { loadout: ["tackle"] }, cfg).skills[0]!.power;
    expect(starred).toBeCloseTo(plain * 1.1);
  });
});
