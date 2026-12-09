import { describe, expect, it } from "vitest";
import { MAX_ACTIONS, saneActions, toolsPrompt } from "../src/tools";

describe("talk tools (docs/design/45)", () => {
  it("keeps known tools with known arguments, without repeats, at most two", () => {
    expect(
      saneActions(
        [
          { tool: "go", arg: "pond" },
          { tool: "go", arg: "pond" },
          { tool: "fly", arg: "moon" },
          { tool: "open", arg: "settings" },
          { tool: "do", arg: "dance" },
          { tool: "open", arg: "dex" },
        ],
        false,
      ),
    ).toEqual([
      { tool: "go", arg: "pond" },
      { tool: "do", arg: "dance" },
    ]);
    expect(MAX_ACTIONS).toBe(2);
  });

  it("drops what isn't a list of actions", () => {
    expect(saneActions(null, false)).toEqual([]);
    expect(saneActions("go pond", false)).toEqual([]);
    expect(saneActions([{ tool: "go" }, 3, null], false)).toEqual([]);
  });

  it("out of the island: pages only, and the prompt says so", () => {
    expect(saneActions([{ tool: "go", arg: "pond" }, { tool: "open", arg: "board" }], true)).toEqual([{ tool: "open", arg: "board" }]);
    expect(toolsPrompt(true)).toContain("出门在外");
    expect(toolsPrompt(true)).not.toContain("go（");
    expect(toolsPrompt(false)).toContain("go（");
  });
});

describe("plain commands from the words", () => {
  it("adds what the model left out, and not for the owner's own plans", async () => {
    const { withQuick } = await import("../src/tools");
    expect(withQuick("我想看看今天走了多少步", [], false)).toEqual([{ tool: "open", arg: "steps" }]);
    expect(withQuick("很晚了，去睡觉吧", [], false)).toEqual([{ tool: "do", arg: "sleep" }]);
    expect(withQuick("Show me my dex", [], false)).toEqual([{ tool: "open", arg: "dex" }]);
    expect(withQuick("我去睡觉了", [], false)).toEqual([]);
    expect(withQuick("你今天开心吗", [], false)).toEqual([]);
    expect(withQuick("去池塘边玩一会儿吧", [{ tool: "go", arg: "pond" }], false)).toEqual([{ tool: "go", arg: "pond" }]);
    expect(withQuick("去池塘洗个澡", [], true)).toEqual([]);
  });
});

describe("a plain command", () => {
  it("is answered without the model and uses no turn; a longer line goes to the model", async () => {
    const { commandOnly } = await import("../src/tools");
    const { MEMORABLE } = await import("../src/ai");
    const c = commandOnly("跳个舞", false, MEMORABLE);
    expect(c?.actions).toEqual([{ tool: "do", arg: "dance" }]);
    expect(c?.reply("zh")).toBe("看我跳！");
    expect(commandOnly("Show me my dex", false, MEMORABLE)?.reply("en")).toBe("Here you go!");
    expect(commandOnly("跳个舞吧，我今天考完试了好开心", false, MEMORABLE)).toBeNull();
    expect(commandOnly("你能跳舞吗？", false, MEMORABLE)).toBeNull();
    expect(commandOnly("你今天开心吗", false, MEMORABLE)).toBeNull();
    expect(commandOnly("去池塘", true, MEMORABLE)).toBeNull();
  });
});

