import { describe, expect, it } from "vitest";
import { createGame, liveDay, roomOf, worldAct, WorldRefusal, type GameState } from "../src";

const day = { worn: true, steps: 12000, sleepMinutes: 470, cardioMinutes: 30, standHours: 11 };

describe("visitors and heartbeat beans", () => {
  it("start with the blanket by the pond, and the day's beans come with the settlement", () => {
    let s: GameState = createGame({ userId: "lure-1", starter: "water", installDate: "2026-03-01", history: [] });
    expect(s.world.spots.pond).toEqual(["blanket"]);
    s = liveDay(s, day);
    expect(s.world.beans).toBeGreaterThanOrEqual(22);
  });

  it("buy in the shop, set out and take back", () => {
    let s: GameState = createGame({ userId: "lure-2", starter: "fire", installDate: "2026-03-01", history: [] });
    s = liveDay(s, day);
    expect(() => worldAct(s, { action: "buy", item: "flute" })).toThrow();
    s = worldAct(s, { action: "buy", item: "onigiri" });
    expect(s.world.pocket.onigiri).toBe(1);
    s = worldAct(s, { action: "set", spot: "fire", item: "onigiri" });
    expect(s.world.spots.fire).toEqual(["onigiri"]);
    expect(() => worldAct(s, { action: "set", spot: "rock", item: "blanket" })).toThrow(); // not grown to the rock yet
    s = worldAct(s, { action: "unset", spot: "fire", index: 0 });
    expect(s.world.pocket.onigiri).toBe(1);
  });

  it("befriend a species after three visits: in the dex, its skill learned", () => {
    let s: GameState = createGame({ userId: "lure-3", starter: "grass", installDate: "2026-03-01", history: [] });
    for (let i = 0; i < 40; i++) s = liveDay(s, day);
    const befriended = Object.entries(s.world.hearts).filter(([, n]) => n >= 3).map(([id]) => id);
    expect(befriended.length).toBeGreaterThan(0);
    for (const id of befriended) expect(s.dex[id]?.captured).toBeTruthy();
  });
});

describe("the room (docs/design/28)", () => {
  const fresh = () => {
    const s: GameState = createGame({ userId: "room-1", starter: "fire", installDate: "2026-03-01", history: [] });
    s.world.beans = 500;
    return s;
  };

  it("starts with the starter room and sells furniture for beans", () => {
    let s = fresh();
    expect(roomOf(s.world).room.map((p) => p.item)).toEqual(["f_plant", "f_stool", "f_rug"]);
    s = worldAct(s, { action: "buy", item: "f_pot" });
    expect(s.world.beans).toBe(485);
    expect(roomOf(s.world).furniture.f_pot).toBe(1);
    expect(() => worldAct(s, { action: "buy", item: "f_sofa" })).toThrow(WorldRefusal); // opens at stage 3
    expect(() => worldAct({ ...s, world: { ...s.world, beans: 3 } }, { action: "buy", item: "f_pot" })).toThrow(WorldRefusal);
  });

  it("puts a bought piece down where it fits, moves it, and stows it", () => {
    let s = worldAct(fresh(), { action: "buy", item: "f_pot" });
    expect(() => worldAct(s, { action: "furnish", item: "f_pouf", x: 64, y: 125 })).toThrow(WorldRefusal); // not owned
    expect(() => worldAct(s, { action: "furnish", item: "f_pot", x: 110, y: 90 })).toThrow(WorldRefusal); // in front of the door
    s = worldAct(s, { action: "furnish", item: "f_pot", x: 64, y: 125 });
    const pot = roomOf(s.world).room.find((p) => p.item === "f_pot")!;
    expect(() => worldAct(s, { action: "furnish", item: "f_pot", x: 64, y: 135 })).toThrow(WorldRefusal); // only one owned
    s = worldAct(s, { action: "move", id: pot.id, x: 70, y: 160 });
    expect(roomOf(s.world).room.find((p) => p.id === pot.id)).toMatchObject({ x: 70, y: 160 });
    expect(() => worldAct(s, { action: "move", id: pot.id, x: 20, y: 150 })).toThrow(WorldRefusal); // on the stove
    s = worldAct(s, { action: "stow", id: pot.id });
    expect(roomOf(s.world).room.some((p) => p.id === pot.id)).toBe(false);
    expect(roomOf(s.world).furniture.f_pot).toBe(1);
  });

  it("holds only as many pieces as the world has grown to", () => {
    let s = fresh();
    for (let i = 0; i < 3; i++) s = worldAct(s, { action: "buy", item: "f_pot" });
    s = worldAct(s, { action: "furnish", item: "f_pot", x: 64, y: 125 });
    s = worldAct(s, { action: "furnish", item: "f_pot", x: 72, y: 125 });
    expect(() => worldAct(s, { action: "furnish", item: "f_pot", x: 100, y: 160 })).toThrow(WorldRefusal); // 5 slots, 5 standing
  });

  it("hangs wall pieces on the wall only, clear of the window", () => {
    let s = worldAct(fresh(), { action: "buy", item: "f_frame" });
    expect(() => worldAct(s, { action: "furnish", item: "f_frame", x: 70, y: 34 })).toThrow(WorldRefusal); // window
    expect(() => worldAct(s, { action: "furnish", item: "f_frame", x: 70, y: 120 })).toThrow(WorldRefusal); // on the floor
    s = worldAct(s, { action: "furnish", item: "f_frame", x: 48, y: 30 });
    expect(roomOf(s.world).room.at(-1)).toMatchObject({ item: "f_frame", x: 48, y: 30 });
  });
});

describe("cardio fitness records (docs/design/36)", () => {
  it("the first VO2max sets the mark; a clear new best earns beans and a line", () => {
    let s: GameState = createGame({ userId: "vo2-1", starter: "water", installDate: "2026-03-01", history: [] });
    s = liveDay(s, { ...day, vo2Max: 40 });
    expect(s.vo2Best).toBe(40);
    const before = s.world.beans;
    s = liveDay(s, { ...day, vo2Max: 40.3 });
    const flat = s.world.beans - before;
    expect(s.vo2Best).toBe(40);
    const mid = s.world.beans;
    s = liveDay(s, { ...day, vo2Max: 41 });
    expect(s.vo2Best).toBe(41);
    expect(s.world.beans - mid).toBeGreaterThanOrEqual(flat + 20);
    expect(s.feed.some((f) => JSON.stringify(f.text).includes("feed.vo2"))).toBe(true);
  });
});
