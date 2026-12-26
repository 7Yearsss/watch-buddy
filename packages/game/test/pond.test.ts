import { describe, expect, it } from "vitest";
import { createGame, liveDay, setRest, worldAct, type GameState, type PondCommand } from "../src";

const initial = () => createGame({ userId: "boat", starter: "water", installDate: "2026-03-02", history: [] });
const plan = { kind: "walk", minimum: 5, target: 10, weekdays: [1, 2, 3, 4, 5], hour: 12 };
const move = (s: GameState, op: string, options: Partial<PondCommand> = {}) => worldAct(s, {
  action: "pond", command: { revision: s.world.pond?.revision ?? 0, date: s.today, op, ...options },
});
const walk = (minutes: number) => ({ worn: true, workouts: [{ kind: "walk" as const, activity: "walking", minutes }] });

describe("raising a companion", () => {
  it.each(["play", "nest", "sing"])("can clear the ring as %s without a step target, and each attack resolves exactly once", care => {
    let s = move(initial(), "care", { choice: care });
    for (const id of ["0", "1", "2"]) {
      s = move(s, "duel", { choice: id });
      const seen = new Set<string>();
      function win(state: GameState): GameState | undefined {
        const d = state.world.pond!.duel!;
        if (d.done) return d.won ? state : undefined;
        const key = [d.turn, d.hp, d.enemy, d.energy, d.rage, d.intent, d.used].join("/");
        if (seen.has(key)) return;
        seen.add(key);
        const actions = d.intent === "burst" ? ["guard", "jab", "charge"] : ["jab", "charge", "guard"];
        if (d.energy === 3) actions.unshift("burst");
        for (const order of actions) {
          const next = move(state, "duel", { choice: order });
          const hit = next.world.pond!.duel!.log.at(-1)!;
          expect(hit.rival).toBe(d.intent);
          const result = win(next);
          if (result) return result;
        }
      }
      const result = win(s);
      expect(result, id).toBeDefined();
      s = result!;
      const log = s.world.pond!.duel!.log;
      expect(log.filter(e => e.gift).length).toBeLessThanOrEqual(1);
      expect(log.length).toBeLessThanOrEqual(8);
      expect(s.world.pond!.duel!.hp).toBe(9 - log.reduce((n,e) => n + e.taken, 0));
    }
    expect(s.world.pond?.bond?.rivals).toBe(7);
  });

  it("shares one request between devices, remembers the third visit, and keeps the form after time away", () => {
    const care = (s: GameState, choice: string) => move(s, "care", { choice });
    let s = care(initial(), "nest");
    expect(() => care(s, "play")).toThrow();
    s = care(liveDay(s, { worn: false }), "play");
    s = care(liveDay(s, { worn: false }), "nest");
    expect(s.world.pond?.bond).toMatchObject({ form: "nest", days: 3, nest: 2, play: 1, evolved: "2026-03-04" });
    for (let i = 0; i < 8; i++) s = liveDay(s, { worn: false });
    s = care(s, "sing");
    expect(s.world.pond?.bond).toMatchObject({ form: "nest", days: 4, first: "2026-03-02" });
  });

  it("learns another form over separated days and locks it for the match", () => {
    let s = initial();
    for (const choice of ["nest","nest","play","sing","sing"]) {
      s = liveDay(move(s, "care", { choice }), { worn: false });
    }
    expect(() => move(s, "duel", { choice: "0/sing" })).toThrow();
    s = move(s, "care", { choice: "sing" });
    expect(s.world.pond?.bond).toMatchObject({ form: "nest", favorite: "sing" });
    for (const choice of ["0/play", "0/nest/jab", "1/sing", "0/__proto__"]) {
      expect(() => move(s, "duel", { choice })).toThrow();
    }
    s = move(s, "duel", { choice: "0/sing" });
    expect(() => move(s, "duel", { choice: "0/nest" })).toThrow();
    s = move(s, "duel", { choice: "charge" });
    expect(s.world.pond?.duel?.log[0]).toMatchObject({ gift: true, taken: 0 });
    for (const choice of ["guard","burst","charge","jab"]) s = move(s, "duel", { choice });
    expect(s.world.pond?.duel?.done).toBe(true);
    expect(move(s, "duel", { choice: "0" }).world.pond?.duel?.form).toBe("nest");
  });

  it("guards a resting pet, reads a telegraphed move, and unlocks three distinct opponents without Health", () => {
    let s = move(setRest(initial(), "away"), "care", { choice: "nest" });
    expect(s.world.pond?.bond?.wish).toBe("nest");
    const act = (value: string) => { s = move(s, "duel", { choice: value }); };
    expect(() => act("2")).toThrow();
    act("0");
    expect(() => act("burst")).toThrow();
    expect(() => act("1")).toThrow();
    act("guard");
    expect(s.world.pond?.duel?.log[0]).toMatchObject({ taken: 0, saved: 3, gift: true, dealt: 3 });
    const before = s;
    act("guard");
    expect(() => move(s, "duel", { choice: "jab", revision: before.world.pond!.revision })).toThrow();
    expect(s.world.pond?.duel?.log[1]?.gift).toBe(false);
    act("burst");
    expect(s.world.pond?.duel?.won).toBe(true);
    expect(() => act("guard")).toThrow();
    act("1");
    act("charge");
    act("jab");
    act("guard");
    act("burst");
    expect(s.world.pond?.bond?.rivals).toBe(3);
    act("2");
    expect(s.world.pond?.duel?.intent).toBe("guard");
    for (let i = 0; i < 8; i++) act("guard");
    expect(s.world.pond?.duel).toMatchObject({ done: true, won: false });
    expect(s.world.pond?.bond).toMatchObject({ rivals: 3, bouts: 3, wins: 2 });
  });
});

