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
