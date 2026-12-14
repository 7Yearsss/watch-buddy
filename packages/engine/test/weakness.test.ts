import { describe, expect, it } from "vitest";
import {
  BEATS,
  counterEchoes,
  ECHO_TYPES,
  pickWeakness,
  type EchoType,
  WEAKNESS_BONUS,
  weaknessFill,
  weaknessMultiplier,
} from "../src";

const days = (echo: EchoType, v: number, n = 7) => Array.from({ length: n }, () => ({ echoes: { [echo]: v } }));

describe("weekly weakness", () => {
  it("every boss has a counter echo, and they really beat it", () => {
    for (const boss of ECHO_TYPES) {
      const c = counterEchoes(boss);
      expect(c.length).toBeGreaterThanOrEqual(1); // fighting is also beaten by dragon, which is no echo
      for (const t of c) expect(BEATS[t]).toContain(boss);
    }
  });

  it("picks the counter you did less of lately, and breaks ties the same way every time", () => {
    const [a, b] = counterEchoes("grass");
    const mixed = Array.from({ length: 7 }, () => ({ echoes: { [a!]: 0.6, [b!]: 0.1 } }));
    expect(pickWeakness("grass", mixed)).toBe(b);
    expect(pickWeakness("grass", [])).toBe(a);
  });

  it("the gauge is the week's mean score: a full gauge needs +50% every day, doing less costs nothing", () => {
    expect(weaknessFill("fire", days("fire", 1))).toBe(1);
    expect(weaknessFill("fire", days("fire", 0.5))).toBeCloseTo(0.5);
    expect(weaknessFill("fire", days("fire", -0.8))).toBe(0);
    expect(weaknessFill("fire", [])).toBe(0);
    // unworn days count as zero, not as missing from the average
    expect(weaknessFill("fire", days("fire", 1, 3))).toBeCloseTo(3 / 7);
  });

  it("adds damage only: ×1 empty, +15% full", () => {
    expect(weaknessMultiplier(0)).toBe(1);
    expect(weaknessMultiplier(1)).toBeCloseTo(1 + WEAKNESS_BONUS);
    expect(weaknessMultiplier(5)).toBeCloseTo(1 + WEAKNESS_BONUS);
    expect(weaknessMultiplier(-1)).toBe(1);
  });
});
