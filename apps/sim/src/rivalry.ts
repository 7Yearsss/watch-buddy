/**
 * A fixed pair sparring every day for two weeks, grudge included (spar v2): does the grudge pull a lopsided pairing
 * back toward even? Run: SPAR_A=lifter SPAR_B=walker pnpm --filter @pulseling/sim exec tsx src/rivalry.ts
 */
import { defaultConfig as cfg, friendSnapshot, runSpar, SPAR_GRUDGE_MAX, SPAR_TACTICS } from "@pulseling/engine";
import { makeUser, PERSONAS, type PersonaId } from "./personas";
import { simulateUser } from "./run";

const USERS = Number(process.env.USERS ?? 120);
const DAY = 90;
const seed = "rivalry";
const outcomes = Array.from({ length: USERS }, (_, i) => simulateUser(makeUser(i, seed), DAY + 1, seed, cfg, [DAY]));
const by = (id: string) => outcomes.filter((o) => o.user.persona.id === (id as PersonaId));

function series(withGrudge: boolean, a: string, b: string) {
  const A = by(a), B = by(b);
  let aWins = 0, n = 0;
  for (let p = 0; p < 40 && A.length && B.length; p++) {
    const x = A[p % A.length]!, y = B[(p * 7 + 3) % B.length]!;
    const xs = x.snapshots.get(DAY)!, ys = y.snapshots.get(DAY)!;
    let gA = 0, gB = 0; // grudge each side holds against the other
    for (let d = 0; d < 14; d++) {
      const aAttacks = d % 2 === 0;
      const [me, them, myG] = aAttacks ? [xs, ys, gA] : [ys, xs, gB];
      const snap = { ...friendSnapshot("f", `d${d}`, them.pet, { recentQualities: them.qualities }, cfg), defence: SPAR_TACTICS[(p + d * 5) % 3]! };
      const r = runSpar(me.pet, { userId: `${p}`, date: `d${d}`, recentQualities: me.qualities, charge: 0.5, attack: SPAR_TACTICS[(p * 3 + d) % 3]!, grudge: withGrudge ? myG : 0 }, snap, cfg);
      const aWon = (r.winner === "a") === aAttacks;
      if (r.winner !== "draw") { n++; if (aWon) aWins++; }
      if (aWon) { gA = 0; gB = Math.min(SPAR_GRUDGE_MAX, gB + 1); } else { gB = 0; gA = Math.min(SPAR_GRUDGE_MAX, gA + 1); }
    }
  }
  return n ? Math.round((aWins / n) * 100) : NaN;
}

const pairs: [string, string][] = process.env.SPAR_A ? [[process.env.SPAR_A, process.env.SPAR_B ?? "walker"]] : [["lifter", "walker"], ["runner", "walker"], ["sedentary", "athlete"], ["walker", "athlete"]];
console.log(`Day ${DAY}, 14 straight days per pair, alternating who challenges. Personas: ${PERSONAS.map((p) => p.id).join(", ")}`);
for (const [a, b] of pairs) console.log(`${a} vs ${b}: no grudge ${series(false, a, b)}%  with grudge ${series(true, a, b)}%`);
