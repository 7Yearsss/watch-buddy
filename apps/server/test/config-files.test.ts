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
    });
  }
});