describe("the garden by talk (docs/design/46 §6)", () => {
  it("is offered and kept only when there is something to plant or pick, and never while out", async () => {
    const { commandOnly, withQuick } = await import("../src/tools");
    const { MEMORABLE } = await import("../src/ai");
    const both = { plant: true, harvest: true };
    expect(saneActions([{ tool: "garden", arg: "plant" }], false)).toEqual([]);
    expect(saneActions([{ tool: "garden", arg: "plant" }, { tool: "garden", arg: "harvest" }], false, { plant: false, harvest: true })).toEqual([{ tool: "garden", arg: "harvest" }]);
    expect(saneActions([{ tool: "garden", arg: "plant" }], true, both)).toEqual([]);
    expect(saneActions([{ tool: "garden", arg: "water" }], false, both)).toEqual([]);
    expect(toolsPrompt(false)).not.toContain("garden（");
    expect(toolsPrompt(false, { plant: true, harvest: false })).toContain("garden（在菜园）：plant");
    expect(toolsPrompt(false, { plant: true, harvest: false })).not.toContain("harvest");
    expect(withQuick("去种点菜吧", [], false, both)).toEqual([{ tool: "garden", arg: "plant" }]);
    expect(withQuick("帮我把菜收了", [], false, both)).toEqual([{ tool: "garden", arg: "harvest" }]);
    expect(withQuick("今天收获满满", [], false, both)).toEqual([]);
    expect(withQuick("我种的菜熟了吗", [], false, both)).toEqual([]);
    expect(commandOnly("收菜", false, MEMORABLE, both)?.reply("zh")).toBe("收菜去咯！");
    expect(commandOnly("plant the seeds", false, MEMORABLE, both)?.actions).toEqual([{ tool: "garden", arg: "plant" }]);
    expect(commandOnly("种菜", false, MEMORABLE, { plant: false, harvest: true })).toBeNull();
  });
});

describe("memory, sharper (docs/design/43 §4)", () => {
  it("brings the notes for the days a line asks about", async () => {
    const { pickNotes, askedDays } = await import("../src/memory");
    // 2027-03-31 is a Wednesday
    expect(askedDays("我这周末有什么安排", "2027-03-31")).toEqual(["2027-04-03", "2027-04-04"]);
    expect(askedDays("下周忙吗", "2027-03-31")).toEqual(["2027-04-05", "2027-04-11"]);
    expect(askedDays("你好", "2027-03-31")).toBeNull();
    const notes = [
      ...Array.from({ length: 10 }, (_, i) => ({ id: `f${i}`, text: `主人喜欢第${i}种水果`, at: "2027-03-01", kind: "fact" as const, until: null, mine: true })),
      { id: "m", text: "主人周日跑马拉松", at: "2027-03-01", kind: "event" as const, until: "2027-04-04", mine: false },
    ];
    expect(pickNotes(notes, "我这周末有什么安排来着", "2027-03-31", 3).map((n) => n.id)).toContain("m");
  });

  it("knows the same thing said again", async () => {
    const { sameNote } = await import("../src/memory");
    expect(sameNote("主人在备考雅思", "主人在备考雅思考试")).toBe(true);
    expect(sameNote("主人喜欢猫", "主人喜欢狗")).toBe(false);
    expect(sameNote("主人周日跑马拉松", "主人下个月去日本")).toBe(false);
  });

  it("a date it was given may be said without its zeros", async () => {
    const { check } = await import("../src/ai");
    expect(check("talk", "你4月4日要跑马拉松哦", { 记得: ["主人周日跑马拉松 2027-04-04"] })).not.toBeNull();
    expect(check("talk", "你5月要跑马拉松哦", { 记得: ["主人周日跑马拉松 2027-04-04"] })).toBeNull();
  });
});

describe("asked, not done (docs/design/45 §5)", () => {
  it("work, study and trip come back as cards, only for what it could do now", () => {
    const can = { plant: false, harvest: false, work: ["courier"], study: ["hp"], trip: ["seaside"] };
    expect(saneActions([{ tool: "work", arg: "courier" }], false, can)).toEqual([{ tool: "work", arg: "courier", confirm: true }]);
    expect(saneActions([{ tool: "work", arg: "guide" }], false, can)).toEqual([]); // not open to it
    expect(saneActions([{ tool: "study", arg: "hp" }, { tool: "trip", arg: "seaside" }], false, can)).toEqual([
      { tool: "study", arg: "hp", confirm: true },
      { tool: "trip", arg: "seaside", confirm: true },
    ]);
    expect(saneActions([{ tool: "trip", arg: "seaside" }], true, can)).toEqual([]); // away already
    expect(saneActions([{ tool: "work", arg: "courier" }], false)).toEqual([]);
    expect(toolsPrompt(false, can)).toContain("work（打工，要主人点头）：courier");
    expect(toolsPrompt(false, { plant: false, harvest: false, work: [] })).not.toContain("work（");
  });
});
