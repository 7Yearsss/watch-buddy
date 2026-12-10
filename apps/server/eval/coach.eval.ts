// The coach exam (docs/design/44 §5): how-to-train questions people ask, sent the way the server sends them, to the
// real model and the real embeddings. Two parts:
//   1. Finding: every line and question embedded with bge-m3 (Workers AI over Cloudflare's REST API), to see where the
//      line each question needs ranks, how close it is, and how close small talk comes (what SURE and NEAR should be).
//   2. Answering: each question through talk() with the lines pickLore chose, the reply printed for reading.
// Needs CLOUDFLARE_ACCOUNT_ID and CLOUDFLARE_API_TOKEN for part 1, AI_URL, AI_KEY and AI_MODEL (or EVAL_MODELS) for 2.
//   npx vitest run --config apps/server/eval/vitest.config.ts coach
import type { DailyHealth } from "@pulseling/engine";
import { afterAll, describe, expect, it } from "vitest";
import { openAiGateway, replyLang, talk, type Facts, type Gateway } from "../src/ai";
import { danger, topics } from "../src/health";
import { pickLore, talkHealth, textOf } from "../src/knowledge";
import { SPORT_FACTS } from "../src/sport-facts";

const env = (globalThis as unknown as { process: { env: Record<string, string | undefined> } }).process.env;
const account = env.CLOUDFLARE_ACCOUNT_ID;
const token = env.CLOUDFLARE_API_TOKEN;
const model = (env.EVAL_MODELS || env.AI_MODEL || "").split(",")[0]?.trim();

/** A question, the line it needs (null: small talk, it should need none), and the phone's language. */
const QUESTIONS: [string, string | null, ("zh" | "en" | "ja" | "ko")?][] = [
  ["跑步前要不要拉伸", "stretch.before"],
  ["我想长肌肉，一周练几次比较好", "str.freq"],
  ["深蹲完第二天下楼腿都软了，正常吗", "rec.doms"],
  ["中等强度到底是什么感觉", "int.talk"],
  ["我 30 岁，跑步心率控制在多少合适", "int.hrr"],
  ["想提高最大摄氧量该怎么练", "end.4x4"],
  ["慢跑真的有用吗，感觉不累", "end.easy"],
  ["每天都练到很累可以吗", "end.hard2"],
  ["好久没跑了，大概退步多少", "fit.detrain"],
  ["下个月半马，赛前怎么安排", "fit.taper"],
  ["跑量一周能加多少", "run.ramp"],
  ["跑步伤膝盖吗", "run.knee"],
  ["跑鞋怎么挑", "run.shoes"],
  ["我是新手，怎么开始跑步", "run.start"],
  ["户外跑步要怎么跑，给点建议", "run.start"],
  ["力量训练每个动作做几组几次", "str.start"],
  ["卧推一直推不上去，什么时候该加重", "str.progress"],
  ["每组都要做到力竭吗", "str.rir"],
  ["组间要歇多久", "str.rest"],
  ["在家没有器械能练力量吗", "body.pushup"],
  ["女生练力量会不会变壮", "str.women"],
  ["平板支撑每天做有用吗", "core.role"],
  ["深蹲蹲多深才对", "str.squat"],
  ["运动前热身要做多久", "warm.do"],
  ["练完要不要拉伸放松", "cool.down"],
  ["泡沫轴到底有没有用", "foam.roll"],
  ["练完腿泡冰水好不好", "rec.cold"],
  ["最近越练越没劲，是不是练过头了", "rec.over"],
  ["HRV 每天上上下下，该怎么看", "rec.hrv"],
  ["夏天太热了还能跑吗", "heat.adapt"],
  ["冬天零下跑步穿什么", "cold.dress"],
  ["运动的时候要喝多少水", "water.how"],
  ["雾霾天适合户外运动吗", "air.pollution"],
  ["我爸妈六十多了，该怎么锻炼", "old.multi"],
  ["老人怎么防摔", "old.falls"],
  ["生理期能不能运动", "women.cycle"],
  ["孩子练力量会不会长不高", "str.youth"],
  ["游泳和跑步哪个好", "sport.types"],
  ["骑车上下班算锻炼吗", "cycle.commute"],
  ["打篮球总崴脚，怎么预防", "inj.neuro"],
  ["瑜伽有什么用", "yoga.balance"],
  ["晚上十点跑步会影响睡觉吗", "sleep.evening"],
  ["一定要走一万步吗", "steps.older"],
  ["上班坐一天，有什么办法", "sit.offset"],
  ["平时没空，周末练一次够吗", "dose.weekend"],
  ["运动总是坚持不下去怎么办", "habit.time"],
  ["Should I stretch before a run?", "stretch.before", "en"],
  ["How can I do the outdoor run? Is that something? Advice to help me do a better exercise", "run.start", "en"],
  ["How many sets per week to build muscle?", "str.volume", "en"],
  ["Is it okay to run in the evening before bed?", "sleep.evening", "en"],
  ["筋トレは週に何回がいい？", "str.freq", "ja"],
  ["ランニングの前にストレッチは必要？", "stretch.before", "ja"],
  ["근육통은 왜 생겨?", "rec.doms", "ko"],
  ["유산소랑 근력 운동 같이 해도 돼?", "fit.mixed", "ko"],
  // general asks: the numbers decide which lines (advice: true)
  ["给点建议", "*"],
  ["基于昨天的数据有啥要跟我讲的", "*"],
  ["今天适合练吗", "*"],
  ["Any advice for today?", "*", "en"],
  // small talk: nothing should be found
  ["今天好开心呀", null],
  ["我考完试了", null],
  ["晚上吃什么好呢", null],
  ["今天好累啊", null],
  ["你在干嘛", null],
  ["I miss you", null, "en"],
];

