import { describe, expect, it } from "vitest";
import { createGame, liveDay, todayChoices, todayPick, worldAct, type GameState } from "../src";

const H = 3_600_000;
const T0 = Date.UTC(2026, 2, 2, 8);
const day = { worn: true, steps: 9000, sleepMinutes: 470, standHours: 10 };
const game = (): GameState => liveDay(createGame({ userId: "pick-1", starter: "fire", installDate: "2026-03-01", history: [] }), day);
/** Last night (and the usual before it) as given. */
const slept = (s: GameState, last: number) => {
  s.history = [
    ...Array.from({ length: 7 }, (_, i) => ({ date: `2026-02-${String(20 + i).padStart(2, "0")}`, sleepMinutes: 420 })),
    { date: "2026-02-28", sleepMinutes: last },
    ...s.history.filter((d) => d.date >= s.today),
  ] as GameState["history"];
  return s;
};

describe("where it goes today (docs/design/48)", () => {
  it("after a good night: a class, the one towards the next job", () => {
    expect(todayPick(slept(game(), 540), T0)).toEqual({ kind: "study", id: "defense", hours: null, why: "slept_well" });
  });

  it("an ordinary night: still the class that opens a better job", () => {
    expect(todayPick(slept(game(), 390), T0)).toMatchObject({ kind: "study", id: "defense", why: "next_job" });
  });

  it("a short night: work instead, the best job open, four hours", () => {
    expect(todayPick(slept(game(), 300), T0)).toEqual({ kind: "work", id: "courier", hours: 4, why: "earn" });
  });

  it("after class: work; after both: home", () => {
    let s = worldAct(slept(game(), 540), { action: "go", kind: "study", id: "defense", hours: 4, todaySteps: 0 }, T0);
    expect(todayPick(s, T0 + H)).toBeNull(); // out
    s = worldAct(s, { action: "claim", todaySteps: 0 }, T0 + 4 * H);
    expect(todayPick(s, T0 + 4 * H)).toMatchObject({ kind: "work", why: "earn" });
    s.world.worked = s.today;
    expect(todayPick(s, T0 + 4 * H)).toMatchObject({ kind: "home", why: "done" });
  });

  it("hungry or glum: home first", () => {
    const s = game();
    s.world.needs = { full: 20, clean: 80, mood: 80, at: T0, petted: 0 };
    expect(todayPick(s, T0)).toMatchObject({ kind: "home", why: "low" });
  });
});

describe("today's choice of two (docs/design/56 §3)", () => {
  it("puts the class and the shift side by side, with what each gets, and marks the rules' pick", () => {
    const c = todayChoices(slept(game(), 540), T0)!;
    expect(c.map((x) => x.kind)).toEqual(["study", "work"]);
    expect(c[0]).toMatchObject({ id: "defense", grade: "A", gain: 6, opens: { job: "shop", left: 1 }, suggested: true });
    expect(c[1]).toMatchObject({ id: "courier", gain: 1, beans: { min: 4, max: 15 }, suggested: false });
    const short = todayChoices(slept(game(), 300), T0)!;
    expect(short[0]).toMatchObject({ grade: "C", gain: 2, suggested: false });
    expect(short[1]!.suggested).toBe(true);
  });

  it("is gone once either is done today", () => {
    const s = worldAct(slept(game(), 540), { action: "go", kind: "study", id: "defense", hours: 4, todaySteps: 0 }, T0);
    expect(todayChoices(s, T0)).toBeNull();
  });
});
