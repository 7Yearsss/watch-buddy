import { describe, expect, it } from "vitest";
import { createGame, digSpots, DIGS_PER_DAY, needDrift, needsAt, NEED_DRIFT, roomCare, worldAct, type GameState } from "../src";

const fresh = () => {
  const s: GameState = createGame({ userId: "care-1", starter: "fire", installDate: "2026-03-01", history: [] });
  s.world.beans = 500;
  return s;
};
const room = (...items: string[]) => items.map((item, i) => ({ id: i + 1, item, x: 20 + i * 10, y: 150 }));
/** Stand these pieces in the room (owned, as roomOf wants). */
const furnish = (s: GameState, ...items: string[]) => {
  s.world.room = room(...items);
  s.world.furniture = Object.fromEntries(items.map((i) => [i, 1]));
};

describe("what furniture does (docs/design/28, board ㉔)", () => {
  it("only the first two of a kind count, and decoration does nothing", () => {
    const c = roomCare(room("f_sofa", "f_pouf", "f_armchair", "f_vase", "f_table"));
    expect(c.mood).toEqual(["f_sofa", "f_pouf"]);
    expect(c.full).toEqual(["f_table"]);
    expect(c.clean).toEqual([]);
    expect(c.find).toEqual([]);
  });

  it("slows a need's drop by 15% a piece, 30% at most, and never touches anything else", () => {
    const s = fresh();
    furnish(s, "f_sofa", "f_pouf", "f_armchair", "f_table");
    const d = needDrift(s);
    expect(d.mood).toBeCloseTo(NEED_DRIFT.mood * 0.7);
    expect(d.full).toBeCloseTo(NEED_DRIFT.full * 0.85);
    expect(d.clean).toBeCloseTo(NEED_DRIFT.clean);
    const n = needsAt({ full: 80, clean: 80, mood: 80, at: 0, petted: 0 }, 10 * 3_600_000, d);
    expect(n.mood).toBeCloseTo(80 - NEED_DRIFT.mood * 0.7 * 10);
  });

  it("storage pieces turn up one more mound a day each, two at most", () => {
    const s = fresh();
    furnish(s);
    expect(digSpots(s)).toHaveLength(DIGS_PER_DAY);
    furnish(s, "f_chest", "f_crate", "f_bookcase");
    expect(digSpots(s)).toHaveLength(DIGS_PER_DAY + 2);
  });

  it("putting a piece down first settles the needs at the old room's rate", () => {
    let s = fresh();
    furnish(s);
    s.world.needs = { full: 80, clean: 80, mood: 80, at: 0, petted: 0 };
    s = worldAct(s, { action: "buy", item: "f_pouf" }, 10 * 3_600_000);
    s = worldAct(s, { action: "furnish", item: "f_pouf", x: 64, y: 125 }, 10 * 3_600_000);
    expect(s.world.needs!.at).toBe(10 * 3_600_000);
    expect(s.world.needs!.mood).toBe(Math.round(80 - NEED_DRIFT.mood * 10));
  });
});
