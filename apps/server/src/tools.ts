import { z } from "zod";

// What the pet can do when told (docs/design/45): the tools a talk answer may call, how they are put to the model, and
// what is kept of what it asked for. Phase 1: moving about the island and opening pages, all done on the phone; and the
// garden (docs/design/46 §6): planting and picking, offered only when there is something to plant or pick.

/** Each tool and the arguments it takes, with the words the model sees for them. */
export const TOOLS = {
  go: { pond: "池塘", fire: "火堆", tent: "帐篷（家）", board: "告示板", mailbox: "信箱", come: "到主人跟前" },
  do: { hop: "跳一下", dance: "跳舞", sleep: "去睡觉", swim: "去池塘洗澡", pet: "撒娇让主人摸摸" },
  open: {
    today: "今天页",
    steps: "今天的步数详情",
    pet: "宠物页（进化、能力）",
    dex: "图鉴",
    friends: "好友",
    keepsakes: "收藏（明信片、记忆）",
    data: "数据页（每天的状态）",
    board: "告示板（打工、上课、旅行）",
    room: "帐篷里的房间",
  },
  garden: { plant: "把空菜地都种上（用口袋里的种子）", harvest: "把熟了的菜都收了" },
  // phase 2: these take its time or the day's one go, so they come back as a card for the owner to say yes to
  work: { courier: "去送快递", shop: "去小店看店", porter: "去搬货", guide: "去当向导" },
  study: { hp: "去上体力课", recovery: "去上恢复课", attack: "去上攻击课", speed: "去上速度课", defense: "去上防御课" },
  trip: { meadow: "去花草地旅行", forest: "去森林旅行", seaside: "去海边旅行", mountain: "去雪山旅行" },
} as const;

export type ToolName = keyof typeof TOOLS;

const args = <T extends ToolName>(t: T) => Object.keys(TOOLS[t]) as [keyof (typeof TOOLS)[T] & string, ...(keyof (typeof TOOLS)[T] & string)[]];
/** The actions part of a talk answer's schema, from the table above: each tool with only its own arguments. */
export const ACTIONS = z
  .array(
    z.discriminatedUnion("tool", [
      z.object({ tool: z.literal("go"), arg: z.enum(args("go")) }),
      z.object({ tool: z.literal("do"), arg: z.enum(args("do")) }),
      z.object({ tool: z.literal("open"), arg: z.enum(args("open")) }),
      z.object({ tool: z.literal("garden"), arg: z.enum(args("garden")) }),
      z.object({ tool: z.literal("work"), arg: z.enum(args("work")) }),
      z.object({ tool: z.literal("study"), arg: z.enum(args("study")) }),
      z.object({ tool: z.literal("trip"), arg: z.enum(args("trip")) }),
    ]),
  )
  .catch([]);
export interface TalkAction {
  tool: ToolName;
  arg: string;
  /** Not done on its own: a card under its answer, done only if the owner says yes (docs/design/45 §5). */
  confirm?: boolean;
}

/** Tools that cost time or the day's one go: asked, not done. */
export const ASKS: readonly ToolName[] = ["work", "study", "trip"];

/** At most this many in one answer. */
export const MAX_ACTIONS = 2;

/** Out working, at class or travelling: it isn't on the island, so it can't walk about there. */
const onIsland = (tool: ToolName) => tool !== "open";
// (work, study and trip all start from the island too: away, it can't set off on another)

/** What can be done now. The garden (the game's gardenCan): planting needs a seed and an empty bed, picking something
 *  growing. And what it could go and do (phase 2): the jobs open to it if it hasn't worked today, the courses if it
 *  hasn't studied, the places if it isn't away. Not given: none of it. */
export interface GardenCan {
  plant: boolean;
  harvest: boolean;
  work?: string[];
  study?: string[];
  trip?: string[];
}
const allowed = (tool: ToolName, arg: string, can?: GardenCan) => {
  if (tool === "garden") return !!can?.[arg as "plant" | "harvest"];
  if (tool === "work" || tool === "study" || tool === "trip") return !!can?.[tool]?.includes(arg);
  return true;
};

