import { describe, expect, it } from "vitest";
import { createGame, liveDay, QUIET_MORNINGS, type GameState } from "../src";

// docs/design/56 §2: a run of mornings with nothing new and nothing that changes tomorrow stays short.
// Before the guarantee the longest run was a median 6 and up to 13 mornings in this setup.
describe("the morning guarantee", () => {
  it("keeps the quiet run to about QUIET_MORNINGS across many players and two months", () => {
    const longest: number[] = [];
    for (let u = 0; u < 30; u++) {
      let s: GameState = createGame({ userId: `quiet-${u}`, starter: "grass", installDate: "2026-03-01", history: [] });
      let most = 0;
      for (let d = 0; d < 60; d++) {
        s = liveDay(s, { worn: true, steps: 4000 + ((u * 37 + d * 101) % 9000), sleepMinutes: 420 });
        most = Math.max(most, s.quietMornings ?? 0);
      }
      longest.push(most);
    }
    longest.sort((a, b) => a - b);
    expect(longest[15]).toBeLessThanOrEqual(QUIET_MORNINGS);
    expect(longest[29]).toBeLessThanOrEqual(QUIET_MORNINGS + 1);
  });
});
