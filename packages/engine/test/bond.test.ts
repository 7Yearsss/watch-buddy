import { describe, expect, it } from "vitest";
import {
  ADULT_FORMS,
  BOND_BEANS,
  BOND_FIRST,
  BOND_REWARDS,
  BOND_STEP,
  bondLevel,
  bondProgress,
  bondReward,
  formOpensAt,
  giftSkills,
  openForms,
  STAR_LIMIT,
  STAR_MAX,
  starCap,
  TYPE_SKILL,
  echoRanking,
} from "../src";

describe("Bond (docs/design/55)", () => {
  it("first level at 60 growth after adult, then every 100", () => {
    expect(bondLevel(0)).toBe(0);
    expect(bondLevel(-20)).toBe(0);
    expect(bondLevel(BOND_FIRST - 0.1)).toBe(0);
    expect(bondLevel(BOND_FIRST)).toBe(1);
    expect(bondLevel(BOND_FIRST + BOND_STEP - 1)).toBe(1);
    expect(bondLevel(160)).toBe(2);
    expect(bondLevel(660)).toBe(7);
    expect(bondLevel(10_060)).toBe(101);
  });

  it("progress counts into the next level", () => {
    expect(bondProgress(0)).toEqual({ level: 0, into: 0, need: BOND_FIRST });
    expect(bondProgress(59.9)).toEqual({ level: 0, into: 59, need: BOND_FIRST });
    expect(bondProgress(60)).toEqual({ level: 1, into: 0, need: BOND_STEP });
    expect(bondProgress(222)).toEqual({ level: 2, into: 62, need: BOND_STEP });
    for (let g = 0; g < 2000; g += 7) {
      const p = bondProgress(g);
      expect(p.into).toBeGreaterThanOrEqual(0);
      expect(p.into).toBeLessThan(p.need);
      expect(p.level).toBe(bondLevel(g));
    }
  });

  it("the first seven levels each open one thing; after that beans", () => {
    expect([1, 2, 3, 4, 5, 6, 7].map((l) => bondReward(l).kind)).toEqual([...BOND_REWARDS]);
    expect(bondReward(1)).toEqual({ kind: "form", n: 2 });
    expect(bondReward(4)).toEqual({ kind: "form", n: 3 });
    expect([2, 5, 7].map((l) => bondReward(l).n)).toEqual([6, 7, 8]);
    expect(bondReward(8)).toEqual({ kind: "beans", n: BOND_BEANS });
    expect(bondReward(50)).toEqual({ kind: "beans", n: BOND_BEANS });
  });

  it("star cap rises 5 → 6, 7, 8 and stops there", () => {
    expect([0, 1, 2, 3, 4, 5, 6, 7, 8, 40].map(starCap)).toEqual([5, 5, 6, 6, 6, 7, 7, 8, 8, 8]);
    expect(starCap(0)).toBe(STAR_MAX);
    expect(starCap(1000)).toBe(STAR_LIMIT);
  });

  it("gift options respect the raised cap", () => {
    const ranking = echoRanking([{ flying: 0.9 }]);
    const all = ranking.map((t) => TYPE_SKILL[t]);
    const maxed = Object.fromEntries(all.map((s) => [s, STAR_MAX]));
    expect(giftSkills(ranking, all, maxed)).toEqual([]);
    expect(giftSkills(ranking, all, maxed, starCap(2))[0]).toMatchObject({ echo: "flying", learn: false });
    const full = Object.fromEntries(all.map((s) => [s, STAR_LIMIT]));
    expect(giftSkills(ranking, all, full, starCap(7))).toEqual([]);
  });

  it("looks open in order: the one picked at adult, a second at Bond 1, a third at Bond 4", () => {
    const [a, b, c] = ADULT_FORMS.flying;
    expect(openForms("flying", c, 0)).toEqual([c]);
    expect(openForms("flying", c, 1)).toEqual([c, a]);
    expect(openForms("flying", c, 3)).toEqual([c, a]);
    expect(openForms("flying", c, 4)).toEqual([c, a, b]);
    expect(openForms("flying", c, 99)).toEqual([c, a, b]);
    // An unknown or missing first look reads as the path's default.
    expect(openForms("flying", "nope", 1)).toEqual([a, b]);
    expect(openForms("flying", null, 0)).toEqual([a]);
    // A path with a single look never opens more.
    expect(openForms("electric", null, 9)).toEqual(ADULT_FORMS.electric);
    expect([0, 1, 2, 3].map(formOpensAt)).toEqual([0, 1, 4, Infinity]);
  });
});
