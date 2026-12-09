import { describe, expect, it } from "vitest";
import { withFallback } from "../src/ai";
import { fake } from "./fake";

const said = (line: string | null) => fake(() => line);

describe("the fallback gateway", () => {
  it("answers only when the main one gives nothing", async () => {
    expect(await withFallback(said("main"), said("backup"))!.text("s", "u")).toBe("main");
    expect(await withFallback(said(null), said("backup"))!.text("s", "u")).toBe("backup");
    expect(await withFallback(undefined, said("backup"))!.text("s", "u")).toBe("backup");
    expect(withFallback(undefined, undefined)).toBeUndefined();
  });

  it("drops the thinking and a code fence", async () => {
    expect(await said("<think>嗯</think>你好").text("s", "u")).toBe("你好");
    const { z } = await import("zod");
    expect(await said('```json\n{"reply":"嗨"}\n```').object(z.object({ reply: z.string() }), "s", "u")).toEqual({ value: { reply: "嗨" } });
    expect(await said("just words").object(z.object({ reply: z.string() }), "s", "u")).toEqual({ raw: "just words" });
  });
});
