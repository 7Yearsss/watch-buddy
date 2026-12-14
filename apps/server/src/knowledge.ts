/**
 * Finding the training knowledge a question needs (docs/design/44 §5): of the reviewed lines in sport-facts.ts, the few
 * that fit, two ways at once. By words: each line's `keys` found in the question (no model, always there). By meaning:
 * the lines are embedded once (Workers AI, bge-m3, multilingual) into the "kb" namespace of the talk-turns Vectorize
 * index, so "my legs hurt going downstairs the day after squats" finds soreness without the word. Only these lines,
 * never the documents, reach the model; the validator holds it to them.
 */
import { ADVICE_TOPICS, dataLore, healthPack, topics, wantsAdvice, zonesFor, type Topic } from "./health";
import type { DailyHealth } from "@pulseling/engine";
import type { Lang } from "./ai";
import { SPORT_FACTS } from "./sport-facts";
import type { HealthFact } from "./health-facts";
import type { HealthPack } from "./health";
import type { Facts } from "./ai";

export interface Knowledge {
  /** The lines closest in meaning to `text`, best first, with their similarity (0–1). */
  search(text: string, k: number): Promise<{ id: string; score: number }[]>;
}

/** How many lines go with one answer: enough to choose from, few enough to stay quick. */
export const LORE_MAX = 5;
/** Close enough in meaning to add a line to a question that already named a topic or a key word. */
const NEAR = 0.5;
/** Close enough to make an answer about training out of a line with neither (small talk came to 0.62 in the coach exam). */
const SURE = 0.66;

const BY_ID = new Map(SPORT_FACTS.map((f) => [f.id, f]));

/** The lines whose key words the question uses, scored by how much of it they explain. */
export function byWords(text: string, topics: Topic[]): { id: string; score: number }[] {
  const t = text.toLowerCase();
  return SPORT_FACTS.flatMap((f) => {
    let score = 0;
    for (const k of f.keys ?? []) if (t.includes(k.toLowerCase())) score += Math.min(4, [...k].length);
    if (!score) return [];
    if (f.topics.some((x) => topics.includes(x))) score += 1;
    return [{ id: f.id, score }];
  });
}

/** What the model is given for one line, in the same Chinese keys as the rest of its facts. */
export const loreOf = (f: HealthFact) => ({ id: f.id, 说法: f.says, ...(f.detail ? { 要点: f.detail } : {}), 不能说成: f.not });

/**
 * The lines for this question: words and meaning together, at most LORE_MAX. Meaning alone has to be sure of itself
 * (SURE), so a passing "so tired today" doesn't turn small talk into a lecture.
 */
export function pickLore(text: string, topics: Topic[], meant: { id: string; score: number }[], fromData: string[] = []): HealthFact[] {
  const score = new Map<string, number>();
  const words = byWords(text, topics);
  // a key word the question really uses counts double: meaning alone can drift to a neighbour
  for (const w of words) score.set(w.id, (score.get(w.id) ?? 0) + 2 * w.score);
  const anchored = words.length > 0 || topics.length > 0;
  for (const m of meant) {
    if (!BY_ID.has(m.id)) continue;
    if (m.score >= SURE || (anchored && m.score >= NEAR)) score.set(m.id, (score.get(m.id) ?? 0) + (m.score - NEAR) * 20 + 2);
  }
  const asked = [...score.entries()].sort((a, b) => b[1] - a[1]).map(([id]) => id);
  // what the owner's numbers call for (health.ts dataLore) goes first, then what the question asks, up to one more
  const data = fromData.filter((id) => BY_ID.has(id)).slice(0, 3);
  // what the question itself asks leads (two lines), then what the numbers call for, then the rest
  return [...new Set([...asked.slice(0, 2), ...data, ...asked.slice(2)])].slice(0, LORE_MAX + (data.length ? 1 : 0)).map((id) => BY_ID.get(id)!);
}

/**
 * The answer's facts with these lines added: to the owner's numbers if the question brought some, or on their own.
 * What the question wants (how, data, advice) the model decides itself (ai.ts talkPrompt), not these words.
 */
