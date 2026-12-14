// A gateway for tests: the AI SDK's own mock model, answering what `answer` returns (null: no answer, as an error).
import { MockLanguageModelV4 } from "ai/test";
import { gatewayOf, type Gateway } from "../src/ai";

type Answer = (system: string, user: string) => string | null | Promise<string | null>;

export function fake(answer: Answer): Gateway {
  const model = new MockLanguageModelV4({
    doGenerate: async ({ prompt }) => {
      const system = prompt.filter((m) => m.role === "system").map((m) => m.content as string).join("\n");
      const user = prompt
        .filter((m) => m.role === "user")
        .flatMap((m) => (m.content as { type: string; text?: string }[]).map((p) => p.text ?? ""))
        .join("\n");
      const text = await answer(system, user);
      if (text === null) throw new Error("no answer");
      return {
        content: [{ type: "text", text }],
        finishReason: { unified: "stop", raw: "stop" },
        usage: { inputTokens: { total: 1, noCache: 1, cacheRead: 0, cacheWrite: 0 }, outputTokens: { total: 1, text: 1, reasoning: 0 } },
        warnings: [],
      };
    },
  });
  return gatewayOf([{ model, timeoutMs: 5000 }]);
}
