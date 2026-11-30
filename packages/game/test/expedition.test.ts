import { describe, expect, it } from "vitest";
import { expeditionFor } from "../src";

const day = (x: Record<string, number>) => ({ date: "2026-03-01", worn: true, ...x }) as never;

describe("expeditions", () => {
  it("needs a 10-minute workout; the longest kind picks the place; minutes pick the keepsake", () => {
    expect(expeditionFor(day({ cardioMinutes: 8 }))).toBeNull();
    expect(expeditionFor(day({ cardioMinutes: 12, strengthMinutes: 40 }))).toMatchObject({ place: "rock-camp", tier: 2, item: "climbing-rope" });
    expect(expeditionFor(day({ intervalMinutes: 75 }))).toMatchObject({ place: "thunder-peak", tier: 3 });
    expect(expeditionFor({ date: "2026-03-01", worn: false, cardioMinutes: 50 } as never)).toBeNull();
  });
});