export function withLore(health: HealthPack | null, lore: HealthFact[], zones: Facts | null = null): HealthPack | null {
  if (!lore.length && !zones) return health;
  const known = health?.facts.知识;
  return {
    facts: {
      // the model reads `数据` and `知识` only: the zones go with the numbers
      数据: { ...((health?.facts.数据 as Facts | undefined) ?? {}), ...(zones ? { 按你的年龄算的心率区间: zones } : {}) },
      知识: [...(Array.isArray(known) ? known : []), ...lore.map(loreOf)],
    },
    basis: health?.basis ?? [],
  };
}

/**
 * What a line about the body gets (docs/design/44 §5, revised 2026-12-10): when it is about the body at all (topic
 * words, advice words, or a knowledge line it surely means), the whole morning picture and the lines that fit, so the
 * model can answer whichever it turns out to want; small talk gets nothing. Shared by the talk route and the coach exam.
 */
export function talkHealth(text: string, history: DailyHealth[], today: string, lang: Lang, meant: { id: string; score: number }[]) {
  const named = topics(text);
  const related = named.length > 0 || wantsAdvice(text) || meant.some((m) => m.score >= SURE);
  const asked: Topic[] = related ? [...new Set([...named, ...ADVICE_TOPICS])] : [];
  const lore = pickLore(text, asked, meant, related ? dataLore(history, today) : []);
  const pack = related ? healthPack(history, today, asked, lang) : null;
  // the chips under the answer: what the line named, or the whole picture when it named nothing
  const shown = named.length ? (healthPack(history, today, named, lang)?.basis ?? []) : (pack?.basis ?? []);
  const health = withLore(pack ? { ...pack, basis: shown } : null, lore, zonesFor(text, history, today));
  return { health, asked, lore };
}

const MODEL = "@cf/baai/bge-m3";
const NS = "kb";

/** A short fingerprint of every line's text: a changed line is embedded again under new ids. */
export function signature(facts: HealthFact[] = SPORT_FACTS): string {
  let h = 5381;
  for (const f of facts) for (const ch of `${f.id}${f.says}${f.detail ?? ""}${(f.keys ?? []).join()}`) h = ((h << 5) + h + ch.charCodeAt(0)) | 0;
  return (h >>> 0).toString(36);
}

export const textOf = (f: HealthFact) => `${f.says}。${f.detail ?? ""}。${(f.keys ?? []).join("、")}`;

export function vectorKnowledge(ai: Ai, index: VectorizeIndex, facts: HealthFact[] = SPORT_FACTS): Knowledge {
  const sig = signature(facts);
  const prefix = `kb:${sig}:`;
  const marker = `kb:${sig}`;
  const embed = async (texts: string[]): Promise<number[][]> => {
    const out = (await ai.run(MODEL, { text: texts })) as { data?: number[][]; response?: number[][] };
    return out.data ?? out.response ?? [];
  };
  // once per instance: the lines are in the index already (the marker says so), or they are put there now
  let ready: Promise<boolean> | null = null;
  const ensure = () =>
    (ready ??= (async () => {
      if ((await index.getByIds([marker])).length) return true;
      let first: number[] | undefined;
      for (let i = 0; i < facts.length; i += 50) {
        const part = facts.slice(i, i + 50);
        const vectors = await embed(part.map(textOf));
        if (vectors.length !== part.length) throw new Error("embed");
        first ??= vectors[0];
        await index.upsert(part.map((f, j) => ({ id: `${prefix}${f.id}`, values: vectors[j]!, namespace: NS })));
      }
      if (first) await index.upsert([{ id: marker, values: first, namespace: `${NS}-marker` }]);
      return true;
    })().catch((e) => {
      console.warn("kb_index", String(e));
      ready = null;
      return false;
    }));
  return {
    async search(text, k) {
      if (!(await ensure())) return [];
      const [v] = await embed([text]);
      if (!v) return [];
      // older versions of the lines may still be there: only this version's count
      const { matches } = await index.query(v, { topK: k * 2, namespace: NS });
      return matches.filter((m) => m.id.startsWith(prefix)).slice(0, k).map((m) => ({ id: m.id.slice(prefix.length), score: m.score }));
    },
  };
}
