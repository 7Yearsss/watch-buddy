import { readdirSync, readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { ConfigBody } from "../src/schema";

// Every remote config in apps/server/config must pass the same check the server runs before using one.
describe("config files", () => {
  const dir = new URL("../config/", import.meta.url);
  for (const name of readdirSync(dir).filter((f) => f.endsWith(".json"))) {
    it(name, () => {
      const body = ConfigBody.safeParse(JSON.parse(readFileSync(new URL(name, dir), "utf8")));
      expect(body.success, body.error?.message).toBe(true);
      // the app speaks English too: every event's banner has English, and English copy has no Chinese in it
      for (const e of body.data?.events ?? []) {
        const en = typeof e.text === "string" ? null : e.text.en;
        expect(en, `${e.id} needs English text`).toBeTruthy();
        expect(en).not.toMatch(/[\u3400-\u9fff\u3040-\u30ff\uac00-\ud7af]/);
      }
      for (const [k, v] of Object.entries(body.data?.copy?.en ?? {})) expect(v, k).not.toMatch(/[\u3400-\u9fff\u3040-\u30ff\uac00-\ud7af]/);
    });
  }
});