/** The tools part of the talk prompt: what it may do now, and when to. */
export function toolsPrompt(out: boolean, garden?: GardenCan): string {
  const list = (Object.keys(TOOLS) as ToolName[])
    .filter((t) => !out || !onIsland(t))
    .map((t) => [t, Object.entries(TOOLS[t]).filter(([k]) => allowed(t, k, garden))] as const)
    .filter(([, args]) => args.length)
    .map(([t, args]) => `${t}（${{ go: "走到", do: "做", open: "帮主人打开", garden: "在菜园", work: "打工，要主人点头", study: "上课，要主人点头", trip: "旅行，要主人点头" }[t]}）：${args.map(([k, v]) => `${k} ${v}`).join("，")}`)
    .join("；");
  return [
    `你可以用 actions 让自己动起来，或帮主人打开 App 里的页面，最多 ${MAX_ACTIONS} 个，每个是 {"tool":"…","arg":"…"}。能用的：${list}。`,
    "只在主人让你去做、或明显想看某一页时才用（“去池塘玩”“跳个舞”“我想看看步数”“打开图鉴”）；主人说“去睡觉吧”“快去睡”是叫你去睡，用 do sleep；主人想看某一页时，就算你也回答了，也要 open 那一页。闲聊、提问、心情都不用，actions 填 []。",
    "用了就在 reply 里自然地说你正在做（比如“走去池塘咯”“给你打开图鉴啦”），不要说你做不到的事。",
    "work、study、trip 不会马上去：主人会看到一张卡，点了才去。用了就在 reply 里问一句（“那我去送快递？”“想去海边，好不好？”），不要说已经去了。主人让你去打工、上课、旅行，或者你们聊到今天去做什么时才用。",
    out ? "你现在出门在外，不在岛上，不能在岛上走动或做动作；主人让你去哪，就说等你回来再去。" : "",
  ]
    .filter(Boolean)
    .join("\n");
}

/** What is kept of the actions the model asked for: known tools with a known argument, the ones it can do now, no
 *  repeats, at most MAX_ACTIONS. Anything else is dropped without a word. */
export function saneActions(raw: unknown, out: boolean, garden?: GardenCan): TalkAction[] {
  if (!Array.isArray(raw)) return [];
  const kept: TalkAction[] = [];
  for (const a of raw) {
    if (!a || typeof a !== "object") continue;
    const { tool, arg } = a as { tool?: unknown; arg?: unknown };
    if (typeof tool !== "string" || typeof arg !== "string" || !(tool in TOOLS)) continue;
    const t = tool as ToolName;
    if (!(arg in TOOLS[t]) || (out && onIsland(t)) || !allowed(t, arg, garden)) continue;
    if (kept.some((k) => k.tool === t && k.arg === arg)) continue;
    kept.push(ASKS.includes(t) ? { tool: t, arg, confirm: true } : { tool: t, arg });
    if (kept.length === MAX_ACTIONS) break;
  }
  return kept;
}

/** Plain commands caught from the words themselves, so they work even when the model only talks (it answers "how many
 *  steps" with the number and forgets to open the page): asking to see a page, or telling it to go or do something.
 *  Only clear imperatives to the pet — "我去睡觉了" is the owner going to bed, "去睡觉吧" is the pet sent to bed. */
const QUICK: { re: RegExp; tool: ToolName; arg: string }[] = [
  { re: /(看看|看下|看一下|打开|给我看|show me|open).{0,8}(步数|走了多少|steps?\b)|(步数|steps?).{0,4}(详情|页)/i, tool: "open", arg: "steps" },
  { re: /(看看|打开|给我看|show me|open).{0,6}(图鉴|dex\b|collection of monsters)/i, tool: "open", arg: "dex" },
  { re: /(看看|打开|给我看|show me|open).{0,6}(好友|朋友们|friends)/i, tool: "open", arg: "friends" },
  { re: /(看看|打开|给我看|show me|open).{0,6}(数据|data\b)/i, tool: "open", arg: "data" },
  { re: /(看看|打开|给我看|show me|open).{0,6}(告示板|打工|上课|旅行|board\b)/i, tool: "open", arg: "board" },
  { re: /(看看|打开|给我看|show me|open).{0,6}(进化|宠物页|你的能力|evolution)/i, tool: "open", arg: "pet" },
  { re: /(^|[，,。！!\s])(你)?(快|先)?去睡(觉)?(吧|啦)|go to (bed|sleep)\b/i, tool: "do", arg: "sleep" },
  { re: /跳(个|支)?舞|dance for me|do a dance/i, tool: "do", arg: "dance" },
  { re: /(去|到)池塘|go to the pond/i, tool: "go", arg: "pond" },
  { re: /(去|到)火堆|go to the fire/i, tool: "go", arg: "fire" },
  { re: /^(过来|来这里|到我这来|come here)/i, tool: "go", arg: "come" },
  { re: /(去|快|帮我)?种(点|些)?(菜|种子)|把(种子|菜)种上|plant (some |the )?(seeds?|veg)/i, tool: "garden", arg: "plant" },
  { re: /(收|摘)(点|些)?菜|把菜收了|harvest (the )?(veg|crops|garden)|pick the (veg|crops)/i, tool: "garden", arg: "harvest" },
];

