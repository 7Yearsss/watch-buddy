/** What a day-90 lifter and walker bring to a spar (types, stage, stats, skills). Run with tsx. */
import { defaultConfig as cfg, petCombatant, petTypes } from "@pulseling/engine";
import { makeUser } from "./personas";
import { simulateUser } from "./run";

const outcomes = Array.from({ length: 80 }, (_, i) => simulateUser(makeUser(i, "rivalry"), 91, "rivalry", cfg, [90]));
for (const id of ["lifter", "walker", "athlete"]) {
  const os = outcomes.filter((o) => o.user.persona.id === id).slice(0, 3);
  for (const o of os) {
    const s = o.snapshots.get(90)!;
    const c = petCombatant(s.pet, { recentQualities: s.qualities }, cfg);
    console.log(id, s.pet.starter, s.pet.stage, s.pet.adultVariant ?? "-", petTypes(s.pet).join("/"), JSON.stringify(Object.fromEntries(Object.entries(c.stats).map(([k, v]) => [k, Math.round(v)]))), c.skills.map((k) => `${k.id}:${k.power ?? ""}`).join(" "), "dmg×", (c.damageBonus ?? 1).toFixed(2));
  }
}
