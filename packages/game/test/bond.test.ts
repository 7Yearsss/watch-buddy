import { describe, expect, it } from "vitest";
import { ADULT_FORMS, ECHO_TYPES, STAR_MAX, TYPE_SKILL, type DailyHealth } from "@pulseling/engine";
import { badges, BOND_TOP_BEANS, chooseEvolution, createGame, formsOpen, liveDay, migrate, setForm, status, swapPartner, type GameState } from "../src";

const good: Omit<DailyHealth, "date"> = { worn: true, steps: 9000, sleepMinutes: 450, cardioMinutes: 30, standHours: 11 };

/** A fresh pet lived until it grows up as a capybara (the pure path's second look). */
function adult(userId = "bond"): GameState {
  let s = createGame({ userId, starter: "fire", installDate: "2026-03-01", history: [] });
  for (let i = 0; i < 120 && s.pet.stage !== "adult"; i++) {
    s = liveDay(s, good);
    const st = status(s);
    if (st.ready && st.nextStage === "adult") s = chooseEvolution(s, "pure", "capybara");
  }
  expect(s.pet.stage).toBe("adult");
  return s;
}
const ADULT = adult();
const fresh = () => structuredClone(ADULT);
/** Owe it Bond up to `level` (growth since adult set so) with `seen` levels already had. */
const owe = (s: GameState, level: number, seen: number) => {
  s.bond = { ...s.bond!, from: s.pet.totalGrowth - (60 + 100 * (level - 1)), seen };
  return s;
};
const bondFeed = (s: GameState) => s.feed.filter((f) => f.text.k === "feed.bond");

