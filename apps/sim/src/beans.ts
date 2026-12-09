/**
 * How fast heartbeat beans come in (docs/design/23 §十): simulated players who use the board every day (its pick: a
 * shift or a class), travel whenever they aren't, and otherwise just live their health days. Prints beans a day by
 * where they came from, and how long the furniture would take to buy. Run: pnpm -C apps/sim tsx src/beans.ts
 */
import { addDays } from "@pulseling/engine";
import { createGame, FURNITURE, LANDMARKS, liveDay, STARTER_ROOM, todayPick, worldAct, DESTS, type GameState } from "../../../packages/game/src/index";
import { makeDay, makeDays, makeUser } from "./personas";

const USERS = Number(process.argv[2] ?? 60);
const DAYS = Number(process.argv[3] ?? 150);
const SEED = "beans";
const BOTH = process.argv[4] === "both";

type Src = "work" | "trip" | "settle";
const rows: { persona: string; perDay: Record<Src, number> }[] = [];
let shifts = 0;

const tryAct = (s: GameState, a: Parameters<typeof worldAct>[1], now: number): GameState => {
  try {
    return worldAct(s, a, now);
  } catch {
    return s;
  }
};

for (let u = 0; u < USERS; u++) {
  const user = makeUser(u, SEED);
  const start = "2026-01-01";
  const history = makeDays(user, addDays(start, -28), 28, SEED);
  let s = createGame({ userId: user.id, starter: user.starter, installDate: start, history });
  const got: Record<Src, number> = { work: 0, trip: 0, settle: 0 };
  let dest = 0;
  for (let d = 0; d < DAYS; d++) {
    const day = makeDay(user, s.today, 28 + d, SEED);
    const steps = day.worn ? (day.steps ?? 0) : 0;
    const t0 = Date.parse(`${s.today}T09:00:00Z`);
    let b = s.world.beans;
    // a player who looks after it: fed, washed and petted by the morning
    s = { ...s, world: { ...s.world, needs: { full: 85, clean: 85, mood: 85, at: t0, petted: 0 } } };
    // the board's pick for the day, sent off in the morning and claimed in the afternoon
    const pick = todayPick(s, t0);
    if (pick && pick.kind !== "home" && pick.id) {
      s = tryAct(s, { action: "go", kind: pick.kind, id: pick.id, hours: pick.hours ?? 4, todaySteps: steps * 0.2 }, t0);
      s = tryAct(s, { action: "claim", todaySteps: steps * 0.5 }, t0 + 5 * 3_600_000);
      // BOTH: a keen player sends it out again after (a shift after class, or the other way round)
      if (BOTH) s = { ...s, world: { ...s.world, needs: { full: 85, clean: 85, mood: 85, at: t0 + 5 * 3_600_000, petted: 0 } } };
      const next = BOTH ? todayPick(s, t0 + 5 * 3_600_000) : null;
      if (next && next.kind !== "home" && next.id) {
        s = tryAct(s, { action: "go", kind: next.kind, id: next.id, hours: next.hours ?? 4, todaySteps: steps * 0.5 }, t0 + 5 * 3_600_000);
        s = tryAct(s, { action: "claim", todaySteps: steps * 0.9 }, t0 + 10 * 3_600_000);
      }
    }
    if (s.world.beans > b) shifts++;
    got.work += s.world.beans - b;
    b = s.world.beans;
    // a trip whenever it isn't on one; the cards picked up at the end of the day
    // a trip about once a week (it can't work or study while away)
    if (!s.world.trip && d % 7 === 6) s = tryAct(s, { action: "travel", dest: DESTS[dest++ % DESTS.length]!.id, todaySteps: 0 }, t0);
    for (let k = 0; k < 4 && s.world.trip; k++) s = tryAct(s, { action: "mail", todaySteps: steps }, t0 + 12 * 3_600_000);
    if (s.world.trip && !s.world.trip.dest) s = tryAct(s, { action: "home" }, t0);
    got.trip += s.world.beans - b;
    b = s.world.beans;
    const { date: _date, ...input } = day;
    s = liveDay(s, input);
    got.settle += s.world.beans - b;
  }
  rows.push({ persona: user.persona.id, perDay: { work: got.work / DAYS, trip: got.trip / DAYS, settle: got.settle / DAYS } });
}

const starter = new Set(STARTER_ROOM.map((p) => p.item));
const furniture = FURNITURE.filter((f) => !starter.has(f.id)).reduce((n, f) => n + f.price, 0);
const landmarks = LANDMARKS.reduce((n, l) => n + l.price, 0);
const median = (xs: number[]) => [...xs].sort((a, b) => a - b)[Math.floor(xs.length / 2)] ?? 0;
const byPersona = new Map<string, typeof rows>();
for (const r of rows) byPersona.set(r.persona, [...(byPersona.get(r.persona) ?? []), r]);
console.log(`paid shifts: ${shifts} of ${USERS * DAYS} days`);
console.log(`furniture to buy: ${furniture} beans; landmarks: ${landmarks}`);
console.log("persona      n  work  trip settle total  months(furniture at total-8/day)");
for (const [p, rs] of [...byPersona.entries(), ["all", rows] as const]) {
  const w = median(rs.map((r) => r.perDay.work));
  const t = median(rs.map((r) => r.perDay.trip));
  const st = median(rs.map((r) => r.perDay.settle));
  const total = median(rs.map((r) => r.perDay.work + r.perDay.trip + r.perDay.settle));
  const months = total > 8 ? furniture / (total - 8) / 30 : Infinity;
  console.log(`${p.padEnd(11)} ${String(rs.length).padStart(2)} ${w.toFixed(1).padStart(5)} ${t.toFixed(1).padStart(5)} ${st.toFixed(1).padStart(6)} ${total.toFixed(1).padStart(5)}  ${months.toFixed(1)}`);
}
