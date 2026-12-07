/**
 * The room inside the tent (docs/design/28): furniture bought with heartbeat beans, owned by the account, and put
 * wherever the player likes inside the room. The sizes are those of the sprites in the world's element sheet;
 * positions are room pixels (the room is 128 × 176; the wall is the top 80). A floor piece's point is the middle
 * of its base, a wall piece's is its middle.
 */

export interface Furniture {
  id: string;
  w: number;
  h: number;
  /** In heartbeat beans. */
  price: number;
  /** The world stage it opens at. */
  stage: number;
  /** Hangs on the wall (frames, curtains). */
  wall?: boolean;
  /** Lies on the floor (a rug): anything may stand on it, and it never blocks. */
  flat?: boolean;
}

export const FURNITURE: Furniture[] = [
  // what every room starts with
  { id: "f_plant", w: 16, h: 32, price: 20, stage: 0 },
  { id: "f_stool", w: 16, h: 12, price: 15, stage: 0 },
  { id: "f_rug", w: 47, h: 48, price: 30, stage: 0, flat: true },
  { id: "f_pouf", w: 14, h: 13, price: 18, stage: 0 },
  { id: "f_armchair", w: 15, h: 14, price: 30, stage: 0 },
  { id: "f_pot", w: 16, h: 15, price: 15, stage: 0 },
  { id: "f_vase", w: 14, h: 15, price: 25, stage: 0 },
  { id: "f_table", w: 16, h: 15, price: 30, stage: 0 },
  { id: "f_frame", w: 14, h: 11, price: 25, stage: 0, wall: true },
  { id: "f_picture", w: 14, h: 6, price: 20, stage: 0, wall: true },
  { id: "f_wreath", w: 9, h: 7, price: 15, stage: 0, wall: true },
  { id: "f_chest", w: 16, h: 15, price: 40, stage: 1 },
  { id: "f_drawers", w: 16, h: 15, price: 35, stage: 1 },
  { id: "f_dresser", w: 16, h: 23, price: 50, stage: 1 },
  { id: "f_cabinet", w: 16, h: 24, price: 50, stage: 1 },
  { id: "f_crate", w: 14, h: 12, price: 45, stage: 1 },
  { id: "f_lamp", w: 14, h: 29, price: 60, stage: 1 },
  { id: "f_curtain", w: 32, h: 11, price: 40, stage: 1, wall: true },
  { id: "f_wardrobe", w: 14, h: 27, price: 70, stage: 2 },
  { id: "f_bookcase", w: 16, h: 32, price: 90, stage: 2 },
  { id: "f_shelves", w: 16, h: 32, price: 80, stage: 2 },
  { id: "f_screen", w: 14, h: 30, price: 100, stage: 2 },
  { id: "f_sofa", w: 27, h: 20, price: 120, stage: 3 },
];

export const furnitureOf = (id: string) => FURNITURE.find((f) => f.id === id);

/** What a room starts with, and where (what the room had before it could be changed). */
export const STARTER_ROOM: { item: string; x: number; y: number }[] = [
  { item: "f_plant", x: 48, y: 80 },
  { item: "f_stool", x: 76, y: 138 },
  { item: "f_rug", x: 68, y: 168 },
];

/** How many pieces fit: a bigger world has a bigger room. */
export const ROOM_BASE_SLOTS = 5;
export const ROOM_MAX_SLOTS = 12;
export const roomSlots = (stage: number) => Math.min(ROOM_MAX_SLOTS, ROOM_BASE_SLOTS + Math.max(0, stage));
/** The most of one piece an account can own. */
export const FURNITURE_EACH_MAX = 9;

export interface Rect { x: number; y: number; w: number; h: number }

/** What the pieces that do something take up, with the floor in front of them the pet walks to. Nothing may stand here. */
export const ROOM_BLOCKS: Rect[] = [
  { x: 96, y: 40, w: 28, h: 60 }, // door
  { x: 84, y: 64, w: 14, h: 32 }, // letter box
  { x: 4, y: 34, w: 36, h: 68 }, // shelf
  { x: 2, y: 108, w: 52, h: 28 }, // bed
  { x: 86, y: 96, w: 38, h: 48 }, // desk
  { x: 2, y: 138, w: 38, h: 36 }, // stove
];
/** The window and the wall strip over it (wall pieces keep clear of it). */
export const ROOM_WINDOW: Rect = { x: 58, y: 18, w: 24, h: 30 };
/** Where a floor piece's base may be, and where a wall piece may hang. */
export const ROOM_FLOOR = { minX: 6, maxX: 122, minY: 84, maxY: 172 };
export const ROOM_WALL = { minX: 6, maxX: 122, minY: 22, maxY: 78 };

/** The rectangle a piece takes up at (x, y). */
export function footprint(f: Furniture, x: number, y: number): Rect {
  return f.wall ? { x: x - f.w / 2, y: y - f.h / 2, w: f.w, h: f.h } : { x: x - f.w / 2, y: y - f.h, w: f.w, h: f.h };
}

const touches = (a: Rect, b: Rect) => a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h;

/** Whether a piece may stand at (x, y): inside the room's floor (or wall) and clear of the pieces that do something. */
export function fits(f: Furniture, x: number, y: number): boolean {
  const r = footprint(f, x, y);
  if (f.flat) return r.x >= 3 && r.x + r.w <= 125 && r.y >= 84 && r.y + r.h <= 174;
  if (f.wall) {
    if (r.x < ROOM_WALL.minX || r.x + r.w > ROOM_WALL.maxX || r.y < ROOM_WALL.minY || r.y + r.h > ROOM_WALL.maxY) return false;
    return !touches(r, ROOM_WINDOW) && !ROOM_BLOCKS.some((b) => touches(r, b));
  }
  if (r.x < ROOM_FLOOR.minX || r.x + r.w > ROOM_FLOOR.maxX || y < ROOM_FLOOR.minY || y > ROOM_FLOOR.maxY) return false;
  return !ROOM_BLOCKS.some((b) => touches(r, b));
}

/**
 * What some pieces do (docs/design/28, board ㉔): only mood, needs and finds, never power. The pet uses them on its own.
 * Soft pieces keep its mood up, green ones keep it clean, the table and cabinet keep it fed (each slows that need's
 * drop), and storage pieces turn up one more mound to dig each day. The rest only look nice. Of one kind only the
 * first two standing count.
 */
export type CareKind = "full" | "clean" | "mood" | "find";
export const FURNITURE_CARE: Partial<Record<string, CareKind>> = {
  f_sofa: "mood", f_armchair: "mood", f_pouf: "mood", f_lamp: "mood",
  f_plant: "clean", f_screen: "clean", f_dresser: "clean",
  f_table: "full", f_cabinet: "full",
  f_chest: "find", f_crate: "find", f_bookcase: "find", f_shelves: "find",
};
export const CARE_COUNTS = 2;
/** Each counting piece slows its need's drop by this much (two: 30%). */
export const CARE_SLOW = 0.15;

/** For each kind, the pieces standing that count (at most two), in the order they were put down. */
export function roomCare(room: { item: string }[]): Record<CareKind, string[]> {
  const out: Record<CareKind, string[]> = { full: [], clean: [], mood: [], find: [] };
  for (const p of room) {
    const k = FURNITURE_CARE[p.item];
    if (k && out[k].length < CARE_COUNTS) out[k].push(p.item);
  }
  return out;
}