describe("Bond after growing up (docs/design/55)", () => {
  it("starts the moment it becomes adult, from its growth then, with the look it picked", () => {
    const s = fresh();
    expect(s.bond).toEqual({ from: expect.any(Number), seen: 0, look: "capybara" });
    expect(s.bond!.from).toBeLessThanOrEqual(s.pet.totalGrowth);
    expect(s.pet.totalGrowth - s.bond!.from).toBeLessThan(60);
    expect(createGame({ userId: "x", starter: "grass", installDate: "2026-03-01", history: [] }).bond).toBeNull();
  });

  it("goes up at most one level a morning, even when more is owed", () => {
    let s = owe(fresh(), 5, 0);
    s = liveDay(s, good);
    expect(s.bond!.seen).toBe(1);
    expect(bondFeed(s)).toHaveLength(1);
    expect(bondFeed(s)[0]!.text).toMatchObject({ k: "feed.bond", p: { n: 1, reward: { k: "bond.reward.form", p: { n: 2 } } } });
    s = liveDay(s, good);
    expect(s.bond!.seen).toBe(2);
    expect(s.milestones!.filter((m) => m.id.startsWith("bond-")).map((m) => [m.id, m.n, m.date])).toEqual([
      ["bond-1", 1, bondFeed(s)[1]!.date],
      ["bond-2", 2, s.today],
    ]);
    // Nothing owed: nothing happens.
    const quiet = fresh();
    const before = liveDay(quiet, { worn: false });
    expect(before.bond!.seen).toBe(0);
  });

  it("rarity goes up a tier with reason bond; already at the top it's beans instead", () => {
    const low = owe(fresh(), 3, 2);
    low.pet = { ...low.pet, rarity: "common", hatchRarity: "common", rarityUpgrades: [] };
    const up = liveDay(low, { worn: false });
    expect(up.pet.rarity).toBe("uncommon");
    expect(up.pet.rarityUpgrades).toContain("bond");
    expect(bondFeed(up)[0]!.text).toMatchObject({ p: { n: 3, reward: { k: "bond.reward.rarity" } } });

    const top = owe(fresh(), 3, 2);
    top.pet = { ...top.pet, rarity: "epic", hatchRarity: "epic", rarityUpgrades: [] };
    const beans = top.world.beans;
    const after = liveDay(top, { worn: false });
    expect(after.pet.rarity).toBe("epic");
    expect(bondFeed(after)[0]!.text).toMatchObject({ p: { n: 3, reward: { k: "bond.reward.beans", p: { n: BOND_TOP_BEANS } } } });
    // The worn-off day earns no other beans, so the difference is the Bond's.
    expect(after.world.beans - beans).toBe(BOND_TOP_BEANS);
  });

  it("level 8 and on are 20 beans each; level 6 earns the Old Partner badge", () => {
    const s = owe(fresh(), 8, 7);
    const beans = s.world.beans;
    const after = liveDay(s, { worn: false });
    expect(after.bond!.seen).toBe(8);
    expect(after.world.beans - beans).toBe(20);
    const badge = (x: GameState) => badges(x).find((b) => b.id === "bond")!;
    expect(badge(after).progress).toBe(1);
    expect(badge({ ...after, bond: { ...after.bond!, seen: 5 } }).progress).toBeLessThan(1);
    expect(badge({ ...after, bond: null }).have).toBe(0);
  });

  it("the star cap rises with Bond: five stars stay five, Bond 2 lets one reach six and no more", () => {
    const all = ECHO_TYPES.map((t) => TYPE_SKILL[t]);
    const maxed = (seen: number) => {
      const s = fresh();
      s.learned = [...new Set([...s.learned, ...all])];
      s.pet = { ...s.pet, skillStars: Object.fromEntries(all.map((id) => [id, STAR_MAX])) };
      // Nothing more owed, so `seen` stays where it is put.
      s.bond = { ...s.bond!, from: s.pet.totalGrowth + 10_000, seen };
      return s;
    };
    const live = (s: GameState) => {
      for (let i = 0; i < 12; i++) s = liveDay(s, good);
      return Object.values(s.pet.skillStars ?? {}) as number[];
    };
    expect(Math.max(...live(maxed(0)))).toBe(STAR_MAX);
    expect(Math.max(...live(maxed(2)))).toBe(6);
  });

  it("only open looks can be worn, and the open set doesn't move when it changes", () => {
    const s = fresh();
    const [leafcat, capybara, squirrel] = ADULT_FORMS.pure;
    expect(formsOpen(s)).toEqual([capybara]);
    expect(setForm(s, leafcat!)).toBe(s);
    const one = { ...s, bond: { ...s.bond!, seen: 1 } };
    expect(formsOpen(one)).toEqual([capybara, leafcat]);
    const worn = setForm(one, leafcat!);
    expect(worn.pet.adultForm).toBe(leafcat);
    expect(formsOpen(worn)).toEqual([capybara, leafcat]);
    expect(setForm(worn, squirrel!)).toBe(worn);
    expect(setForm(worn, "owl")).toBe(worn);
    const four = { ...worn, bond: { ...worn.bond!, seen: 4 } };
    expect(setForm(four, squirrel!).pet.adultForm).toBe(squirrel);
    const young = createGame({ userId: "y", starter: "fire", installDate: "2026-03-01", history: [] });
    expect(formsOpen(young)).toEqual([]);
    expect(setForm(young, leafcat!)).toBe(young);
  });

  it("swapping companions swaps their Bond", () => {
    const s = fresh();
    const mine = s.bond;
    s.partner = createGame({ userId: "p", starter: "water", installDate: "2026-03-01", history: [] }).pet;
    s.partnerBond = null;
    const swapped = swapPartner(s);
    expect(swapped.bond).toBeNull();
    expect(swapped.partnerBond).toEqual(mine);
    expect(swapPartner(swapped).bond).toEqual(mine);
  });

  it("an adult save from before Bond counts from the day it grew up, then levels come one a morning", () => {
    let s = fresh();
    for (let i = 0; i < 30; i++) s = liveDay(s, good);
    const old = structuredClone(s) as Partial<GameState> & GameState;
    delete (old as Partial<GameState>).bond;
    delete (old as Partial<GameState>).partnerBond;
    old.milestones = old.milestones!.filter((m) => !m.id.startsWith("bond-"));
    const since = old.results.filter((r) => r.date > old.pet.stageStartedOn).reduce((a, r) => a + r.gain, 0);
    const m = migrate(old);
    expect(m.bond).toEqual({ from: m.pet.totalGrowth - since, seen: 0, look: "capybara" });
    expect(m.partnerBond).toBeNull();
    const next = liveDay(m, { worn: false });
    expect(next.bond!.seen).toBe(1);
    // A save that isn't adult yet gets none.
    const young = createGame({ userId: "y", starter: "fire", installDate: "2026-03-01", history: [] }) as Partial<GameState> & GameState;
    delete (young as Partial<GameState>).bond;
    expect(migrate(young).bond).toBeNull();
  });
});
