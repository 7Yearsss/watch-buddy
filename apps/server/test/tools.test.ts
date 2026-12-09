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
