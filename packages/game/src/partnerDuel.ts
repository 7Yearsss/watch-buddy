import type { Signature } from "@pulseling/engine";
import type { Pond } from "./pond";

export type Care = "play" | "nest" | "sing";
export type Order = "jab" | "guard" | "charge" | "burst";
export interface Bond {
  days: number;
  last: string;
  favorite: Care;
  wish: Care;
  first: string;
  form?: Care;
  evolved?: string;
  play: number;
  nest: number;
  sing: number;
  wins: number;
  rivals: number;
  streak: number;
  bouts: number;
  answers?: number;
  previous?: Order;
}

export interface Duel {
  foe: number;
  turn: number;
  hp: number;
  enemy: number;
  energy: number;
  rage: number;
  intent: Order;
  form: Care;
  move?: Signature;
  used: boolean;
  done: boolean;
  won: boolean;
  log: { order: Order; rival: Order; dealt: number; taken: number; saved: number; gift: boolean; skill: boolean }[];
}

const activities: Care[] = ["play", "nest", "sing"];
const orders: Order[] = ["jab", "guard", "charge", "burst"];

export function request(date: string, starter: string, quiet: boolean) {
  const index = (Number(date.slice(-2)) + (starter === "water" ? 0 : starter === "grass" ? 1 : 2)) % 3;
  return quiet ? "nest" : activities[index]!;
}

// The first two visits leave room for different answers. A tie goes to today's choice.
// Once bonded, the favorite gesture is permanent. Later days add memories without resetting it.
export function visit(pond: Pond, date: string, choice: string, starter: string, quiet: boolean) {
  if (!activities.some(c => c === choice) || (pond.bond && pond.bond.last >= date)) return false;
  const care = choice as Care;
  const wish = request(date, starter, quiet);
  const b: Bond = pond.bond ??= {
    first: date, last: date, days: 0, play: 0, nest: 0, sing: 0, favorite: care, wish,
    wins: 0, rivals: 0, streak: 0, bouts: 0,
  };
  b.last = date;
  b.wish = wish;
  b.days++;
  b[care]++;
  if (wish === care) b.answers = (b.answers ?? 0) + 1;
  // Keep the previous preference if today's activity falls outside a tie for first.
  const most = Math.max(b.play, b.nest, b.sing);
  if (b[care] === most) b.favorite = care;
  if (!b.form && b.days >= 3) {
    b.form = b.favorite;
    b.evolved = date;
  }
  return true;
}

function intention(d: Duel, b: Bond): Order {
  if (d.rage >= 3) return "burst";
  // The cat studies the last order from your previous match. Full intention is always shown.
  const last = d.log.at(-1)?.order ?? b.previous;
  if (d.foe === 2 && last) {
    if (last === "guard") return "charge";
    if (last === "charge") return "jab";
    return "guard";
  }
  const pattern: Order[] = d.foe === 0
    ? ["jab", "jab", "charge", "guard", "jab"]
    : ["guard", "charge", "jab", "guard", "charge", "jab"];
  return pattern[(d.turn - 1) % pattern.length]!;
}

// A short, untimed duel. The foe commits before the player acts. The duel snapshots the
// form and equipped technique so late workout sync or changing loadout cannot rewrite a turn.
export function duel(pond: Pond, choice: string) {
  const b = pond.bond;
  if (!b) return false;
  const start = /^([0-2])(?:\/(play|nest|sing))?$/.exec(choice);
  if (start) {
    const foe = Number(start[1]);
    const form = (start[2] as Care | undefined) ?? b.form ?? b.favorite;
    // The first form always stays available. Three shared days of another gesture teach it too.
    if (form !== (b.form ?? b.favorite) && b[form] < 3) return false;
    if ((foe === 1 && !(b.rivals & 1)) || (foe === 2 && (b.rivals & 3) !== 3)) return false;
    if (pond.duel && !pond.duel.done) return false;
    const d: Duel = {
      foe, turn: 1, hp: 9, enemy: 8 + foe * 2, energy: 1, rage: 0,
      form, move: pond.equipped,
      intent: "jab", used: false, done: false, won: false, log: [],
    };
    d.intent = intention(d, b);
    pond.duel = d;
    return true;
  }

  const d = pond.duel;
  if (!d || d.done || !orders.some(o => o === choice) || (choice === "burst" && d.energy < 3)) return false;
  const order = choice as Order;
  const rival = d.intent;
  const hit = rival === "burst" ? 5 : rival === "jab" ? 3 : 0;
  const guarding = order === "guard";
  let dealt = order === "burst" ? 5 : order === "jab" ? 2 : 0;
  let taken = guarding ? 0 : hit;
  let gift = false;
  let skill = false;
  const guarded = guarding && hit > 0;
  if (guarded) dealt = 1;
  if (rival === "guard") {
    // An ordinary hit rebounds. A charged strike pierces but loses some force.
    if (order === "jab") taken += 2;
    dealt = order === "burst" ? 3 : 0;
  }

  d.energy = Math.min(3, d.energy + (order === "charge" ? 2 : guarded ? 1 : order === "burst" ? -3 : 0));
  d.rage = Math.min(3, d.rage + (rival === "charge" ? 2 : rival === "jab" ? 1 : rival === "burst" ? -3 : 0));
  if (!d.used) {
    if (d.form === "play" && order === "jab" && rival === "charge") { dealt += 2; gift = true; }
    if (d.form === "nest" && guarded) { dealt += 2; gift = true; }
    if (d.form === "sing" && order === "charge") { taken = 0; gift = true; }
    d.used = gift;
  }
  switch (d.move) {
    case "dash": if (d.turn === 1 && order === "jab") { dealt++; skill = true; } break;
    case "brake": if (d.turn === 1 && guarded) { dealt++; skill = true; } break;
    case "break": if (rival === "guard" && order === "burst") { dealt += 2; skill = true; } break;
    case "brace": if (d.turn <= 2 && taken > 0) { taken--; skill = true; } break;
    case "rush": if (d.turn <= 2 && order === "jab" && dealt) { dealt++; skill = true; } break;
    case "pace": if (d.turn === 3 && order === "burst") { dealt += 2; skill = true; } break;
  }

  d.hp = Math.max(0, d.hp - taken);
  d.enemy = Math.max(0, d.enemy - dealt);
  d.log.push({ order, rival, dealt, taken, saved: Math.max(0, hit - taken), gift, skill });
  d.done = d.hp === 0 || d.enemy === 0 || d.turn === 8;
  if (d.done) {
    d.won = d.hp > 0 && d.enemy === 0;
    b.previous = order;
    b.bouts++;
    if (d.won) {
      b.wins++;
      b.rivals |= 1 << d.foe;
    }
    b.streak = d.won ? b.streak + 1 : 0;
  } else {
    d.turn++;
    d.intent = intention(d, b);
  }
  return true;
}
