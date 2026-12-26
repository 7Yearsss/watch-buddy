import { type Signature, type DailyHealth } from "@pulseling/engine";

export interface PondPlan {
  kind: string;
  target: number;
  minimum: number;
  weekdays: number[];
  hour: number;
}

export interface PondRecord {
  date: string;
  kind: string;
  target: number;
  amount: number;
  source: string;
  short: boolean;
}

export interface Lesson {
  style: string;
  first: string;
  learned?: string;
  days: number;
  last: string;
}

export interface SparReport {
  move: string;
  foe: string;
  date: string;
  won: boolean;
  turns: number;
  hp: number;
  enemy: number;
  blocked: number;
  bonus: number;
  opening: string;
  learned?: string;
  shields: number;
  borrowed: boolean;
}

export interface Pond {
  bond?: import("./partnerDuel").Bond;
  duel?: import("./partnerDuel").Duel;
  lessons?: Lesson[];
  equipped?: Signature;
  report?: SparReport;
  misses?: { date: string; amount: number; target: number; kind: string }[];
  revision: number;
  plan?: PondPlan;
  since?: string;
  skip?: string;
  records: PondRecord[];
  outings: number;
  leaf?: string;
  rope?: string;
  dock?: string;
  boat?: string;
  deliveries: number;
}

export interface PondCommand {
  date: string;
  revision: number;
  op: string;
  choice?: string;
  amount?: number;
  plan?: PondPlan;
}

export const newPond = (): Pond => ({ revision: 0, records: [], outings: 0, deliveries: 0 });

function scheduled(pond: Pond, date: string) {
  const weekday = new Date(date + "T12:00Z").getUTCDay() || 7;
  return date >= (pond.since ?? "") && pond.skip !== date && pond.plan?.weekdays.includes(weekday);
}

const schools: Record<string, Signature[]> = {
  step: ["dash", "brake"], force: ["break", "brace"], rhythm: ["rush", "pace"],
};

export function school(kind: string) {
  if (kind === "strength") return "force";
  if (kind === "walk" || kind === "steps") return "step";
  return "rhythm";
}

export function canEquip(pond: Pond, move: string): move is Signature {
  return pond.lessons?.some(l => !!l.learned && schools[l.style]?.some(m => m === move)) ?? false;
}

// Keep the first two dates permanently, even after the rolling journal fills.
export function learn(pond: Pond) {
  const lessons = pond.lessons ??= [];
  for (const r of [...pond.records].reverse()) {
    if (r.short || r.source !== "health") continue;
    const style = school(r.kind);
    const lesson = lessons.find(l => l.style === style);
    if (!lesson) lessons.push({ style, first: r.date, last: r.date, days: 1 });
    else if (r.date > lesson.last) {
      lesson.last = r.date;
      lesson.days++;
      lesson.learned ??= r.date;
    }
  }
}

// One milestone per local day, even when both devices and the nightly sync report it.
// A full-length session can upgrade a short one without advancing the story again.
function record(pond: Pond, date: string, amount: number, source: string) {
  const plan = pond.plan;
  if (!plan || !scheduled(pond, date) || amount < (source === "closed" ? 1 : plan.minimum)) return false;
  const previous = pond.records.find(r => r.date === date);
  if (previous) {
    if (previous.kind !== plan.kind || previous.source === "closed") return false;
    if (previous.source === "health" && source === "manual") return false;
    const verified = previous.source === "manual" && source === "health" && amount >= previous.target;
    if (!verified && previous.amount >= amount) return false;
    previous.amount = amount;
    previous.source = source;
    previous.short = amount < previous.target;
  } else {
    pond.records.unshift({ date, kind: plan.kind, amount, target: plan.target, source, short: amount < plan.target });
    pond.records.sort((a, b) => b.date.localeCompare(a.date));
    pond.records.length = Math.min(56, pond.records.length);
    if (amount >= plan.minimum) pond.outings++;
  }
  if (pond.misses) pond.misses = pond.misses.filter(m => m.date !== date);
  learn(pond);
  pond.revision++;
  return true;
}

export function settlePond(pond: Pond, day: DailyHealth) {
  const plan = pond.plan;
  if (!plan) return;
  const amount = plan.kind === "steps" ? day.steps ?? 0 :
    Math.max(0, ...(day.workouts ?? []).filter(w => w.kind === plan.kind).map(w => w.minutes));
  if (!scheduled(pond, day.date)) return;
  record(pond, day.date, Math.floor(amount), "health");
  if (pond.records.some(r => r.date === day.date)) return;
  if (!day.worn || (plan.kind === "steps" ? day.steps == null : !amount)) return;
  const misses = pond.misses ??= [];
  if (misses.some(m => m.date === day.date)) return;
  misses.unshift({ date: day.date, kind: plan.kind, amount: Math.floor(amount), target: plan.target });
  misses.length = Math.min(14, misses.length);
  pond.revision++;
}

export function updatePond(pond: Pond, cmd: PondCommand, date: string, resting: boolean): boolean {
  if (cmd.date !== date || cmd.revision !== pond.revision) return false;
  const value = cmd.choice ?? "";
  switch (cmd.op) {
    case "equip":
      if (!canEquip(pond, value)) return false;
      pond.equipped = value;
      break;
    case "unequip":
      delete pond.equipped;
      break;
    case "plan": {
      const p = cmd.plan;
      if (!p || !["steps", "walk", "strength", "cardio", "interval", "other"].includes(p.kind)
          || p.minimum > p.target || !p.weekdays.length || new Set(p.weekdays).size !== p.weekdays.length
          || p.target > (p.kind === "steps" ? 100000 : 360)) return false;
      pond.plan = p;
      pond.since = date;
      break;
    }
    case "finish": {
      const plan = pond.plan;
      if (resting || !plan || cmd.choice !== plan.kind || !cmd.amount || cmd.amount >= plan.minimum
          || pond.records.some(r => r.date === date)) return false;
      return record(pond, date, cmd.amount, "closed");
    }
    case "close": {
      const r = pond.records.find(r => r.date === date);
      if (!r?.short || r.source !== "health") return false;
      r.source = "closed";
      break;
    }
    case "skip":
      if (pond.records.some(r => r.date === date) || !scheduled(pond, date)) return false;
      pond.skip = date;
      break;
    case "resume":
      if (pond.skip !== date) return false;
      delete pond.skip;
      break;
    case "manual":
    case "health":
      if (resting || !Number.isInteger(cmd.amount) || cmd.amount === undefined || cmd.amount > (pond.plan?.kind === "steps" ? 100000 : 360) || cmd.choice !== pond.plan?.kind) return false;
      return record(pond, date, cmd.amount, cmd.op);
    case "leaf":
      if (!pond.outings || pond.rope || !["wide", "curl"].includes(value)) return false;
      pond.leaf = value;
      break;
    case "rope":
      if (pond.outings < 2 || !pond.leaf || pond.rope || !["stern", "branch"].includes(value)) return false;
      pond.rope = value;
      break;
    case "dock":
      if (pond.outings < 3 || !pond.rope || pond.dock || !["inlet", "reeds"].includes(value)) return false;
      pond.dock = value;
      break;
    case "boat":
      if (!pond.leaf || !value.trim() || value.length > 24) return false;
      pond.boat = value.trim();
      break;
    case "deliver":
      if (!pond.dock || value !== (pond.deliveries % 2 ? "inlet" : "reeds")) return false;
      pond.deliveries++;
      break;
    default: return false;
  }
  pond.revision++;
  return true;
}