/** The model's actions, with any plain command in the owner's words it left out added (still checked, at most two). */
export function withQuick(text: string, asked: TalkAction[], out: boolean, garden?: GardenCan): TalkAction[] {
  const quick = QUICK.filter((q) => q.re.test(text)).map((q) => ({ tool: q.tool, arg: q.arg }));
  return saneActions([...asked, ...quick], out, garden);
}

type Lang = "zh" | "zh-Hant" | "en" | "ja" | "ko";

/** What it says to a plain command, by what it does (no model, so instant and the same every time). */
const SAYS: Record<string, Record<Lang, string>> = {
  "go:come": { zh: "来啦来啦！", "zh-Hant": "來啦來啦！", en: "Coming!", ja: "いま行くね！", ko: "지금 갈게!" },
  go: { zh: "走咯～", "zh-Hant": "走囉～", en: "On my way!", ja: "行ってくるね！", ko: "가 볼게!" },
  "do:sleep": { zh: "那我去睡一会儿啦～", "zh-Hant": "那我去睡一會兒啦～", en: "Off for a nap!", ja: "ちょっと寝てくるね～", ko: "잠깐 자고 올게~" },
  "do:dance": { zh: "看我跳！", "zh-Hant": "看我跳！", en: "Watch me dance!", ja: "見ててね！", ko: "춤춰 볼게!" },
  "do:swim": { zh: "洗澡去咯～", "zh-Hant": "洗澡去囉～", en: "Bath time!", ja: "お風呂行ってくる！", ko: "목욕하러 갈게!" },
  do: { zh: "嘿！", "zh-Hant": "嘿！", en: "Hey!", ja: "えいっ！", ko: "얍!" },
  open: { zh: "给你打开啦～", "zh-Hant": "幫你打開囉～", en: "Here you go!", ja: "開くね！", ko: "열어 줄게!" },
  "garden:plant": { zh: "种下去咯～", "zh-Hant": "種下去囉～", en: "Planting!", ja: "植えてくるね！", ko: "심으러 갈게!" },
  "garden:harvest": { zh: "收菜去咯！", "zh-Hant": "收菜去囉！", en: "Off to pick them!", ja: "収穫してくるね！", ko: "수확하러 갈게!" },
  garden: { zh: "去菜园咯～", "zh-Hant": "去菜園囉～", en: "To the garden!", ja: "畑に行くね！", ko: "밭에 갈게!" },
};

/** A line that is only a command ("跳个舞", "去睡觉吧", "看看步数"): short, nothing in it to remember or answer.
 *  It is done and answered here, without the model, and doesn't use up a turn. Null when it's more than that. */
export function commandOnly(text: string, out: boolean, memorable: RegExp, garden?: GardenCan): { actions: TalkAction[]; reply: (lang: Lang) => string } | null {
  const t = text.trim();
  const short = /[\u3040-\u30ff\u3400-\u9fff\uac00-\ud7af]/.test(t) ? [...t].length <= 12 : t.split(/\s+/).length <= 6;
  if (!short || memorable.test(t) || /[?？]/.test(t)) return null;
  const actions = withQuick(t, [], out, garden);
  if (!actions.length) return null;
  const a = actions[0]!;
  const says = SAYS[`${a.tool}:${a.arg}`] ?? SAYS[a.tool]!;
  return { actions, reply: (lang) => says[lang] };
}
