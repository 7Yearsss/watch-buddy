import { describe, expect, it } from "vitest";
import { createGame, liveDay, t } from "../src";

describe("time capsule letter", () => {
  it("on day 30 a letter looks back over everything, once, in both languages", () => {
    let s = createGame({ userId: "u", starter: "grass", installDate: "2026-03-01", history: [] });
    for (let i = 0; i < 32; i++) s = liveDay(s, { worn: true, steps: i === 5 ? 18000 : 8000, sleepMinutes: 450, cardioMinutes: 25, standHours: 10 });
    const capsules = s.letters.filter((l) => t(l.text, "zh").includes("还记得吗"));
    expect(capsules).toHaveLength(1);
    const zh = t(capsules[0]!.text, "zh");
    expect(zh).toContain("30 天");
    expect(zh).toContain("18,000");
    expect(t(capsules[0]!.text, "en")).toContain("Remember?");
    expect(new Set(s.letters.map((l) => l.date)).size).toBe(s.letters.length);
  });
});