describe("pond", () => {
  it.each([
    ["strength", "force", "break", "brace"],
    ["cardio", "rhythm", "rush", "pace"],
    ["steps", "step", "dash", "brake"],
  ])("does not lose %s mastery to a changed plan or a missing week", (kind, style, one, two) => {
    let s = move(initial(), "plan", { plan: { ...plan, kind } });
    const session = kind === "steps" ? { worn: true, steps: 12 } :
      { worn: true, workouts: [{ activity: kind, kind: kind as "strength" | "cardio", minutes: 10 }] };
    s = liveDay(s, session);
    for (let i = 0; i < 6; i++) s = liveDay(s, { worn: false });
    s = liveDay(s, session);
    s = move(s, "plan", { plan });
    expect(s.world.pond?.lessons).toMatchObject([{ style, days: 2 }]);
    for (const signature of [one, two]) {
      s = move(s, "equip", { choice: signature });
      s = move(s, "spar", { choice: "shell/" + signature });
      expect(s.world.pond?.report).toMatchObject({ move: signature, borrowed: false, learned: "2026-03-09" });
      expect(s.world.pond?.report?.turns).toBeGreaterThan(0);
    }
    expect(() => move(s, "spar", { choice: "shell/" + two + "/x" })).toThrow();
    expect(() => move(s, "spar", { choice: "shell/" + two, revision: 1 })).toThrow();
  });


  it("keeps a partial walk below the minimum without awarding a lesson or counting it twice", () => {
    let s = move(initial(), "plan", { plan });
    expect(() => move(s, "finish", { choice: "walk", amount: 10 })).toThrow();
    s = move(s, "finish", { choice: "walk", amount: 3 });
    expect(s.world.pond?.outings).toBe(0);
    expect(() => move(s, "health", { choice: "walk", amount: 12 })).toThrow();
    s = liveDay(s, walk(12));
    expect(s.world.pond?.records[0]).toMatchObject({ amount: 3, source: "closed", short: true });
    expect(s.world.pond?.misses ?? []).toEqual([]);
    expect(s.world.pond?.lessons).toEqual([]);
  });

  it("remembers two distinct full days and fights real, repeatable bouts", () => {
    let s = move(initial(), "plan", { plan });
    expect(() => move(s, "equip", { choice: "brake" })).toThrow();
    s = move(s, "spar", { choice: "strike/brake" });
    expect(s.world.pond?.report?.borrowed).toBe(true);
    s = move(s, "health", { choice: "walk", amount: 8 });
    s = move(s, "close");
    s = liveDay(s, walk(12));
    expect(s.world.pond?.lessons).toEqual([]);
    s = move(s, "health", { choice: "walk", amount: 7 });
    s = liveDay(s, walk(12));
    expect(s.world.pond?.lessons?.[0]?.days).toBe(1);
    s = liveDay(s, walk(10));
    expect(s.world.pond?.lessons?.[0]).toMatchObject({ first: "2026-03-03", learned: "2026-03-04", days: 2 });
    expect(() => move(s, "equip", { choice: "pace" })).toThrow();
    s = move(s, "equip", { choice: "brake" });
    const practice = move(s, "spar", { choice: "strike/brake" });
    const result = practice.world.pond?.report;
    expect(result).toMatchObject({ borrowed: false, learned: "2026-03-04", opening: "attack" });
    expect(result!.blocked).toBeGreaterThan(0);
    expect(move(practice, "spar", { choice: "strike/brake" }).world.pond?.report).toEqual(result);
    const shell = move(practice, "spar", { choice: "shell/brake" });
    expect(shell.world.pond?.report).toMatchObject({ opening: "shield", blocked: 0, bonus: 0 });
    expect(liveDay(shell, walk(2)).world.pond?.report).toMatchObject({ foe: "trial", move: "brake" });
    expect(move(shell, "unequip").world.pond?.equipped).toBeUndefined();
  });

  it("does not confuse absent readings with a missed appointment or count a manual day twice", () => {
    let s = move(initial(), "plan", { plan });
    s = move(s, "manual", { choice: "walk", amount: 14 });
    expect(s.world.pond?.lessons).toEqual([]);
    s = liveDay(s, walk(10));
    expect(s.world.pond?.lessons?.[0]?.days).toBe(1);
    s = liveDay(s, { worn: false });
    s = liveDay(s, { worn: true });
    s = liveDay(s, walk(3));
    expect(s.world.pond?.misses?.map(m => m.date)).toEqual(["2026-03-05"]);
    s = move(s, "skip");
    s = liveDay(s, walk(3));
    expect(s.world.pond?.misses).toHaveLength(1);
  });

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
