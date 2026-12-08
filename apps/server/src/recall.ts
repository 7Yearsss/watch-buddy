/**
 * Bringing back an old line by what it meant, not only by shared words (docs/design/43 §4): each kept turn is
 * embedded (Workers AI, bge-m3, multilingual) and stored in Vectorize under the owner's own namespace, with nothing
 * but its day and number as the id. The words stay in D1; a forgotten or expired turn's vector goes with it.
 * Without the bindings (tests, a deploy without the index) recall falls back to the keyword search alone.
 */

export interface TurnKey {
  day: string;
  n: number;
}

export interface Recall {
  /** Keeps these turns' meaning (after answering, off the reply's path). */
  add(userId: string, turns: (TurnKey & { you: string; it: string })[]): Promise<void>;
  /** The kept turns closest in meaning to `text`, best first, with their similarity (0–1). */
  search(userId: string, text: string, k: number): Promise<(TurnKey & { score: number })[]>;
  remove(userId: string, keys: TurnKey[]): Promise<void>;
}

/** How close a turn must be to count as about the same thing (cosine, bge-m3). */
export const RECALL_SCORE = 0.6;

const MODEL = "@cf/baai/bge-m3";
const idOf = (userId: string, k: TurnKey) => `${userId}:${k.day}:${k.n}`;
const keyOf = (id: string): TurnKey | null => {
  const m = id.match(/:(\d{4}-\d{2}-\d{2}):(\d+)$/);
  return m ? { day: m[1]!, n: Number(m[2]) } : null;
};

export function vectorRecall(ai: Ai, index: VectorizeIndex): Recall {
  const embed = async (texts: string[]): Promise<number[][]> => {
    const out = (await ai.run(MODEL, { text: texts })) as { data?: number[][]; response?: number[][] };
    return out.data ?? out.response ?? [];
  };
  return {
    async add(userId, turns) {
      if (!turns.length) return;
      const vectors = await embed(turns.map((t) => `主人：${t.you}\n我：${t.it}`));
      if (vectors.length !== turns.length) return;
      await index.upsert(turns.map((t, i) => ({ id: idOf(userId, t), values: vectors[i]!, namespace: userId })));
    },
    async search(userId, text, k) {
      const [v] = await embed([text]);
      if (!v) return [];
      const { matches } = await index.query(v, { topK: k, namespace: userId });
      return matches.flatMap((m) => {
        const key = keyOf(m.id);
        return key ? [{ ...key, score: m.score }] : [];
      });
    },
    async remove(userId, keys) {
      // the API takes up to 1000 ids at a time
      for (let i = 0; i < keys.length; i += 1000) await index.deleteByIds(keys.slice(i, i + 1000).map((k) => idOf(userId, k)));
    },
  };
}

/** A stand-in for tests: "meaning" is the set of characters, closeness their overlap. */
export function memoryRecall(): Recall & { size(userId: string): number } {
  const kept = new Map<string, Map<string, { key: TurnKey; text: string }>>();
  const sim = (a: string, b: string) => {
    const x = new Set(a);
    const y = new Set(b);
    const both = [...x].filter((c) => y.has(c)).length;
    return both / Math.max(1, Math.min(x.size, y.size));
  };
  return {
    async add(userId, turns) {
      const mine = kept.get(userId) ?? new Map();
      for (const t of turns) mine.set(idOf(userId, t), { key: { day: t.day, n: t.n }, text: `${t.you} ${t.it}` });
      kept.set(userId, mine);
    },
    async search(userId, text, k) {
      return [...(kept.get(userId)?.values() ?? [])]
        .map((e) => ({ ...e.key, score: sim(text, e.text) }))
        .sort((a, b) => b.score - a.score)
        .slice(0, k);
    },
    async remove(userId, keys) {
      for (const key of keys) kept.get(userId)?.delete(idOf(userId, key));
    },
    size: (userId) => kept.get(userId)?.size ?? 0,
  };
}
