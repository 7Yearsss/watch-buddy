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
    "只在主人让你去做、或明显想看某一页时才用（“去池塘玩”“跳个舞”“去睡吧”“我想看看步数”“打开图鉴”）；闲聊、提问、心情都不用，actions 填 []。",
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
