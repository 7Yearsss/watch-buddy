import { addDays, type DailyHealth } from "@pulseling/engine";

/**
 * Weekly challenge (docs/design/07 §2, 每周挑战): one theme a week, the same for everyone (so friends talk about it),
 * measured against the player's own usual (the median of their last 28 worn days), never an absolute bar. Four days
 * of the week that beat your usual open a chest: a keepsake and some growth. Optional: missing it changes nothing.
 */
export type ChallengeKind = "steps" | "stairs" | "early" | "stand" | "move" | "sleep";
export const CHALLENGE_KINDS: ChallengeKind[] = ["steps", "stairs", "early", "stand", "move", "sleep"];
export const CHALLENGE_GOAL = 4;
export const CHALLENGE_GROWTH = 20;
export const CHALLENGE_ITEMS: Record<ChallengeKind, string> = {
  steps: "trail-badge",
  stairs: "summit-flag",
  early: "night-cap",
  stand: "sun-dial",
  move: "medal",
  sleep: "pillow-star",
};

export interface Challenge {
  /** Monday of the challenge week. */
  week: string;
  kind: ChallengeKind;
  /** Days of this week that counted. */
  days: string[];
  /** The chest opened (on the morning after the fourth day). */
  done: boolean;
}

/** Monday of the week `date` is in. */
export function weekOf(date: string): string {
  const dow = new Date(`${date}T00:00:00Z`).getUTCDay(); // 0 = Sunday
  return addDays(date, dow === 0 ? -6 : 1 - dow);
}

/** This week's theme: by the week's number since a fixed Monday, so it's the same for everyone. */
export function challengeKind(week: string): ChallengeKind {
  const weeks = Math.round((Date.parse(`${week}T00:00:00Z`) - Date.parse("2026-01-05T00:00:00Z")) / (7 * 86_400_000));
  return CHALLENGE_KINDS[((weeks % CHALLENGE_KINDS.length) + CHALLENGE_KINDS.length) % CHALLENGE_KINDS.length]!;
}

const median = (xs: number[]) => {
  if (!xs.length) return undefined;
  const s = [...xs].sort((a, b) => a - b);
  return s[Math.floor(s.length / 2)]!;
};

/** Did this day beat the player's usual for this week's theme? `history` is the days before it. */
export function challengeMet(kind: ChallengeKind, day: DailyHealth, history: DailyHealth[]): boolean {
  if (!day.worn) return false;
  const past = history.filter((d) => d.worn).slice(-28);
  const usual = (pick: (d: DailyHealth) => number | undefined) => median(past.map(pick).filter((v): v is number => v !== undefined));
  const move = (d: DailyHealth) => (d.cardioMinutes ?? 0) + (d.strengthMinutes ?? 0) + (d.intervalMinutes ?? 0);
  switch (kind) {
    case "steps":
      return (day.steps ?? 0) >= Math.max(3000, (usual((d) => d.steps) ?? 5000) * 1.1);
    case "stairs":
      return (day.flightsClimbed ?? 0) >= Math.max(3, Math.ceil((usual((d) => d.flightsClimbed) ?? 2) * 1.3));
    case "early": {
      if (day.bedtimeMinutes === undefined) return false;
      const b = usual((d) => d.bedtimeMinutes);
      return day.bedtimeMinutes <= (b === undefined ? 0 : b - 20);
    }
    case "stand":
      return (day.standHours ?? 0) >= Math.max(8, (usual((d) => d.standHours) ?? 8) + 1);
    case "move":
      return move(day) >= Math.max(15, (usual(move) ?? 0) + 5);
    case "sleep":
      return (day.sleepMinutes ?? 0) >= Math.max(420, (usual((d) => d.sleepMinutes) ?? 400) + 20);
  }
}

/** Advance the challenge with one lived day. Returns the new challenge, and whether this day finished it. */
export function stepChallenge(current: Challenge | null, day: DailyHealth, history: DailyHealth[]): { challenge: Challenge; finished: boolean } {
  const week = weekOf(day.date);
  const c: Challenge = current?.week === week ? { ...current, days: [...current.days] } : { week, kind: challengeKind(week), days: [], done: false };
  if (!c.done && !c.days.includes(day.date) && challengeMet(c.kind, day, history)) c.days.push(day.date);
  const finished = !c.done && c.days.length >= CHALLENGE_GOAL;
  if (finished) c.done = true;
  return { challenge: c, finished };
}
