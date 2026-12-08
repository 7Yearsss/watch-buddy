import { describe, expect, it } from "vitest";
import { goodNight, nightGrade, PREP, prepCharges, prepEffects, simulateBattle } from "../src";
import type { Combatant } from "../src";

describe("boss prep (board ㊿)", () => {
  it("three charges from the last three days; a night with no data counts as ordinary", () => {
    const c = prepCharges([{ grass: 1, fire: 1, water: 1 }, { grass: 0.8, fighting: 0.6 }, { grass: 0.9, flying: 0.9, water: 0.9 }, {}]);
    expect(c.walk).toBeCloseTo((0.8 + 0.9) / 3);
    expect(c.rest).toBeCloseTo((0.5 + 0.9 + 0.5) / 3);
    const full = prepEffects({ rest: 1, power: 1, walk: 1 });
    expect(full).toEqual({ damage: 1 + PREP.damage, heal: PREP.heal, lead: PREP.lead });
    expect(prepEffects({ rest: 0, power: 0, walk: 0 })).toEqual({ damage: 1, heal: 0, lead: 0 });
  });

  it("the boss's weakness is one of the charges, counted half again", () => {
    const c = { rest: 0.6, power: 0.6, walk: 0.6 };
    expect(prepEffects(c, "power").damage).toBeCloseTo(1 + PREP.damage * 0.9);
    expect(prepEffects(c, "rest").heal).toBeCloseTo(PREP.heal * 0.9);
    expect(prepEffects(c, "walk").lead).toBe(PREP.lead);
    expect(prepEffects(c).lead).toBe(1);
  });

  it("the rest held back comes once, when that side drops low", () => {
    const c = (name: string, hp: number): Combatant => ({
      name, types: ["grass"], tactic: "aggressive",
      stats: { hp, attack: 60, defense: 50, speed: 50, recovery: 0 },
      skills: [{ id: "tackle", type: null, kind: "attack", power: 40 }],
    });
    const r = simulateBattle(c("a", 60), c("b", 60), "seed", { reserve: { side: "a", heal: 0.3 } });
    const rests = r.log.filter((e) => e.skill === "rest");
    expect(rests.length).toBeLessThanOrEqual(1);
    if (rests[0]) expect(rests[0].actor).toBe("a");
  });
});

describe("a good night", () => {
  it("is seven hours, or half an hour over your own usual (never under five)", () => {
    expect(goodNight(420)).toBe(true);
    expect(goodNight(400)).toBe(false);
    expect(goodNight(400, 360)).toBe(true);
    expect(goodNight(290, 240)).toBe(false);
    expect(nightGrade(350, 360)).toBe("ok");
    expect(nightGrade(300, 380)).toBe("short");
  });
});