/** Four weeks of steady days, as in the talk exam. */
const history: DailyHealth[] = Array.from({ length: 28 }, (_, i) => ({
  date: new Date(Date.UTC(2027, 2, 1 + i)).toISOString().slice(0, 10),
  worn: true,
  steps: i === 27 ? 3800 : 6000 + (i % 3) * 500,
  sleepMinutes: i === 27 ? 330 : 420 + (i % 4) * 10,
  nightHrvMs: 48 + (i % 5),
  restingHr: 55 + (i % 3),
  deepSleepRatio: 0.18,
  remSleepRatio: 0.22,
}));
const today = "2027-03-29";
const facts: Facts = { 名字: "Mochi", 阶段: "成长期" };

async function embed(texts: string[]): Promise<number[][]> {
  const out: number[][] = [];
  for (let i = 0; i < texts.length; i += 50) {
    const res = await fetch(`https://api.cloudflare.com/client/v4/accounts/${account}/ai/run/@cf/baai/bge-m3`, {
      method: "POST",
      headers: { authorization: `Bearer ${token}`, "content-type": "application/json" },
      body: JSON.stringify({ text: texts.slice(i, i + 50) }),
    });
    const body = (await res.json()) as { result?: { data?: number[][] }; errors?: unknown };
    if (!body.result?.data) throw new Error(`embed ${res.status} ${JSON.stringify(body.errors)}`);
    out.push(...body.result.data);
  }
  return out;
}
const cos = (a: number[], b: number[]) => {
  let d = 0, x = 0, y = 0;
  for (let i = 0; i < a.length; i++) (d += a[i]! * b[i]!), (x += a[i]! ** 2), (y += b[i]! ** 2);
  return d / Math.sqrt(x * y);
};

const meantOf = new Map<string, { id: string; score: number }[]>();
const lines: string[] = [];
const intents: number[] = [];
/** Lines that must get one intent (coach questions may be how or know; general asks advice or data). */
const INTENT_OF: Record<string, string[]> = {
  "我是新手，怎么开始跑步": ["how"],
  "户外跑步要怎么跑，给点建议": ["how"],
  "How can I do the outdoor run? Is that something? Advice to help me do a better exercise": ["how"],
  "深蹲蹲多深才对": ["how"],
  "跑步伤膝盖吗": ["know"],
  "泡沫轴到底有没有用": ["know"],
};

