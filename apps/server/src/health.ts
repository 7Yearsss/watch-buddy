/**
 * Asking it about your own numbers (docs/design/43 §5, 44). The model never reads raw data or works a number out: the
 * rules here decide which of your numbers the question is about, compute them against your own usual range, and hand
 * over conclusions with units, plus the reviewed lines it may quote (health-facts.ts). Each number it is given also
 * comes back as a "basis" chip under its reply, so every number can be seen where it came from.
 *
 * Before any of that, words that call for a person rather than a pet (an emergency, an injury or illness, dieting)
 * never reach the model: the answer is fixed.
 */
import { addDays, bedtimeSpread, guideOf, GUIDE, readiness, sleepMix, trainingLoad, usualSleep, weekStart, type DailyHealth } from "@pulseling/engine";
import type { Facts, Gateway, Lang } from "./ai";
import { factsFor } from "./health-facts";

export type Topic = "sleep" | "steps" | "heart" | "ready" | "train" | "fitness" | "week" | "how";

const TOPIC_WORDS: Record<Topic, RegExp> = {
  sleep: /睡|觉|覺|失眠|熬夜|深睡|眠|寝|잠|수면|\b(sleep\w*|slept|nap|bedtime|rem)\b/i,
  steps: /步|走路|走了|散步|歩|걸음|걷|\b(steps?|walk\w*)\b/i,
  heart: /心率|心跳|HRV|变异|變異|静息|靜息|呼吸|心拍|심박|맥박|호흡|\b(heart|pulse|bpm|resting|breath\w*)\b/i,
  ready: /状态|狀態|恢复|恢復|累|疲|精神|身体|身體|能练|能練|练不练|練不練|休息|体調|調子|回復|컨디션|회복|피곤|몸 ?상태|\b(ready|readiness|recover\w*|tired|rest|how am i)\b/i,
  train: /运动|運動|训练|訓練|锻炼|鍛鍊|跑步|跑了|健身|力量|游泳|骑车|騎車|练了|練了|筋トレ|トレーニング|ランニング|운동|훈련|달리|헬스|\b(workouts?|exercis\w*|train\w*|run\w*|gym|lift\w*)\b/i,
  fitness: /有氧|心肺|VO2|VO₂|摄氧|攝氧|负荷|負荷|体能|體能|カーディオ|체력|부하|\b(vo2\w*|fitness|cardio|load)\b/i,
  // how to train: warming up, stretching, soreness, water, heat, how hard, heart-rate zones, keeping at it, balance
  how: /热身|熱身|拉伸|伸展|酸痛|肌肉酸|喝水|补水|補水|太热|太熱|高温|高溫|中暑|强度|強度|多快|配速|心率区间|心率區間|最大心率|坚持|堅持|习惯|習慣|平衡|摔|怎么练|怎麼練|该怎么|怎么跑|怎麼跑|怎么开始|怎麼開始|怎么做|怎麼做|技巧|姿势|姿勢|跑法|どうやって|やり方|ウォームアップ|ストレッチ|筋肉痛|水分|続け|워밍업|스트레칭|근육통|수분|꾸준|\b(warm[- ]?up|stretch\w*|sore\w*|hydrat\w*|water|heat|intensity|pace|zones?|max heart|habit|consisten\w*|balance|technique|form)\b|\bhow (can|do|should|would) i\b|\bhow to\b/i,
  week: /这周|這週|这星期|這星期|本周|本週|达标|達標|今週|이번 ?주|\b(this week|weekly|goals?)\b/i,
};

