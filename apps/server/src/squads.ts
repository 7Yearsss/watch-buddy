import { addDays, adultForm, petTypes, WILD_ROSTER } from "@pulseling/engine";
import { migrate, msg, speciesMsg, t, weekOf, type GameState, type Locale } from "@pulseling/game";
import { nameOf } from "./friends";
import type { Store } from "./store";

/**
 * Squad boss (docs/design/04, 合作 Boss), async version: up to three friends face one big boss for the week. Every
 * settled day hits it: wearing the watch counts, and how the day went against your own usual adds more (DayResult
 * quality), so a quiet person who beats their own usual hits as hard as anyone. Nobody is ranked: the page shows
 * your own hits and who has been in today, never who hit hardest.
 */
export const SQUAD_MAX = 3;
/** Boss HP per member: an ordinary week (quality ~0.5 every day) clears it around Friday or Saturday. */
export const HP_PER_MEMBER = 330;
const TYPES = ["grass", "water", "fire", "flying", "fighting", "electric", "ground", "shadow"] as const;

/** One day's hit from one member: 20 for wearing it, up to 80 more for beating your own usual. */
export const hitOf = (r: { worn: boolean; quality: number }) => (r.worn ? Math.round(20 + 80 * Math.max(0, Math.min(1, r.quality))) : 0);

function hash(s: string) {
  let h = 2166136261;
  for (let i = 0; i < s.length; i++) h = Math.imul(h ^ s.charCodeAt(i), 16777619);
  return h >>> 0;
}

/** Hits per day of `week` (Monday first), from this player's settled days. */
export function weekHits(s: GameState, week: string): number[] {
  return [0, 1, 2, 3, 4, 5, 6].map((i) => {
    const r = s.results.find((x) => x.date === addDays(week, i));
    return r ? hitOf(r) : 0;
  });
}

const look = (s: GameState) => ({ starter: s.pet.starter as string, stage: s.pet.stage as string, variant: s.pet.adultVariant ?? null, form: adultForm(s.pet) });

export async function squadView(store: Store, userId: string, me: GameState, locale: Locale) {
  const T = (x: Parameters<typeof t>[0]) => t(x, locale);
  const invites = [];
  for (const inv of await store.invitesFor(userId)) {
    const g = await store.getGame(inv.from);
    if (g) invites.push({ squadId: inv.squadId, fromName: nameOf(migrate(g.state), locale), ...look(g.state) });
  }
  const squadId = await store.squadOf(userId);
  if (!squadId) return { squad: null, invites };

  const week = weekOf(me.today);
  const yesterday = addDays(me.today, -1);
  const ids = await store.squadMembers(squadId);
  const members = [];
  let damage = 0;
  let mine: number[] = [0, 0, 0, 0, 0, 0, 0];
  for (const id of ids) {
    const g = await store.getGame(id);
    if (!g) continue;
    const s = migrate(g.state);
    const hits = weekHits(s, week);
    damage += hits.reduce((a, b) => a + b, 0);
    if (id === userId) mine = hits;
    // "In today": their last settled day was yesterday or later (the morning's hit has landed).
    members.push({ id, name: nameOf(s, locale), ...look(s), topper: s.topper ?? null, me: id === userId, inToday: s.results.some((r) => r.date >= yesterday && r.worn) });
  }
  const pending = [];
  for (const id of await store.invitesFrom(squadId)) {
    const g = await store.getGame(id);
    if (g) pending.push({ id, name: nameOf(migrate(g.state), locale), ...look(g.state) });
  }
  const type = TYPES[hash(`${squadId}:${week}`) % TYPES.length]!;
  const rank = (r: string) => ["common", "uncommon", "rare", "epic", "legendary"].indexOf(r);
  const species = WILD_ROSTER.filter((sp) => sp.type === type).sort((a, b) => rank(b.rarity) - rank(a.rarity))[0];
  const hp = HP_PER_MEMBER * Math.max(1, members.length);
  return {
    squad: {
      id: squadId,
      week,
      bossType: type as string,
      bossTypeName: T(msg(`type.${type}`)),
      bossSpecies: species?.id ?? "pebble",
      bossName: species ? T(speciesMsg(species.id)) : T(msg(`type.${type}`)),
      hp,
      damage: Math.min(hp, damage),
      cleared: damage >= hp,
      claimed: me.raidClaims.includes(week),
      mine,
      members,
      pending,
    },
    invites,
  };
}

/** Types the squad covers (for the invite list: a friend who adds a missing type is a nice pick). */
export const typesOf = (s: GameState) => petTypes(s.pet) as string[];
