import { describe, expect, it } from "vitest";
import { LIKES } from "@pulseling/engine";
import { CROP_FOOD, cropOrder, createGame, cropStage, gardenCan, GROW_STEPS, liveDay, ORDER_BEANS, ORDER_CROPS, setSky, walkedBefore, worldAct, WorldRefusal, type GameState } from "../src";

/** A save whose garden is open (two 15,000-step days behind it), with seeds in the pocket. */
const garden = (seeds = 6) => {
  const s: GameState = createGame({ userId: "garden-1", starter: "grass", installDate: "2026-03-01", history: [] });
  s.installDate = "2026-02-01";
  s.history.push({ date: "2026-02-01", worn: true, steps: 15_000 }, { date: "2026-02-02", worn: true, steps: 15_000 });
  s.world.pocket.seed = seeds;
  return s;
};
const refused = (f: () => unknown) => {
  try {
    f();
  } catch (e) {
    return e instanceof WorldRefusal ? e.code : String(e);
  }
  return null;
};

describe("the garden's loop (docs/design/46)", () => {
  it("about one bed in three gives a seed back with its crop, fixed when planted", () => {
    let s = garden();
    for (let i = 0; i < 6; i++) s = worldAct(s, { action: "plant", plot: i, todaySteps: 0 });
    const flagged = s.world.plots.filter((p) => p?.seed).length;
    expect(flagged).toBeGreaterThan(0);
    expect(flagged).toBeLessThan(6);
    const i = s.world.plots.findIndex((p) => p?.seed);
    const crop = s.world.plots[i]!.crop;
    const got = worldAct(s, { action: "harvest", plot: i, todaySteps: GROW_STEPS });
    expect(got.world.pocket[crop]).toBe(1);
    expect(got.world.pocket.seed).toBe(1);
    const j = s.world.plots.findIndex((p) => p && !p.seed);
    expect(worldAct(s, { action: "harvest", plot: j, todaySteps: GROW_STEPS }).world.pocket.seed).toBeUndefined();
  });

  it("a good night and rain each grow what's growing by a third; ripe ones and empty beds are left alone", () => {
    const plant = () => worldAct(garden(1), { action: "plant", plot: 0, todaySteps: 0 });
    const stageAfter = (s: GameState, sleep: number) => {
      const next = liveDay(s, { worn: true, steps: 0, sleepMinutes: sleep });
      return cropStage(next.world.plots[0]!, walkedBefore(next));
    };
    expect(stageAfter(plant(), 300)).toBe(0);
    expect(stageAfter(plant(), 480)).toBe(1);
    expect(stageAfter(setSky(plant(), "rain"), 300)).toBe(1);
    expect(stageAfter(setSky(plant(), "storm"), 480)).toBe(2);
    expect(stageAfter(setSky(plant(), "clear"), 300)).toBe(0);
    // already ripe: stays where it is
    const ripe = worldAct(garden(1), { action: "plant", plot: 0, todaySteps: 0 });
    ripe.world.plots[0]!.at -= GROW_STEPS * 2;
    const at = ripe.world.plots[0]!.at;
    expect(liveDay(ripe, { worn: true, steps: 0, sleepMinutes: 480 }).world.plots[0]!.at).toBe(at);
  });

  it("each crop does its own thing eaten: a radish fills most, a beet cheers it up", () => {
    const now = Date.UTC(2026, 2, 1, 12);
    const fed = (item: string) => {
      const s = garden(0);
      s.world.pocket[item] = 1;
      s.world.needs = { full: 10, clean: 50, mood: 10, at: now, petted: 0 };
      return worldAct(s, { action: "eat", item }, now).world.needs!;
    };
    expect(fed("radish").full).toBe(10 + CROP_FOOD.radish!.full);
    expect(fed("beet")).toMatchObject({ full: 10 + CROP_FOOD.beet!.full, mood: 10 + CROP_FOOD.beet!.mood! });
    expect(fed("carrot").mood).toBe(10);
  });

  it("the stall takes a day's order of any crops, the most plentiful first, once a day, for beans", () => {
    const closed = createGame({ userId: "garden-2", starter: "grass", installDate: "2026-03-01", history: [] });
    expect(cropOrder(closed)).toBeNull();
    expect(refused(() => worldAct(closed, { action: "sell" }))).toBe("garden_locked");

    const s = garden(0);
    expect(cropOrder(s)).toEqual({ need: ORDER_CROPS, beans: ORDER_BEANS, done: false });
    s.world.pocket.carrot = 1;
    s.world.pocket.beet = 1;
    expect(refused(() => worldAct(s, { action: "sell" }))).toBe("not_enough_crops");
    s.world.pocket.beet = 3;
    const beans = s.world.beans;
    const sold = worldAct(s, { action: "sell" });
    expect(sold.world.pocket.beet).toBeUndefined();
    expect(sold.world.pocket.carrot).toBe(1);
    expect(sold.world.beans).toBe(beans + ORDER_BEANS);
    expect(cropOrder(sold)?.done).toBe(true);
    sold.world.pocket.radish = 3;
    expect(refused(() => worldAct(sold, { action: "sell" }))).toBe("sold");
    // a new day, a new order
    expect(cropOrder(liveDay(sold, { worn: true, steps: 0 }))?.done).toBe(false);
  });

  it("plants the crop chosen; none chosen, any of them", () => {
    let s = garden(6);
    expect(refused(() => worldAct(s, { action: "sow", item: "onigiri" }))).toBe("unknown_item");
    s = worldAct(s, { action: "sow", item: "beet" });
    for (let i = 0; i < 3; i++) s = worldAct(s, { action: "plant", plot: i, todaySteps: 0 });
    expect(s.world.plots.slice(0, 3).map((p) => p?.crop)).toEqual(["beet", "beet", "beet"]);
    let any = garden(6);
    for (let i = 0; i < 6; i++) any = worldAct(any, { action: "plant", plot: i, todaySteps: 0 });
    expect(new Set(any.world.plots.map((p) => p?.crop)).size).toBeGreaterThan(1);
  });

  it("each crop is the favourite of a different visitor by the garden", () => {
    const fans = (crop: string) => Object.entries(LIKES).filter(([, l]) => l.items.includes(crop) && l.spot === "garden").map(([sp]) => sp);
    expect(fans("carrot")).toEqual(["thornback"]);
    expect(fans("radish")).toEqual(["sprout"]);
    expect(fans("beet")).toEqual(["dunemole"]);
  });

  it("radish and beet can be set out by the garden for visitors, like the carrot", () => {
    const s = garden(0);
    s.world.pocket.radish = 1;
    expect(worldAct(s, { action: "set", spot: "garden", item: "radish" }).world.spots.garden).toEqual(["radish"]);
  });

  it("talk may plant with a seed and an empty bed, and pick when something grows", () => {
    expect(gardenCan(garden(0))).toEqual({ plant: false, harvest: false });
    const s = garden(1);
    expect(gardenCan(s)).toEqual({ plant: true, harvest: false });
    expect(gardenCan(worldAct(s, { action: "plant", plot: 0, todaySteps: 0 }))).toEqual({ plant: false, harvest: true });
    const closed = createGame({ userId: "garden-3", starter: "grass", installDate: "2026-03-01", history: [] });
    closed.world.pocket.seed = 1;
    expect(gardenCan(closed).plant).toBe(false);
  });
});
