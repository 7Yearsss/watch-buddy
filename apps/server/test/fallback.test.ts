import { describe, expect, it } from "vitest";
import { withFallback, workersAiGateway, type Gateway } from "../src/ai";

const said = (line: string | null): Gateway => ({ complete: async () => line });

describe("the fallback gateway", () => {
  it("answers only when the main one gives nothing", async () => {
    expect(await withFallback(said("main"), said("backup"))!.complete("s", "u")).toBe("main");
    expect(await withFallback(said(null), said("backup"))!.complete("s", "u")).toBe("backup");
    expect(await withFallback(undefined, said("backup"))!.complete("s", "u")).toBe("backup");
    expect(withFallback(undefined, undefined)).toBeUndefined();
  });

  it("reads Workers AI's answer in either shape, without the thinking", async () => {
    const ai = (out: unknown) => ({ run: async () => out }) as never;
    expect(await workersAiGateway(ai({ response: ' {"reply":"嗨"} ' })).complete("s", "u")).toBe('{"reply":"嗨"}');
    expect(await workersAiGateway(ai({ choices: [{ message: { content: "<think>嗯</think>你好" } }] })).complete("s", "u")).toBe("你好");
    // a JSON answer comes back already parsed
    expect(await workersAiGateway(ai({ response: { reply: "我叫灵灵" } })).complete("s", "u")).toBe('{"reply":"我叫灵灵"}');
    expect(await workersAiGateway(ai({})).complete("s", "u")).toBeNull();
    expect(await workersAiGateway({ run: async () => { throw new Error("3036: daily free allocation used") } } as never).complete("s", "u")).toBeNull();
  });
});