describe.skipIf(!account || !token)("coach exam", () => {
  it("finds the line each question needs by meaning, and nothing close for small talk", async () => {
    const vf = await embed(SPORT_FACTS.map(textOf));
    const vq = await embed(QUESTIONS.map((q) => q[0]));
    const near: number[] = [];
    const small: number[] = [];
    QUESTIONS.forEach(([text, want], i) => {
      const ranked = SPORT_FACTS.map((f, j) => ({ id: f.id, score: cos(vq[i]!, vf[j]!) })).sort((a, b) => b.score - a.score);
      meantOf.set(text, ranked.slice(0, 10));
      const top = ranked[0]!;
      if (!want) {
        small.push(top.score);
        lines.push(`  small talk "${text}": closest ${top.id} ${top.score.toFixed(3)}`);
        return;
      }
      if (want === "*") return;
      const rank = ranked.findIndex((r) => r.id === want);
      near.push(ranked[rank]!.score);
      const words = pickLore(text, topics(text), []).map((f) => f.id);
      const both = pickLore(text, topics(text), ranked.slice(0, 10)).map((f) => f.id);
      lines.push(`${rank < 3 ? "✓" : "✗"} "${text}" → ${want}: rank ${rank + 1}, ${ranked[rank]!.score.toFixed(3)} (top ${top.id} ${top.score.toFixed(3)}); words ${words.includes(want) ? "✓" : "✗"}; picked ${both.includes(want) ? "✓" : "✗"} [${both.join(", ")}]`);
    });
    const q = (xs: number[], p: number) => [...xs].sort((a, b) => a - b)[Math.floor(p * (xs.length - 1))]!.toFixed(3);
    lines.unshift(`=== by meaning: the needed line scores min ${q(near, 0)} / p10 ${q(near, 0.1)} / median ${q(near, 0.5)}; small talk's closest scores max ${q(small, 1)} / median ${q(small, 0.5)}`);
    expect(near.length).toBeGreaterThan(0);
  }, 120000);

  describe.skipIf(!env.AI_URL || !env.AI_KEY || !model)("answers", () => {
    const real = openAiGateway(env.AI_URL!, env.AI_KEY!, model!, fetch, 60000);
    // what the model actually wrote, to print when a line didn't pass
    let raws: string[] = [];
    const gateway: Gateway = {
      text: real.text.bind(real),
      object: async (schema, system, user) => {
        const out = await real.object(schema, system, user);
        raws.push(JSON.stringify(out && "value" in out ? (out.value as { reply?: string }).reply : out));
        return out;
      },
    };
    for (const [text, want, phone] of QUESTIONS) {
      if (!want) continue;
      it(text, async () => {
        const lang = replyLang(text, phone ?? "zh");
        if (danger(text)) return void lines.push(`  "${text}": gated before the model (${danger(text)})`);
        const { health, lore } = talkHealth(text, history, today, lang, meantOf.get(text) ?? []);
        const why: string[] = [];
        raws = [];
        const start = Date.now();
        const out = await talk(gateway, "gentle", { text, facts, notes: [], turns: [], today, health: health?.facts ?? null }, lang, (w) => why.push(w));
        const ms = Date.now() - start;
        const used = lore.map((f) => f.id);
        const concrete = out && /\d|[一二三四五六七八九十两半]/.test(out.reply);
        lines.push(`${out ? (concrete ? "✓" : "·") : "✗"} "${text}" <${out?.intent ?? "?"}> (${ms} ms) [${used.join(", ")}]${why.length ? ` {${why.join(", ")}}` : ""}\n    ${out?.reply ?? `(no line) ${raws.join(" | ")}`}`);
        expect(out, why.join(", ")).not.toBeNull();
        // what it took the line to want: a how question is answered with the how, whatever other words it has
        const wanted = INTENT_OF[text] ?? (want === "*" ? ["advice", "data"] : ["how", "know"]);
        const right = !!out?.intent && wanted.includes(out.intent);
        intents.push(right ? 1 : 0);
        if (!right) lines.push(`    ! intent ${out?.intent ?? "none"}, wanted ${wanted.join("|")}`);
      }, 120000);
    }
  });

  afterAll(() => console.log(`\n${lines.join("\n")}\nintent: ${intents.reduce((a, b) => a + b, 0)} / ${intents.length} as wanted`));
});
