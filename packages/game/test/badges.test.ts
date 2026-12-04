import { describe, expect, it } from "vitest";
import { badges, createGame, liveDay, TOPPERS } from "../src";

describe("secret badges", () => {
  it("are found by doing them: a 20K day, a week of good sleep, 100 flights", () => {
    let s = createGame({ userId: "u", starter: "fire", installDate: "2026-03-01", history: [] });
    const secret = () => Object.fromEntries(badges(s).filter((b) => b.hidden).map((b) => [b.id, b.progress]));
    expect(Object.values(secret()).every((p) => p < 1)).toBe(true);
    for (let i = 0; i < 8; i++) s = liveDay(s, { worn: true, steps: i === 3 ? 21000 : 7000, sleepMinutes: 470, flightsClimbed: 14, standHours: 9 });
    const now = secret();
    expect(now["twenty-k"]).toBe(1);
    expect(now["good-sleep-week"]).toBe(1);
    expect(now["climber"]).toBe(1); // 8 × 14 flights
    expect(now["half-marathon"]).toBe(0);
  });
});

describe("healthy-habit and collecting badges", () => {
  const fresh = () => createGame({ userId: "habits", starter: "grass", installDate: "2026-03-01", history: [] });
  const progress = (s: ReturnType<typeof fresh>) => Object.fromEntries(badges(s).map((b) => [b.id, b]));

  it("early-bird: seven nights asleep by 23:00 (any order); a later bedtime doesn't count", () => {
    let s = fresh();
    for (let i = 0; i < 6; i++) s = liveDay(s, { worn: true, steps: 6000, sleepMinutes: 450, bedtimeMinutes: -75 });
    s = liveDay(s, { worn: true, steps: 6000, sleepMinutes: 420, bedtimeMinutes: -30 }); // 23:30: no
    s = liveDay(s, { worn: true, steps: 6000, sleepMinutes: 450, bedtimeMinutes: -61 });
    expect(progress(s)["early-bird"]!.have).toBe(7);
    expect(progress(s)["early-bird"]!.progress).toBe(1);
    expect(progress(s)["early-bird"]!.hidden).toBe(true);
  });

  it("weekend-walker: 8000+ steps on eight Saturdays or Sundays; weekdays don't count", () => {
    let s = fresh(); // 2026-03-01 is a Sunday
    let weekendDays = 0;
    while (weekendDays < 7) {
      const day = new Date(`${s.today}T00:00:00Z`).getUTCDay();
      if (day === 0 || day === 6) weekendDays++;
      s = liveDay(s, { worn: true, steps: 9000, sleepMinutes: 440 });
    }
    expect(progress(s)["weekend-walker"]!.have).toBe(7);
    expect(progress(s)["weekend-walker"]!.progress).toBeLessThan(1);
    // A quiet weekend day doesn't count; the next walked one does.
    while (![0, 6].includes(new Date(`${s.today}T00:00:00Z`).getUTCDay())) s = liveDay(s, { worn: true, steps: 9000 });
    s = liveDay(s, { worn: true, steps: 3000 });
    expect(progress(s)["weekend-walker"]!.have).toBe(7);
    while (![0, 6].includes(new Date(`${s.today}T00:00:00Z`).getUTCDay())) s = liveDay(s, { worn: true, steps: 9000 });
    s = liveDay(s, { worn: true, steps: 8000 });
    expect(progress(s)["weekend-walker"]!.progress).toBe(1);
  });

  it("shiny-hunter: catching a shiny, not just seeing one", () => {
    const s = fresh();
    expect(progress({ ...s, dex: { a: { seen: "2026-03-02", shiny: true } } })["shiny-hunter"]!.progress).toBe(0);
    expect(progress({ ...s, dex: { a: { seen: "2026-03-02", captured: "2026-03-02", shiny: true } } })["shiny-hunter"]!.progress).toBe(1);
  });

  it("keepsakes: twenty different things in the collection book (doubles count once)", () => {
    const s = fresh();
    const items = (n: number) => Object.fromEntries(Array.from({ length: n }, (_, i) => [`item-${i}`, 2]));
    expect(progress({ ...s, collection: items(19) })["keepsakes"]!.progress).toBeLessThan(1);
    expect(progress({ ...s, collection: { ...items(19), gone: 0 } })["keepsakes"]!.have).toBe(19);
    const done = progress({ ...s, collection: items(20) })["keepsakes"]!;
    expect(done.progress).toBe(1);
    expect(done.hidden).toBeUndefined();
  });

  it("the new toppers go on the end, so toppers already unlocked stay the same", () => {
    expect(TOPPERS.slice(0, 8)).toEqual(["leaf", "flower", "bow", "star", "party", "crown", "halo", "antenna"]);
    expect(TOPPERS.slice(8)).toEqual(["sun-visor", "nightcap", "flower-crown", "detective"]);
  });
});
