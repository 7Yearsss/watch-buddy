import { describe, expect, it } from "vitest";
import { badges, createGame, feedSnack, liveDay } from "../src";

describe("fruit shaken down by walking", () => {
  const fresh = () => createGame({ userId: "fruit", starter: "grass", installDate: "2026-03-01", history: [] });

  it("one per 3,000 steps of a worn day, at most three; none off the wrist", () => {
    expect(liveDay(fresh(), { worn: true, steps: 2999 }).snacks).toBe(0);
    expect(liveDay(fresh(), { worn: true, steps: 6500 }).snacks).toBe(2);
    expect(liveDay(fresh(), { worn: true, steps: 30000 }).snacks).toBe(3);
    expect(liveDay(fresh(), { worn: false, steps: 9000 }).snacks).toBe(0);
  });

  it("feeding them counts toward the Fruit Lover badge", () => {
    let s = liveDay(fresh(), { worn: true, steps: 9000 });
    s = feedSnack(s);
    expect(s.snacks).toBe(2);
    expect(badges(s).find((b) => b.id === "fruit")!.have).toBe(1);
  });
});
