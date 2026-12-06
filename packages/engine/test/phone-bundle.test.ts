import { readFileSync } from "node:fs";
import { join } from "node:path";
import { runInNewContext } from "node:vm";
import { describe, expect, it } from "vitest";
// @ts-expect-error: a plain .mjs script
import { bundle } from "../../../scripts/engine-phone.mjs";
import { dayEchoes, defaultConfig, type DailyHealth } from "../src";

const file = join(__dirname, "../../../apps/apple/iOS/Engine/engine.js");

const day = (date: string, steps: number, sleepMinutes: number): DailyHealth => ({
  date, worn: true, steps, sleepMinutes, activeEnergyKcal: steps / 25, standHours: 10, restingHr: 60, deepSleepRatio: 0.18,
});

describe("the phone's engine bundle", () => {
  it("is up to date with packages/engine (run pnpm engine:phone)", async () => {
    // Line endings aside (a Windows checkout turns them into CRLF).
    expect(readFileSync(file, "utf8").replace(/\r\n/g, "\n")).toBe(await bundle({ write: false }));
  });

  it("gives the same echoes as the server's settlement", () => {
    const history = Array.from({ length: 20 }, (_, i) => day(`2026-11-${String(i + 1).padStart(2, "0")}`, 6000 + (i % 5) * 900, 400 + (i % 3) * 30));
    const today = { ...day("2026-11-21", 11800, 470), cardioMinutes: 35 };
    const sandbox: { PulselingEngine?: { todayEchoes(a: string, b: string): string } } = {};
    runInNewContext(readFileSync(file, "utf8") + ";this.PulselingEngine = PulselingEngine;", sandbox);
    const phone = JSON.parse(sandbox.PulselingEngine!.todayEchoes(JSON.stringify(today), JSON.stringify(history)));
    expect(phone).toEqual(dayEchoes(today, history, defaultConfig));
    expect(Object.keys(phone).length).toBeGreaterThan(0);
  });
});
