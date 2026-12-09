import { describe, expect, it } from "vitest";
import { dayBeans, dayVisits, LURE_ITEMS, LIKES, WILD_ROSTER } from "../src";

const base = { userId: "u1", date: "2026-12-06", echoes: {}, weekly: 0 };

describe("lure visits", () => {
  it("are the same for the same day and differ across days", () => {
    const input = { ...base, spots: { fire: ["onigiri", "pot"], pond: ["fish"] } };
    expect(dayVisits(input)).toEqual(dayVisits(input));
    const days = new Set(Array.from({ length: 20 }, (_, i) => JSON.stringify(dayVisits({ ...input, date: `2026-12-${String(i + 1).padStart(2, "0")}` }))));
    expect(days.size).toBeGreaterThan(5);
  });

  it("come only where something is out, and eat the food that's there", () => {
    expect(dayVisits({ ...base, spots: {} })).toEqual([]);
    for (let d = 1; d <= 30; d++) {
      const v = dayVisits({ ...base, date: `2026-11-${String(d).padStart(2, "0")}`, spots: { pond: ["fish"] } });
      expect(v.every((x) => x.spot === "pond")).toBe(true);
      expect(v.filter((x) => x.ate === "fish").length).toBeLessThanOrEqual(1);
    }
  });

  it("bring rare ones only with their thing at their place and the body above usual", () => {
    const rare = new Set(WILD_ROSTER.filter((s) => s.rarity !== "common").map((s) => s.id));
    for (let d = 1; d <= 60; d++) {
      const date = `2026-10-${String((d % 28) + 1).padStart(2, "0")}-${d}`;
      expect(dayVisits({ ...base, date, spots: { fire: ["pot"] } }).some((v) => rare.has(v.species))).toBe(false);
    }
    const hot = Array.from({ length: 80 }, (_, d) => dayVisits({ ...base, date: `x${d}`, spots: { fire: ["pot"] }, echoes: { fire: 0.6, fighting: 0.3 } })).flat();
    expect(hot.some((v) => v.species === "cinderfox")).toBe(true);
  });

  it("know every species and item they refer to", () => {
    for (const sp of WILD_ROSTER) expect(LIKES[sp.id]).toBeDefined();
    for (const l of Object.values(LIKES)) for (const i of l.items) expect(LURE_ITEMS.some((x) => x.id === i)).toBe(true);
  });
});

describe("heartbeat beans", () => {
  it("come from steps (capped), sleep and a workout", () => {
    expect(dayBeans({ steps: 8400 })).toBe(8);
    expect(dayBeans({ steps: 40000, sleepMinutes: 450, cardioMinutes: 25 })).toBe(25);
  });

  it("a befriended resident drops in some days, without changing the rest of the draw", () => {
    const days = Array.from({ length: 60 }, (_, i) => `2026-10-${String((i % 28) + 1).padStart(2, "0")}-${i}`);
    let came = 0;
    for (const date of days) {
      const input = { userId: "u1", date, spots: { pond: ["fish"] }, echoes: {}, weekly: 0.5 };
      const without = dayVisits(input);
      const withF = dayVisits({ ...input, friends: ["capybara"] });
      const f = withF.filter((v) => v.species === "capybara");
      expect(withF.filter((v) => v.species !== "capybara")).toEqual(without);
      if (f.length) came++;
      expect(dayVisits({ ...input, spots: {}, friends: [] })).toEqual([]);
    }
    expect(came).toBeGreaterThan(8);
    expect(came).toBeLessThan(40);
  });

  it("someone from a place comes for its keepsake and takes it, without changing the rest of the draw", () => {
    let came = 0;
    for (let i = 0; i < 40; i++) {
      const input = { ...base, date: `2026-11-${i}`, spots: { pond: ["fish", "shell"] } };
      const without = dayVisits(input);
      const withK = dayVisits({ ...input, keepsakes: { shell: ["dolphin", "wavedolphin"] } });
      const k = withK.filter((v) => v.took);
      expect(withK.filter((v) => !v.took)).toEqual(without);
      for (const v of k) {
        expect(v.took).toBe("shell");
        expect(["dolphin", "wavedolphin"]).toContain(v.species);
      }
      expect(k.length).toBeLessThanOrEqual(1);
      came += k.length;
      // Nobody from the seaside yet: the shell just sits there.
      expect(dayVisits({ ...input, keepsakes: {} }).some((v) => v.took)).toBe(false);
    }
    expect(came).toBeGreaterThan(12);
    expect(came).toBeLessThan(36);
  });

  it("an eaten acorn isn't also taken home", () => {
    for (let i = 0; i < 40; i++) {
      const v = dayVisits({ ...base, date: `2026-11-${i}`, spots: { rock: ["acorn"] }, keepsakes: { acorn: ["squirrel"] } });
      expect(v.filter((x) => x.ate === "acorn" || x.took === "acorn").length).toBeLessThanOrEqual(1);
    }
  });
});
