import { describe, expect, it } from "vitest";
import { addDays } from "@pulseling/engine";
import { adoptPartner, createGame, liveDay, partnerChoices, swapPartner } from "../src";

describe("second companion", () => {
  it("unlocks after 30 active days, grows on the same days, swaps to the front", () => {
    let s = createGame({ userId: "u", starter: "fire", installDate: "2026-03-01", history: [] });
    expect(partnerChoices(s)).toEqual([]);
    for (let i = 0; i < 31; i++) s = liveDay(s, { worn: true, steps: 9000, sleepMinutes: 450, cardioMinutes: 30, standHours: 11 });
    expect(s.pet.activeDays).toBeGreaterThanOrEqual(30);
    expect(partnerChoices(s)).toEqual(["grass", "water"]);
    expect(adoptPartner(s, "fire")).toBe(s); // not your first pet's type
    s = adoptPartner(s, "water");
    expect(s.partner?.starter).toBe("water");
    expect(partnerChoices(s)).toEqual([]);
    const before = s.partner!.totalGrowth;
    s = liveDay(s, { worn: true, steps: 9000, sleepMinutes: 450, cardioMinutes: 30, standHours: 11 });
    expect(s.partner!.totalGrowth).toBeGreaterThan(before);
    const main = s.pet.starter;
    s = swapPartner(s);
    expect(s.pet.starter).toBe("water");
    expect(s.partner!.starter).toBe(main);
    expect(addDays("2026-03-01", 32)).toBe(s.today);
  });
});
