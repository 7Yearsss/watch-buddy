import { describe, expect, it } from "vitest";
import { fake } from "./fake";
import { verdict } from "../src/ai";
import { createApp } from "../src/app";
import type { DailyHealth } from "@pulseling/engine";
import { ADVICE_TOPICS, dataLore, topics, wantsAdvice, zonesFor } from "../src/health";
import { byWords, LORE_MAX, pickLore, signature, vectorKnowledge, type Knowledge } from "../src/knowledge";
import { SPORT_FACTS } from "../src/sport-facts";
import { memoryStore } from "../src/store";

describe("the training knowledge (sport-facts.ts)", () => {
  it("has a unique id, a source that resolves, and key words that mean something, for every line", () => {
    expect(new Set(SPORT_FACTS.map((f) => f.id)).size).toBe(SPORT_FACTS.length);
    for (const f of SPORT_FACTS) {
      expect(f.source, f.id).toMatch(/^https:\/\//);
      expect(f.keys?.length, f.id).toBeGreaterThan(0);
      for (const k of f.keys ?? []) expect([...k].length, `${f.id}: ${k}`).toBeGreaterThan(1);
      expect(f.topics, f.id).toContain("how");
    }
  });

  it("says nothing the validator would send back if the model repeated it", () => {
    const sent = SPORT_FACTS.flatMap((f) => {
      const given = { 数据: {}, 知识: [{ id: f.id, 说法: f.says, 要点: f.detail }] };
      return [f.says, f.detail ?? ""].filter(Boolean).flatMap((text) => {
        const v = verdict("talk", text, given, "zh", 1000);
        return "why" in v ? [`${f.id}: ${v.why}`] : [];
      });
    });
    expect(sent).toEqual([]);
  });
});

/** Questions people ask, and a line each must find by its words alone (meaning only adds to these). */
const ASKED: [string, string][] = [
  ["跑步前要不要拉伸", "stretch.before"],
  ["拉伸能防止受伤吗", "stretch.injury"],
  ["怎么提高柔韧性，我筋特别硬", "stretch.how"],
  ["运动前热身多久合适", "warm.do"],
  ["练完要不要放松", "cool.down"],
  ["泡沫轴有用吗", "foam.roll"],
  ["深蹲完第二天腿酸得下不了楼", "rec.doms"],
  ["练完怎么恢复快一点", "rec.methods"],
  ["练完力量能泡冰浴吗", "rec.cold"],
  ["昨晚熬夜了今天还能练吗", "rec.loss"],
  ["最近越练越差，总是没劲", "rec.over"],
  ["HRV 应该看哪个", "rec.hrv"],
  ["中等强度是什么感觉", "int.talk"],
  ["我该练到心率多少", "int.hrr"],
  ["最大心率用 220 减年龄准吗", "hr.max"],
  ["心率区间怎么算", "int.hrmax"],
  ["快走要多快才算锻炼", "int.cadence"],
  ["什么是 80/20 训练", "end.easy"],
  ["想提高最大摄氧量怎么练", "end.4x4"],
  ["HIIT 和慢跑哪个好", "end.hiit"],
  ["没时间运动怎么办", "end.short"],
  ["可以每天高强度吗", "end.hard2"],
  ["停练一个月会退步多少", "fit.detrain"],
  ["出差忙怎么保持", "fit.keep"],
  ["马拉松前两周怎么减量", "fit.taper"],
  ["跑步和力量同时练会掉肌肉吗", "fit.mixed"],
  ["周跑量一次加多少合适", "run.ramp"],
  ["10% 规则靠谱吗", "run.ten"],
  ["跑步步频要 180 吗", "run.cadence"],
  ["跑鞋怎么选", "run.shoes"],
  ["零基础怎么开始跑", "run.start"],
  ["力量训练做几组几次", "str.start"],
  ["什么时候加重量", "str.progress"],
  ["先练深蹲还是先练手臂，动作顺序怎么排", "str.order"],
  ["增肌每周练几组", "str.volume"],
  ["一个部位一周练几次", "str.freq"],
  ["在家没器械用轻重量有用吗", "str.load"],
  ["每组都要做到力竭吗", "str.rir"],
  ["组间休息多久", "str.rest"],
  ["怎么预防受伤", "str.injury"],
  ["踢足球怎么防大腿后侧拉伤", "str.nordic"],
  ["夏天高温还能跑步吗", "heat.adapt"],
  ["中暑了怎么办", "heat.stop"],
  ["运动要喝多少水", "water.how"],
  ["冬天跑步穿什么", "cold.dress"],
  ["我爸妈 65 了该怎么练", "old.multi"],
  ["老人怎么防摔跤", "old.falls"],
  ["生理期能运动吗", "women.cycle"],
  ["孩子每天要运动多久", "kids.dose"],
  ["运动总是坚持不下去", "habit.time"],
  ["上班族坐一天怎么办", "sit.offset"],
  ["周末集中练一次行吗", "dose.weekend"],
  ["中国的指南推荐每周练多少", "dose.cn"],
  ["力量训练有什么用", "str.why"],
  ["训练负荷怎么算", "load.srpe"],
  ["游泳对骨头有好处吗", "swim.bone"],
  ["骑车上班有用吗", "cycle.commute"],
  ["自行车座椅调多高", "cycle.saddle"],
  ["跑步伤膝盖吗", "run.knee"],
  ["跑步机坡度调多少", "run.treadmill"],
  ["怎么提高弹跳", "plyo.jump"],
  ["在家做俯卧撑能长力量吗", "body.pushup"],
  ["弹力带有用吗", "body.band"],
  ["深蹲膝盖超过脚尖会伤吗", "str.squat"],
  ["女生练力量会变壮吗", "str.women"],
  ["孩子练力量会影响长高吗", "str.youth"],
  ["平板支撑有用吗", "core.role"],
  ["打篮球老崴脚怎么预防", "inj.neuro"],
  ["练瑜伽有什么好处", "yoga.balance"],
  ["太极能防摔吗", "taichi.falls"],
  ["间歇走怎么走", "walk.interval"],
  ["一定要走一万步吗", "steps.older"],
  ["晚上运动会影响睡眠吗", "sleep.evening"],
  ["下山膝盖疼用登山杖有用吗", "hike.poles"],
  ["去西藏怎么防高反", "alt.ascent"],
  ["雾霾天还能跑步吗", "air.pollution"],
  ["Should I stretch before running?", "stretch.before"],
  ["How many sets to build muscle?", "str.volume"],
  ["Is an ice bath good after lifting?", "rec.cold"],
  ["What is zone 2 training?", "end.easy"],
  ["筋肉痛はいつ治る？", "rec.doms"],
  ["ウォームアップは必要？", "warm.do"],
  ["스쿼트는 얼마나 깊게 해야 해?", "str.squat"],
  ["폼롤러 효과 있어?", "foam.roll"],
];

describe("finding the lines a question needs", () => {
  it.each(ASKED)("%s → %s", (text, id) => {
    const got = pickLore(text, topics(text), []).map((f) => f.id);
    expect(got.length).toBeLessThanOrEqual(LORE_MAX);
    expect(got).toContain(id);
  });

  it("finds nothing in small talk", () => {
    for (const text of ["今天好开心", "你吃饭了吗", "我考完试了", "晚安"]) expect(pickLore(text, topics(text), [])).toEqual([]);
  });

  it("takes meaning alone only when it's sure, and with a word or a topic when it's close", () => {
    const meant = [{ id: "rec.doms", score: 0.55 }];
    expect(pickLore("今天好累啊", [], meant)).toEqual([]);
    // small talk came to 0.62 in the coach exam: not enough on its own
    expect(pickLore("今天好累啊", [], [{ id: "rec.doms", score: 0.63 }])).toEqual([]);
    expect(pickLore("今天好累啊", [], [{ id: "rec.doms", score: 0.7 }]).map((f) => f.id)).toEqual(["rec.doms"]);
    expect(pickLore("练完腿以后", ["train"], meant).map((f) => f.id)).toContain("rec.doms");
    // an id it doesn't know (an older version of the lines) is dropped
    expect(pickLore("今天好累啊", [], [{ id: "gone", score: 0.9 }])).toEqual([]);
  });

  it("scores longer key words higher", () => {
    const [top] = byWords("最大心率用 220 减年龄准吗", topics("最大心率")).sort((a, b) => b.score - a.score);
    expect(top!.id).toBe("hr.max");
  });
});

describe("by meaning (Workers AI + Vectorize)", () => {
  /** Meaning is the set of characters; the index keeps what it was given. */
  function fakes() {
    const kept = new Map<string, { values: number[]; namespace?: string }>();
    let embeds = 0;
    const vec = (t: string) => Array.from({ length: 8 }, (_, i) => [...t].filter((c) => c.charCodeAt(0) % 8 === i).length);
    const ai = { run: async (_m: string, { text }: { text: string[] }) => (embeds++, { data: text.map(vec) }) } as unknown as Ai;
    const cos = (a: number[], b: number[]) => a.reduce((s, x, i) => s + x * b[i]!, 0) / (Math.hypot(...a) * Math.hypot(...b) || 1);
    const index = {
      getByIds: async (ids: string[]) => ids.filter((id) => kept.has(id)).map((id) => ({ id })),
      upsert: async (vs: { id: string; values: number[]; namespace?: string }[]) => (vs.forEach((v) => kept.set(v.id, v)), { mutationId: "" }),
      query: async (v: number[], o: { topK: number; namespace: string }) => ({
        matches: [...kept.entries()].filter(([, x]) => x.namespace === o.namespace).map(([id, x]) => ({ id, score: cos(v, x.values) })).sort((a, b) => b.score - a.score).slice(0, o.topK),
      }),
    } as unknown as VectorizeIndex;
    return { ai, index, kept, embeds: () => embeds };
  }

  it("puts the lines in the index once, then only embeds the question", async () => {
    const f = fakes();
    const k = vectorKnowledge(f.ai, f.index);
    const hits = await k.search("跑步前要不要拉伸", 4);
    expect(hits).toHaveLength(4);
    expect(SPORT_FACTS.map((x) => x.id)).toEqual(expect.arrayContaining(hits.map((h) => h.id)));
    expect(f.kept.size).toBe(SPORT_FACTS.length + 1);
    const before = f.embeds();
    await k.search("组间休息多久", 4);
    expect(f.embeds()).toBe(before + 1);
    // a new instance sees the marker and embeds nothing but the question
    const again = vectorKnowledge(f.ai, f.index);
    await again.search("组间休息多久", 4);
    expect(f.embeds()).toBe(before + 2);
  });

  it("puts changed lines in again under a new signature, and keeps only those", async () => {
    const f = fakes();
    await vectorKnowledge(f.ai, f.index).search("热身", 3);
    const changed = SPORT_FACTS.map((x, i) => (i ? x : { ...x, says: `${x.says}。` }));
    expect(signature(changed)).not.toBe(signature());
    const hits = await vectorKnowledge(f.ai, f.index, changed).search("热身", 50);
    expect(hits.length).toBe(Math.min(50, SPORT_FACTS.length));
  });
});

describe("/v1/talk about how to train", () => {
  async function talking(gateway: ReturnType<typeof fake>, knowledge?: Knowledge, healthTalk: "full" | "numbers" = "full") {
    const app = createApp({ store: memoryStore(), now: () => new Date("2027-03-01T12:00:00Z"), gateway, knowledge, healthTalk });
    const { token } = (await (await app.request("/v1/accounts", { method: "POST" })).json()) as { token: string };
    const call = async (method: string, path: string, body?: unknown) => {
      const res = await app.request(path, { method, headers: { "content-type": "application/json", authorization: `Bearer ${token}`, "accept-language": "zh" }, body: body === undefined ? undefined : JSON.stringify(body) });
      return { status: res.status, body: (await res.json()) as any };
    };
    await call("POST", "/v1/game", { starter: "grass", installDate: "2027-03-01", history: [] });
    await call("PUT", "/v1/ai", { on: true });
    return call;
  }

  it("hands the model the lines that fit, as a question about training, not about your numbers", async () => {
    const seen: { system: string; user: string }[] = [];
    const reply = "跑前每个部位静态拉伸别超过 60 秒，后面接上动态热身，这样不影响发力。";
    const call = await talking(fake(async (system, user) => (system.includes("正在和主人聊天") && seen.push({ system, user }), JSON.stringify({ reply, memory: null, promise: null }))));
    const r = await call("POST", "/v1/talk", { text: "跑步前要不要拉伸" });
    expect(r.body.reply).toBe(reply);
    expect(seen[0]!.user).toContain("stretch.before");
    expect(seen[0]!.system).toContain("主人在问怎么做一件运动");
  });

  it("finds a line by meaning alone when the question has none of its words", async () => {
    const seen: string[] = [];
    const knowledge: Knowledge = { search: async () => [{ id: "rec.doms", score: 0.8 }] };
    const call = await talking(fake(async (system, user) => (system.includes("正在和主人聊天") && seen.push(user), '{"reply":"新动作之后酸两三天很常见，再练几次就好多了。","memory":null,"promise":null}')), knowledge);
    await call("POST", "/v1/talk", { text: "昨天蹲完今天走路都别扭" });
    expect(seen[0]).toContain("rec.doms");
  });

  it("gives no advice with the switch on", async () => {
    const seen: string[] = [];
    const call = await talking(fake(async (system, user) => (system.includes("正在和主人聊天") && seen.push(user), '{"reply":"嗯嗯","memory":null,"promise":null}')), undefined, "numbers");
    await call("POST", "/v1/talk", { text: "跑步前要不要拉伸" });
    expect(seen.join()).not.toContain("stretch.before");
  });
});

describe("advice from your numbers", () => {
  const day = (i: number, d: Partial<DailyHealth> = {}): DailyHealth => ({
    date: new Date(Date.UTC(2027, 2, 1 + i)).toISOString().slice(0, 10),
    worn: true,
    steps: 7000,
    sleepMinutes: 450,
    nightHrvMs: 50,
    restingHr: 55,
    ...d,
  });
  const today = "2027-03-29";

  it("hears a general ask for advice in every language", () => {
    for (const t of ["给点建议", "基于昨天的数据有啥要跟我讲的", "今天适合练吗", "Any advice for today?", "今日のアドバイスは？", "조언 좀 해줘"]) expect(wantsAdvice(t), t).toBe(true);
    for (const t of ["今天好开心", "我考完试了"]) expect(wantsAdvice(t), t).toBe(false);
  });

  it("picks the lines the numbers call for: a short night, a sitting day, no training, no strength", () => {
    const history = Array.from({ length: 28 }, (_, i) => day(i, i === 27 ? { sleepMinutes: 300, steps: 3000 } : {}));
    const ids = dataLore(history, today);
    expect(ids).toEqual(expect.arrayContaining(["rec.loss", "dose.vilpa", "new.slow", "str.min"]));
    expect(dataLore([], today)).toEqual([]);
  });

  it("puts what the numbers call for first, then what the question asks", () => {
    const got = pickLore("给点建议", ADVICE_TOPICS, [], ["rec.loss", "str.min"]).map((f) => f.id);
    expect(got.slice(0, 2)).toEqual(["rec.loss", "str.min"]);
  });

  it("works heart-rate zones out for an age the owner gave, by reserve when the watch knows the resting rate", () => {
    const history = Array.from({ length: 28 }, (_, i) => day(i));
    const z = zonesFor("我 30 岁，跑步心率多少合适", history, today)!;
    expect(z.估算最大心率).toMatch(/^187 /);
    expect(z.中等强度心率).toBe(`${Math.round(55 + 132 * 0.4)}–${Math.round(55 + 132 * 0.59)} 次/分`);
    expect(zonesFor("I'm 40, what heart rate should I run at?", [], today)!.算法).toBe("最大心率百分比");
    expect(zonesFor("心率区间怎么算", history, today)).toBeNull();
  });
});
