import { describe, expect, it } from "vitest";
import { createGame, liveDay, setRest, worldAct, type GameState, type PondCommand } from "../src";

const initial = () => createGame({ userId: "boat", starter: "water", installDate: "2026-03-02", history: [] });
const plan = { kind: "walk", minimum: 5, target: 10, weekdays: [1, 2, 3, 4, 5], hour: 12 };
const move = (s: GameState, op: string, options: Partial<PondCommand> = {}) => worldAct(s, {
  action: "pond", command: { revision: s.world.pond?.revision ?? 0, date: s.today, op, ...options },
});
const walk = (minutes: number) => ({ worn: true, workouts: [{ kind: "walk" as const, activity: "walking", minutes }] });

describe("pond", () => {
  it("merges device and nightly results, unlocks consecutive choices and keeps the dock", () => {
    let s = move(initial(), "plan", { plan });
    expect(() => move(s, "dock", { choice: "inlet" })).toThrow();
    s = move(s, "health", { choice: "walk", amount: 6 });
    expect(s.world.pond?.records[0]?.short).toBe(true);
    expect(() => move(s, "manual", { choice: "walk", amount: 6, revision: 1 })).toThrow();
    s = liveDay(s, walk(11));
    expect(s.world.pond?.records[0]?.short).toBe(false);
    expect(s.world.pond?.outings).toBe(1);
    s = move(s, "leaf", { choice: "wide" });
    s = move(s, "manual", { choice: "walk", amount: 5 });
    s = move(s, "rope", { choice: "branch" });
    s = liveDay(s, walk(14));
    s = liveDay(s, walk(12));
    expect(s.world.pond?.outings).toBe(3);
    s = move(s, "dock", { choice: "reeds" });
    expect(() => move(s, "deliver", { choice: "inlet" })).toThrow();
    s = move(s, "deliver", { choice: "reeds" });
    expect(s.world.pond).toMatchObject({ dock: "reeds", deliveries: 1 });
  });

  it("keeps progress through skipped days, missing records and rest", () => {
    let s = move(initial(), "plan", { plan });
    s = move(s, "skip");
    s = liveDay(s, walk(20));
    s = liveDay(s, { worn: false });
    s = liveDay(s, walk(4));
    s = setRest(s, "away");
    expect(() => move(s, "manual", { choice: "walk", amount: 7 })).toThrow();
    s = liveDay(s, walk(20));
    expect(s.world.pond?.outings).toBe(0);
  });

  it("counts only shift steps on late pickup", () => {
    const s = worldAct(initial(), { action: "go", kind: "work", id: "courier", hours: 1, todaySteps: 0 }, 1000);
    expect(worldAct(s, { action: "claim", todaySteps: 6000, shiftSteps: 1000 }, 28801000).world.back?.beans).toBe(5);
  });
});
