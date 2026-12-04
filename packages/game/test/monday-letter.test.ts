import { describe, expect, it } from "vitest";
import { addDays, PERSONALITIES, type DailyHealth } from "@pulseling/engine";
import { CATALOGS, createGame, liveDay, mondayLetter, t, type GameState, type Locale } from "../src";

const isMonday = (date: string) => new Date(`${date}T00:00:00Z`).getUTCDay() === 1;
const plain = { worn: true, steps: 6000, sleepMinutes: 360, standHours: 10 } as const;

/** Live `n` days; `input(date)` gives each day's data. */
function live(installDate: string, n: number, input: (date: string) => Omit<DailyHealth, "date">): GameState {
  let s = createGame({ userId: "monday", starter: "grass", installDate, history: [] });
  for (let i = 0; i < n; i++) s = liveDay(s, input(s.today));
  return s;
}

/** Monday look-backs only (a first-week boss can also write on a Monday). */
const mondayLetters = (s: GameState) => s.letters.filter((l) => isMonday(l.date) && /Last week you wore me/.test(t(l.text, "en")));

describe("Monday letter", () => {
  // 2026-03-02 is a Monday.
  it("arrives on Monday mornings once a full week has been lived, one letter a day", () => {
    const s = live("2026-03-02", 21, () => plain);
    expect(mondayLetters(s).map((l) => l.date).sort()).toEqual(["2026-03-09", "2026-03-16", "2026-03-23"]);
    expect(new Set(s.letters.map((l) => l.date)).size).toBe(s.letters.length);
  });

  it("tells last week's story: days worn, best day, good nights, growth", () => {
    // Last week (Mon 3-9 … Sun 3-15): worn 5 days, Wednesday the big one, 3 good nights.
    const s = live("2026-03-02", 14, (date) => {
      if (date < "2026-03-09") return plain;
      if (date === "2026-03-10" || date === "2026-03-14") return { worn: false };
      return { ...plain, steps: date === "2026-03-11" ? 15432 : 5000, sleepMinutes: ["2026-03-09", "2026-03-12", "2026-03-15"].includes(date) ? 480 : 360 };
    });
    const letter = s.letters.find((l) => l.date === "2026-03-16")!;
    expect(letter).toBeDefined();
    const zh = t(letter.text, "zh");
    const en = t(letter.text, "en");
    expect(zh).toContain("上周有 5 天");
    expect(zh).toContain("周三，15,432 步");
    expect(zh).toContain("有 3 个晚上");
    expect(zh).toMatch(/我长了 [\d,]+ 点成长值/);
    expect(en).toContain("Last week you wore me on 5 days.");
    expect(en).toContain("Your best day was Wednesday: 15,432 steps.");
    expect(en).toContain("You had 3 good nights' sleep.");
    // 3–5 short lines, never about what didn't happen.
    const n = zh.split("\n").length;
    expect(n).toBeGreaterThanOrEqual(3);
    expect(n).toBeLessThanOrEqual(5);
    expect(en).not.toMatch(/miss|didn't|only|should|fail/i);
  });

  it("says 'every day' for a full week, and leaves good nights out when there were none", () => {
    const s = live("2026-03-02", 7, () => plain);
    const en = t(s.letters.find((l) => l.date === "2026-03-09")!.text, "en");
    expect(en).toContain("every single day");
    expect(en).not.toContain("good night");
  });

  it("skips the first week (no full week yet)", () => {
    // Installed on a Tuesday: the first Monday is day 6.
    const s = live("2026-03-03", 7, () => plain);
    expect(s.today).toBe("2026-03-10");
    expect(mondayLetters(s)).toHaveLength(0);
    // The next Monday, with a full week behind it, brings one.
    const later = live("2026-03-03", 13, () => plain);
    expect(mondayLetters(later).map((l) => l.date)).toEqual(["2026-03-16"]);
  });

  it("skips a week when no day was worn", () => {
    const s = live("2026-03-02", 14, (date) => (date >= "2026-03-09" ? { worn: false } : plain));
    expect(mondayLetters(s).map((l) => l.date)).toEqual(["2026-03-09"]);
  });

  it("gives way to a capsule letter on the same morning", () => {
    // Installed so that day 30 together is Monday 2026-04-06.
    const install = addDays("2026-04-06", -30);
    const s = live(install, 31, () => plain);
    const monday = s.letters.filter((l) => l.date === "2026-04-06");
    expect(monday).toHaveLength(1);
    expect(t(monday[0]!.text, "en")).toContain("Remember?");
    expect(t(monday[0]!.text, "en")).not.toContain("Last week you wore me");
  });

  it("renders in every personality and language with no gaps", () => {
    const days = Array.from({ length: 7 }, (_, i) => ({ date: addDays("2026-03-09", i), ...plain, sleepMinutes: 450 }));
    for (const personality of PERSONALITIES) {
      const m = mondayLetter({ personality, days, growth: 42.4, captures: ["sprout"], found: 2 })!;
      for (const locale of Object.keys(CATALOGS) as Locale[]) {
        const text = t(m, locale);
        expect(text, `${personality} ${locale}`).not.toMatch(/\{\w+|undefined|NaN|\[object|letter\.|species\./);
        expect(text.split("\n")).toHaveLength(5);
      }
    }
    expect(mondayLetter({ personality: "genki", days: days.map((d) => ({ date: d.date, worn: false })), growth: 0, captures: [], found: 0 })).toBeNull();
  });
});