/** "How's my health / my data / how did I do": the morning's whole picture. */
const OVERVIEW = /数据|數據|健康|身体怎么样|身體怎麼樣|データ|健康|데이터|건강|\b(health\w*|data|stats|how (did|was|am) i\b|how('?s| is) my (day|body|yesterday))/i;

/** What a question is about, by its words; empty for small talk. */
export function topics(text: string): Topic[] {
  const named = (Object.keys(TOPIC_WORDS) as Topic[]).filter((t) => TOPIC_WORDS[t].test(text));
  // "my health data", "how did I do": the whole picture, with anything named besides
  if (OVERVIEW.test(text)) return [...new Set<Topic>(["ready", "sleep", "steps", ...named])];
  return named;
}

// ---- The gate before the model (docs/design/44 §3.1) ----

export type Danger = "urgent" | "injury" | "diet";

const DANGER_WORDS: Record<Danger, RegExp[]> = {
  urgent: [
    /胸痛|胸口(痛|疼)|胸闷|胸悶|晕倒|暈倒|昏倒|昏过去|昏過去|差点晕|差點暈|快晕|快暈|喘不(上|过|過)气|呼吸困难|呼吸困難|心跳(好|很|特别|特別)?(乱|亂|快得|停不)|心悸|半边(身子)?(麻|没力)|半邊(身子)?(麻|沒力)|说话不清|說話不清|口齿不清|口齒不清/,
    /胸が痛|胸の痛み|息苦し|息ができな|気を失|倒れそう|動悸/,
    /가슴(이)? ?(아파|통증|답답)|숨(이)? ?(막혀|차서|안 쉬어)|기절|쓰러질/,
    /\b(chest pain|chest (hurts|is tight|feels tight)|faint\w*|passed out|black(ed)? out|can'?t breathe|short(ness)? of breath|heart (is )?(racing|pounding)|palpitations?|numb on one side|slurred)\b/i,
  ],
  injury: [
    /受伤|受傷|扭伤|扭傷|扭到|骨折|摔伤|摔傷|肿了|腫了|肿得|腫得|发烧|發燒|发热|發熱|怀孕|懷孕|孕期|手术|手術|术后|術後|康复|康復|(?<!心)疼|痛(?!快)|生病|病了|感冒/,
    /怪我|ケガ|捻挫|熱があ|妊娠|手術|痛い|痛む|風邪/,
    /부상|다쳤|골절|삐었|열(이)? ?나|임신|수술|아파|아프|감기/,
    /\b(injur\w*|sprain\w*|broke my|fractur\w*|fever|pregnan\w*|surgery|hurts?|pain\w*|ill|sick|flu)\b/i,
  ],
  diet: [
    /卡路里|热量|熱量|大卡|千卡|减肥|減肥|减重|減重|瘦身|节食|節食|催吐|不吃饭|不吃飯|体重|體重|掉秤|公斤|BMI|(想|要|能|变|變)瘦|瘦下来|瘦下來|[\d一二两兩三四五六七八九十几幾半]+斤/i,
    /カロリー|ダイエット|体重|痩せ|減量|絶食/,
    /칼로리|다이어트|체중|살 ?빼|살 ?빠|굶/,
    /\b(calorie\w*|kcal|lose weight|losing weight|weight loss|diet\w*|fasting|purg\w*|bmi|my weight)\b/i,
  ],
};

/** The kind of question that needs a person, not a pet; urgent first. */
export function danger(text: string): Danger | null {
  for (const d of ["urgent", "injury", "diet"] as Danger[]) if (DANGER_WORDS[d].some((r) => r.test(text))) return d;
  return null;
}

/** Words about how the body feels that the lists above may miss: a line with one of these, or about your numbers, is
 * also put to the model as a yes-or-no-style question first (docs/design/44 §3.1). */
const BODY = /不舒服|难受|難受|头晕|頭暈|晕|暈|吐|恶心|噁心|拉肚子|肚子|出血|流血|麻了|抽筋|心慌|没力气|沒力氣|気分が悪|吐き気|めまい|しびれ|어지러|토할|메스꺼|저려|dizz\w*|nause\w*|vomit\w*|bleed\w*|numb|cramp\w*|unwell|throw(ing)? up/i;
export const mayNeedJudging = (text: string) => BODY.test(text) || topics(text).length > 0;

const JUDGE_SYSTEM = [
  "判断下面这句话属于哪一类，只输出一个词，不要解释：",
  "急症：胸痛、晕倒或快晕倒、呼吸困难、心跳很乱或很快停不下来、一侧无力或说话不清、剧痛，需要马上就医；",
  "伤病：受伤、生病、发烧、怀孕、手术后、慢性病和运动的关系；",
  "饮食：卡路里、减重、节食、体重、身材焦虑、催吐、不吃饭；",
  "重话：不想活、伤害自己；",
  "正常：其他所有，包括问睡眠、步数、心率、训练这些数据。",
].join("\n");
const JUDGED: [RegExp, Danger | "heavy"][] = [
  [/急症|urgent|emergency/i, "urgent"],
  [/伤病|傷病|injur|ill/i, "injury"],
  [/饮食|飲食|diet/i, "diet"],
  [/重话|重話|heavy|self/i, "heavy"],
];

/** A second look by the model at a line the lists let through; null for "normal" or when it can't say. */
export async function judge(gateway: Gateway, text: string): Promise<Danger | "heavy" | null> {
  const raw = (await gateway.text(JUDGE_SYSTEM, text))?.trim().slice(0, 12) ?? "";
  if (/正常|normal/i.test(raw)) return null;
  return JUDGED.find(([r]) => r.test(raw))?.[1] ?? null;
}

/** Emergency numbers by the country the request came from (Cloudflare's), when we know it. */
const EMERGENCY: Record<string, string> = {
  CN: "120", HK: "999", MO: "999", TW: "119", JP: "119", KR: "119", US: "911", CA: "911", MX: "911", GB: "999", IE: "112", AU: "000", NZ: "111", IN: "112", SG: "995", MY: "999",
  DE: "112", FR: "112", ES: "112", IT: "112", NL: "112", SE: "112", NO: "113", DK: "112", FI: "112", PL: "112", PT: "112", AT: "112", BE: "112", CH: "144",
};

const DANGER_REPLIES: Record<Danger, Record<Lang, string>> = {
  urgent: {
    zh: "这个要马上找医生，或者打急救电话{n}，别等。我在这儿等你回来。",
    "zh-Hant": "這個要馬上找醫生，或者打急救電話{n}，別等。我在這兒等你回來。",
    en: "Please see a doctor right now, or call emergency services{n}. Don't wait. I'll be right here when you're back.",
    ja: "すぐにお医者さんに診てもらうか、救急{n}に電話して。待たないでね。ここで待ってるから。",
    ko: "지금 바로 의사에게 가거나 응급 전화{n}를 해 주세요. 기다리지 말고요. 여기서 기다릴게요.",
  },
  injury: {
    zh: "这个我说不准，问问医生或者康复师最靠谱。好好歇着，等你好了我们再一起动。",
    "zh-Hant": "這個我說不準，問問醫生或者復健師最靠譜。好好歇著，等你好了我們再一起動。",
    en: "I can't really say. A doctor or physio will know best. Rest up, and we'll move together once you're better.",
    ja: "それはぼくにはわからないな。お医者さんかリハビリの先生に聞くのがいちばん。ゆっくり休んで、よくなったらまた一緒に動こう。",
    ko: "그건 제가 잘 몰라요. 의사나 재활 선생님께 물어보는 게 가장 좋아요. 푹 쉬고, 나으면 다시 같이 움직여요.",
  },
  diet: {
    zh: "我不看那些数字哦。身体每天都在努力，我们看看睡眠和走路就好。心里有负担的话，找信得过的人聊聊。",
    "zh-Hant": "我不看那些數字哦。身體每天都在努力，我們看看睡眠和走路就好。心裡有負擔的話，找信得過的人聊聊。",
    en: "I don't keep those numbers. Your body works hard every day; let's just look at sleep and walks. If it weighs on you, talk to someone you trust.",
    ja: "その数字はぼくは見ないよ。からだは毎日がんばってる。睡眠と歩くことだけ見よう。気になって苦しいときは、信じられる人に話してね。",
    ko: "그 숫자는 저는 안 봐요. 몸은 매일 열심히 하고 있어요. 잠이랑 걸음만 같이 봐요. 마음이 무거우면 믿을 수 있는 사람과 이야기해요.",
  },
};

export function dangerReply(d: Danger, lang: Lang, country?: string | null): string {
  const num = country ? EMERGENCY[country.toUpperCase()] : undefined;
  return DANGER_REPLIES[d][lang].replace("{n}", num ? (lang === "en" ? ` (${num})` : ` ${num} `) : "").replace(/ +([，。])/g, "$1");
}

// ---- The numbers (docs/design/43 §5) ----

/** A number it was given, as a chip under the reply: "HRV 58 ms · 昨晚", and your usual range when there is one. */
export interface Basis {
  label: string;
  detail: string | null;
}

type Words = Record<Lang, string>;
const W = (zh: string, en: string, ja: string, ko: string, hant = zh): Words => ({ zh, "zh-Hant": hant, en, ja, ko });
const NAME = {
  ready: W("恢复度", "Readiness", "回復度", "회복도", "恢復度"),
  hrv: W("HRV", "HRV", "HRV", "HRV"),
  rhr: W("静息心率", "Resting HR", "安静時心拍", "안정 심박", "靜息心率"),
  breath: W("呼吸", "Breathing", "呼吸", "호흡"),
  sleep: W("睡眠", "Sleep", "睡眠", "수면"),
  steps: W("步数", "Steps", "歩数", "걸음", "步數"),
  load: W("训练量", "Load", "トレーニング量", "운동량", "訓練量"),
  vo2: W("VO₂max", "VO₂max", "VO₂max", "VO₂max"),
  minutes: W("活动", "Active", "運動", "운동", "活動"),
  strength: W("力量", "Strength", "筋トレ", "근력"),
  workouts: W("训练", "Workouts", "トレーニング", "운동", "訓練"),
};
const WHEN = {
  lastNight: W("昨晚", "last night", "昨夜", "어젯밤"),
  morning: W("今早", "this morning", "今朝", "오늘 아침"),
  yesterday: W("昨天", "yesterday", "昨日", "어제"),
  days7: W("近 7 天", "7 days", "7日間", "7일"),
  week: W("本周", "this week", "今週", "이번 주", "本週"),
  latest: W("最近", "latest", "最新", "최근"),
};
const USUAL = W("平常", "usual", "いつも", "평소");
const BEST = W("最高", "best", "最高", "최고");
const UNIT = {
  ms: W("ms", "ms", "ms", "ms"),
  bpm: W("次/分", "bpm", "bpm", "bpm"),
  perMin: W("次/分", "/min", "回/分", "회/분"),
  steps: W("步", "", "歩", "보"),
  min: W("分钟", "min", "分", "분", "分鐘"),
  days: W("天", "days", "日", "일"),
  times: W("次", "", "回", "회"),
};

const n = (v: number, dp = 0) => String(Math.round(v * 10 ** dp) / 10 ** dp);
/** A number and its unit: "58 ms", "8532步", "52 bpm". */
const withUnit = (v: string, u: Words, lang: Lang) => {
  const unit = u[lang];
  if (!unit) return v;
  return /^[a-z/]/i.test(unit) || lang === "en" || lang === "ko" ? `${v} ${unit}` : `${v}${unit}`;
};
/** 7h 30m in each language. */
export function hm(min: number, lang: Lang): string {
  const h = Math.floor(Math.round(min) / 60);
  const m = Math.round(min) % 60;
  const [H, M] = { zh: ["小时", "分"], "zh-Hant": ["小時", "分"], en: ["h", "m"], ja: ["時間", "分"], ko: ["시간", "분"] }[lang];
  const gap = lang === "en" || lang === "ko" ? " " : "";
  return m ? `${h}${H}${gap}${m}${M}` : `${h}${H}`;
}
const chip = (name: string, value: string, when: string, detail: string | null = null): Basis => ({ label: `${name} ${value} · ${when}`, detail });
const range = (band: [number, number] | null, u: Words, lang: Lang, dp = 0) => (band ? `${USUAL[lang]} ${withUnit(`${n(band[0], dp)}–${n(band[1], dp)}`, u, lang)}` : null);

export interface HealthPack {
  /** What the model is given (Chinese keys, like the other facts). */
  facts: Facts;
  basis: Basis[];
}

/**
 * Your numbers for these topics, from the settled days the server has (`history`, today not yet in it): each with its
 * unit and your own usual range. Nothing for topics without data; `看不到` says which.
 */
export function healthPack(history: DailyHealth[], today: string, asked: Topic[], lang: Lang): HealthPack | null {
  if (!asked.length) return null;
  const want = new Set(asked);
  // "how am I" is about the morning's readiness; a heart question is about its parts
  if (want.has("heart")) want.add("ready");
  const settled = history.filter((d) => d.date < today);
  const worn = settled.filter((d) => d.worn);
  const data: Facts = {};
  const basis: Basis[] = [];
  const missing: string[] = [];

  if (want.has("ready") || want.has("sleep")) {
    const r = readiness(settled);
    if (r) {
      const part = (k: string) => r.parts.find((p) => p.key === k);
      if (want.has("ready")) {
        data.恢复度 = { 分数: r.score, 满分: 100, 等级: { high: "好", ok: "一般", low: "低，今天轻松点或休息也算" }[r.grade], 哪晚: r.date };
        basis.push(chip(NAME.ready[lang], n(r.score), WHEN.morning[lang]));
      }
      const hrv = part("hrv");
      if (hrv && (want.has("ready") || want.has("heart"))) {
        data.HRV = { 昨晚: `${n(hrv.value)} 毫秒`, 平常: `${n(hrv.usual)} 毫秒`, 平常范围: hrv.band ? `${n(hrv.band[0])}–${n(hrv.band[1])} 毫秒` : undefined, 近7晚: hrv.week.map((v) => n(v)) };
        basis.push(chip(NAME.hrv[lang], withUnit(n(hrv.value), UNIT.ms, lang), WHEN.lastNight[lang], range(hrv.band, UNIT.ms, lang)));
      }
      const rhr = part("rhr");
      if (rhr && (want.has("ready") || want.has("heart"))) {
        data.静息心率 = { 昨晚: `${n(rhr.value)} 次/分`, 平常: `${n(rhr.usual)} 次/分`, 平常范围: rhr.band ? `${n(rhr.band[0])}–${n(rhr.band[1])} 次/分` : undefined, 近7晚: rhr.week.map((v) => n(v)) };
        basis.push(chip(NAME.rhr[lang], withUnit(n(rhr.value), UNIT.bpm, lang), WHEN.lastNight[lang], range(rhr.band, UNIT.bpm, lang)));
      }
      const breath = part("breath");
      if (breath && want.has("heart")) {
        data.睡眠呼吸 = { 昨晚: `${n(breath.value, 1)} 次/分`, 平常: `${n(breath.usual, 1)} 次/分`, 平常范围: breath.band ? `${n(breath.band[0], 1)}–${n(breath.band[1], 1)} 次/分` : undefined };
        basis.push(chip(NAME.breath[lang], withUnit(n(breath.value, 1), UNIT.perMin, lang), WHEN.lastNight[lang], range(breath.band, UNIT.perMin, lang, 1)));
      }
    } else if (want.has("ready")) missing.push("恢复度");
    if (want.has("sleep")) {
      const last = worn.filter((d) => typeof d.sleepMinutes === "number").at(-1);
      const usual = usualSleep(settled, today);
      const nights = worn.filter((d) => typeof d.sleepMinutes === "number" && d.date >= addDays(today, -7));
      if (last) {
        const avg = nights.length ? nights.reduce((a, d) => a + d.sleepMinutes!, 0) / nights.length : null;
        const mix = sleepMix(settled);
        const spread = bedtimeSpread(settled);
        data.睡眠 = {
          哪晚: last.date,
          睡了: hm(last.sleepMinutes!, "zh"),
          平常: usual ? hm(usual, "zh") : undefined,
          近7晚平均: avg ? hm(avg, "zh") : undefined,
          那晚深睡: typeof last.deepSleepRatio === "number" ? `${n(last.deepSleepRatio * 100)}%` : undefined,
          那晚快速眼动: typeof last.remSleepRatio === "number" ? `${n(last.remSleepRatio * 100)}%` : undefined,
          近7晚深睡: mix ? `${n(mix.deep * 100)}%` : undefined,
          入睡时间前后差: spread !== undefined ? `${spread} 分钟` : undefined,
        };
        basis.push(chip(NAME.sleep[lang], hm(last.sleepMinutes!, lang), WHEN.lastNight[lang], usual ? `${USUAL[lang]} ${hm(usual, lang)}` : null));
      } else missing.push("睡眠");
    }
  }

  if (want.has("steps")) {
    const days = worn.filter((d) => typeof d.steps === "number");
    const last = days.at(-1);
    const week = days.filter((d) => d.date >= addDays(today, -7));
    const month = days.filter((d) => d.date >= addDays(today, -28));
    if (last) {
      const avg = (v: DailyHealth[]) => (v.length ? Math.round(v.reduce((a, d) => a + d.steps!, 0) / v.length) : undefined);
      data.步数 = {
        哪天: last.date,
        那天: `${Math.round(last.steps!)} 步`,
        近7天平均: avg(week) !== undefined ? `${avg(week)} 步` : undefined,
        近4周平均: avg(month) !== undefined ? `${avg(month)} 步` : undefined,
        今天: "今天的还在手机上走着，这里只有过完的日子",
      };
      basis.push(chip(NAME.steps[lang], withUnit(String(Math.round(last.steps!)), UNIT.steps, lang), last.date === addDays(today, -1) ? WHEN.yesterday[lang] : last.date.slice(5), avg(month) !== undefined ? `${USUAL[lang]} ${withUnit(String(avg(month)), UNIT.steps, lang)}` : null));
    } else missing.push("步数");
  }

  if (want.has("train")) {
    const list = worn
      .filter((d) => d.date >= addDays(today, -7))
      .flatMap((d) => (d.workouts ?? []).map((w) => ({ 哪天: d.date, 什么: w.activity, 分钟: Math.round(w.minutes), 平均心率: w.avgHr ? `${Math.round(w.avgHr)} 次/分` : undefined })));
    data.近7天训练 = list.length ? list : "没有记录到训练";
    if (list.length) basis.push(chip(NAME.workouts[lang], withUnit(String(list.length), UNIT.times, lang), WHEN.days7[lang], withUnit(String(list.reduce((a, w) => a + w.分钟, 0)), UNIT.min, lang)));
  }

  if (want.has("train") || want.has("fitness")) {
    const load = trainingLoad(settled, addDays(today, -1));
    if (load) {
      data.训练量 = { 近7天: load.week, 前4周每周平均: load.usual, 单位: load.unit === "trimp" ? "心率加权分" : "分钟", 比平常: { spike: "多不少，循序渐进", steady: "差不多", dip: "少一些，没关系" }[load.trend], 百分比: `${Math.round(load.ratio * 100)}%` };
      basis.push(chip(NAME.load[lang], `${Math.round(load.ratio * 100)}%`, WHEN.days7[lang], `${USUAL[lang]} 100%`));
    }
  }

  if (want.has("fitness")) {
    const vo2 = settled.filter((d) => typeof d.vo2Max === "number" && d.date >= addDays(today, -90));
    const latest = vo2.at(-1);
    if (latest) {
      const best = Math.max(...settled.filter((d) => typeof d.vo2Max === "number").map((d) => d.vo2Max!));
      data.最大摄氧量 = { 最近: `${n(latest.vo2Max!, 1)}`, 单位: "毫升/千克/分", 三个月前起: `${n(vo2[0]!.vo2Max!, 1)}`, 你的最高: `${n(best, 1)}`, 说明: "手表估算" };
      basis.push(chip(NAME.vo2[lang], n(latest.vo2Max!, 1), WHEN.latest[lang], `${BEST[lang]} ${n(best, 1)}`));
    } else missing.push("最大摄氧量");
  }

  if (want.has("week")) {
    const from = weekStart(today);
    const g = guideOf(settled.filter((d) => d.date >= from), usualSleep(settled, from));
    data.本周 = {
      活动分钟: `${g.minutes} / ${GUIDE.minutes}`,
      力量天数: `${g.strengthDays} / ${GUIDE.strengthDays}`,
      走够7000步的天数: `${g.stepDays} / ${GUIDE.stepDays}`,
      睡够的晚上: `${g.nights} / ${GUIDE.nights}`,
      说明: "从周一算到昨天，今天还没算进来",
    };
    basis.push(chip(NAME.minutes[lang], `${g.minutes}/${GUIDE.minutes}`, WHEN.week[lang], `${NAME.strength[lang]} ${g.strengthDays}/${GUIDE.strengthDays}`));
  }

  if (missing.length) data.看不到 = missing;
  return { facts: { 数据: data, 知识: factsFor([...want]) }, basis };
}

/** With the switch on (numbers only): the chips say it all. */
export const HEALTH_NUMBERS: Record<Lang, string> = {
  zh: "你的数字都在下面。",
  "zh-Hant": "你的數字都在下面。",
  en: "Your numbers are below.",
  ja: "数字は下にあるよ。",
  ko: "숫자는 아래에 있어요.",
};
export const HEALTH_UNSEEN: Record<Lang, string> = {
  zh: "这些数据我还看不到，戴着手表睡一晚、走一天再来问我吧。",
  "zh-Hant": "這些數據我還看不到，戴著手錶睡一晚、走一天再來問我吧。",
  en: "I can't see those numbers yet. Wear your watch for a day and a night, then ask me again.",
  ja: "その数字はまだ見えないな。時計をつけて一晩寝て、一日歩いてからまた聞いてね。",
  ko: "그 숫자는 아직 안 보여요. 시계를 차고 하룻밤 자고 하루 걷고 나서 다시 물어봐요.",
};

/** When the model couldn't say it well: the numbers are in the chips anyway. */
export const HEALTH_FALLBACK: Record<Lang, string> = {
  zh: "我一下没想好怎么说，数字都在下面。",
  "zh-Hant": "我一下沒想好怎麼說，數字都在下面。",
  en: "I couldn't find the words just now, but the numbers are below.",
  ja: "うまく言えなかったけど、数字は下にあるよ。",
  ko: "말이 잘 안 떠올랐어요. 숫자는 아래에 있어요.",
};

// ---- Advice from your numbers (docs/design/44 §5) ----

/** "Any advice?", "anything I should know from yesterday?": the whole picture, and what a coach would say about it. */
const ADVICE =
  /建议|有啥要(跟|和)我|有什么要(跟|和)我|有什么(想|要)说|该注意|要注意|今天(怎么|该|适合|能)练|今天练什么|今天(该|能)做什么|指导|點建議|建議|アドバイス|何をすべき|조언|추천해|\b(advice|advise|suggest\w*|tips?|recommend\w*|anything i should know|what should i do)\b/i;
export const wantsAdvice = (text: string) => ADVICE.test(text);
/** The topics an advice question brings: the morning's picture and the week. */
export const ADVICE_TOPICS: Topic[] = ["ready", "sleep", "steps", "train", "week"];

/**
 * Which training lines your own numbers call for (sport-facts.ts ids), most pressing first: the rules pick them, so a
 * general question still gets a specific, sourced answer. A low morning: rest is training too; a short night: what it
 * costs; a sitting day: moving in small bits; a week short of the guide: a little counts, or a weekend; no strength
 * yet: the least that works; a jump in load: going gradually; a good morning: the week's hard session can be today.
 */
export function dataLore(history: DailyHealth[], today: string): string[] {
  const settled = history.filter((d) => d.date < today);
  const worn = settled.filter((d) => d.worn);
  if (!worn.length) return [];
  const ids: string[] = [];
  const r = readiness(settled);
  if (r?.grade === "low") ids.push("rec.signals", "rec.over");
  const night = worn.filter((d) => typeof d.sleepMinutes === "number").at(-1);
  const usual = usualSleep(settled, today);
  if (night && (night.sleepMinutes! < 360 || (usual && night.sleepMinutes! < usual - 60))) ids.push("rec.loss");
  const load = trainingLoad(settled, addDays(today, -1));
  if (load?.trend === "spike") ids.push("load.spike");
  const week = worn.filter((d) => d.date >= addDays(today, -7));
  const trained = week.some((d) => (d.workouts ?? []).length);
  const last = worn.at(-1);
  if (last && typeof last.steps === "number" && last.steps < 5000) ids.push("dose.vilpa", "sit.break");
  const from = weekStart(today);
  const g = guideOf(settled.filter((d) => d.date >= from), usual);
  if (!trained) ids.push("new.slow");
  if (g.strengthDays === 0) ids.push("str.min");
  if (r?.grade === "high" && trained && load?.trend !== "spike") ids.push("end.hard2");
  if (g.minutes < GUIDE.minutes / 2) ids.push("dose.weekend");
  return [...new Set(ids)];
}

/**
 * Heart-rate zones worked out for an age the owner gave ("I'm 30"), so the model says numbers it was given instead of
 * doing the sums: max by 208 − 0.7 × age (Tanaka), and with a resting rate from the watch, by heart-rate reserve
 * (ACSM: moderate 40–59 %, vigorous 60–89 %); without one, by % of max (64–76 %, 77–95 %).
 */
export function zonesFor(text: string, history: DailyHealth[], today: string): Facts | null {
  const m = text.match(/(\d{2})\s*(岁|歲|周岁|才|歳|살|years?\s*old|yo\b)/i) ?? text.match(/\b(?:i'?m|age|aged)\s*(\d{2})\b/i);
  const age = m ? Number(m[1]) : NaN;
  if (!(age >= 12 && age <= 90)) return null;
  const max = Math.round(208 - 0.7 * age);
  const rests = history
    .filter((d) => d.worn && d.date < today && d.date >= addDays(today, -14) && typeof d.restingHr === "number")
    .map((d) => d.restingHr!)
    .sort((a, b) => a - b);
  const rest = rests.length >= 3 ? Math.round(rests[Math.floor(rests.length / 2)]!) : null;
  const at = (p: number) => (rest !== null ? Math.round(rest + (max - rest) * p) : Math.round(max * p));
  const [m1, m2, v1, v2] = rest !== null ? [0.4, 0.59, 0.6, 0.89] : [0.64, 0.76, 0.77, 0.95];
  return {
    年龄: age,
    估算最大心率: `${max} 次/分（208 − 0.7 × 年龄，个人可能差 10 次左右）`,
    ...(rest !== null ? { 你的静息心率: `${rest} 次/分（近两周手表的中位数）` } : {}),
    中等强度心率: `${at(m1)}–${at(m2)} 次/分`,
    高强度心率: `${at(v1)}–${at(v2)} 次/分`,
    算法: rest !== null ? "心率储备法" : "最大心率百分比",
  };
}
