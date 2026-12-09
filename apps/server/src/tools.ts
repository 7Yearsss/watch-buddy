import { z } from "zod";

// What the pet can do when told (docs/design/45): the tools a talk answer may call, how they are put to the model, and
// what is kept of what it asked for. Phase 1: moving about the island and opening pages, all done on the phone.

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
    ]),
  )
  .catch([]);
export interface TalkAction {
  tool: ToolName;
  arg: string;
}

/** At most this many in one answer. */
export const MAX_ACTIONS = 2;

/** Out working, at class or travelling: it isn't on the island, so it can't walk about there. */
const onIsland = (tool: ToolName) => tool !== "open";

/** The tools part of the talk prompt: what it may do now, and when to. */
export function toolsPrompt(out: boolean): string {
  const list = (Object.keys(TOOLS) as ToolName[])
    .filter((t) => !out || !onIsland(t))
    .map((t) => `${t}（${{ go: "走到", do: "做", open: "帮主人打开" }[t]}）：${Object.entries(TOOLS[t]).map(([k, v]) => `${k} ${v}`).join("，")}`)
    .join("；");
  return [
    `你可以用 actions 让自己动起来，或帮主人打开 App 里的页面，最多 ${MAX_ACTIONS} 个，每个是 {"tool":"…","arg":"…"}。能用的：${list}。`,
    "只在主人让你去做、或明显想看某一页时才用（“去池塘玩”“跳个舞”“我想看看步数”“打开图鉴”）；主人说“去睡觉吧”“快去睡”是叫你去睡，用 do sleep；主人想看某一页时，就算你也回答了，也要 open 那一页。闲聊、提问、心情都不用，actions 填 []。",
    "用了就在 reply 里自然地说你正在做（比如“走去池塘咯”“给你打开图鉴啦”），不要说你做不到的事。",
    out ? "你现在出门在外，不在岛上，不能在岛上走动或做动作；主人让你去哪，就说等你回来再去。" : "",
  ]
    .filter(Boolean)
    .join("\n");
}

/** What is kept of the actions the model asked for: known tools with a known argument, the ones it can do now, no
 *  repeats, at most MAX_ACTIONS. Anything else is dropped without a word. */
export function saneActions(raw: unknown, out: boolean): TalkAction[] {
  if (!Array.isArray(raw)) return [];
  const kept: TalkAction[] = [];
  for (const a of raw) {
    if (!a || typeof a !== "object") continue;
    const { tool, arg } = a as { tool?: unknown; arg?: unknown };
    if (typeof tool !== "string" || typeof arg !== "string" || !(tool in TOOLS)) continue;
    const t = tool as ToolName;
    if (!(arg in TOOLS[t]) || (out && onIsland(t))) continue;
    if (kept.some((k) => k.tool === t && k.arg === arg)) continue;
    kept.push({ tool: t, arg });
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
];

/** The model's actions, with any plain command in the owner's words it left out added (still checked, at most two). */
export function withQuick(text: string, asked: TalkAction[], out: boolean): TalkAction[] {
  const quick = QUICK.filter((q) => q.re.test(text)).map((q) => ({ tool: q.tool, arg: q.arg }));
  return saneActions([...asked, ...quick], out);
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
};

/** A line that is only a command ("跳个舞", "去睡觉吧", "看看步数"): short, nothing in it to remember or answer.
 *  It is done and answered here, without the model, and doesn't use up a turn. Null when it's more than that. */
export function commandOnly(text: string, out: boolean, memorable: RegExp): { actions: TalkAction[]; reply: (lang: Lang) => string } | null {
  const t = text.trim();
  const short = /[\u3040-\u30ff\u3400-\u9fff\uac00-\ud7af]/.test(t) ? [...t].length <= 12 : t.split(/\s+/).length <= 6;
  if (!short || memorable.test(t) || /[?？]/.test(t)) return null;
  const actions = withQuick(t, [], out);
  if (!actions.length) return null;
  const a = actions[0]!;
  const says = SAYS[`${a.tool}:${a.arg}`] ?? SAYS[a.tool]!;
  return { actions, reply: (lang) => says[lang] };
}
