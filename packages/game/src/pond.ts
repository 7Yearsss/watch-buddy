import { type DailyHealth } from "@pulseling/engine";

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

export interface Pond {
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

// One milestone per local day, even when both devices and the nightly sync report it.
// A full-length session can upgrade a short one without advancing the story again.
function record(pond: Pond, date: string, amount: number, source: string) {
  const plan = pond.plan;
  if (!plan || !scheduled(pond, date) || amount < plan.minimum) return false;
  const previous = pond.records.find(r => r.date === date);
  if (previous && (previous.kind !== plan.kind || previous.amount >= amount || previous.source === "manual")) return false;
  if (previous) {
    previous.amount = amount;
    previous.short = amount < previous.target;
  } else {
    pond.records.unshift({ date, kind: plan.kind, amount, target: plan.target, source, short: amount < plan.target });
    pond.records.sort((a, b) => b.date.localeCompare(a.date));
    pond.records.length = Math.min(56, pond.records.length);
    pond.outings++;
  }
  pond.revision++;
  return true;
}

export function settlePond(pond: Pond, day: DailyHealth) {
  const plan = pond.plan;
  if (!plan) return;
  const amount = plan.kind === "steps" ? day.steps ?? 0 :
    Math.max(0, ...(day.workouts ?? []).filter(w => w.kind === plan.kind).map(w => w.minutes));
  record(pond, day.date, Math.floor(amount), "health");
}

export function updatePond(pond: Pond, cmd: PondCommand, date: string, resting: boolean): boolean {
  if (cmd.date !== date || cmd.revision !== pond.revision) return false;
  const value = cmd.choice ?? "";
  switch (cmd.op) {
    case "plan": {
      const p = cmd.plan;
      if (!p || !["steps", "walk", "strength", "cardio", "interval", "other"].includes(p.kind)
          || p.minimum > p.target || !p.weekdays.length || new Set(p.weekdays).size !== p.weekdays.length
          || p.target > (p.kind === "steps" ? 100000 : 360)) return false;
      pond.plan = p;
      pond.since = date;
      break;
    }
    case "skip":
      if (pond.records.some(r => r.date === date)) return false;
      pond.skip = date;
      break;
    case "resume":
      delete pond.skip;
      break;
    case "manual":
    case "health":
      if (resting || cmd.amount === undefined || cmd.choice !== pond.plan?.kind) return false;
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
