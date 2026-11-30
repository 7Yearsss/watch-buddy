import { readFileSync, writeFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { addDays } from "@pulseling/engine";
import { createGame, liveDay } from "@pulseling/game";
import { makeDays, makeUser } from "@pulseling/sim/personas";
import { createApp } from "../src/app";
import { DatedHealth, PetView } from "../src/schema";
import { memoryStore } from "../src/store";

// The Swift package builds its client from this file (swift-openapi-generator), so it must match the server.
// After changing a route or schema: UPDATE_OPENAPI=1 pnpm test
const KIT = new URL("../../apple/Packages/PulselingKit/", import.meta.url);
const SPEC = new URL("Sources/PulselingAPI/openapi.json", KIT);

describe("contract with the Apple apps", () => {
  it("apps/apple has the current openapi.json", async () => {
    const res = await createApp({ store: memoryStore() }).request("/openapi.json");
    const spec = JSON.stringify(await res.json(), null, 2) + "\n";
    if (process.env.UPDATE_OPENAPI) writeFileSync(SPEC, spec);
    expect(readFileSync(SPEC, "utf8").replace(/\r\n/g, "\n")).toBe(spec);
  });

  // Demo views the iOS app shows with `-demo` (CI screenshots, previews): a real 24-day game, in both languages.
  it("apps/apple has current demo pet views", async () => {
    for (const lang of ["zh", "en"]) {
      const store = memoryStore();
      let clock = "2026-03-01";
      const app = createApp({ store, now: () => new Date(`${clock}T12:00:00Z`) });
      let token = "";
      const call = async (method: string, path: string, body?: unknown) => {
        const res = await app.request(`${path}?lang=${lang}`, {
          method,
          headers: { "content-type": "application/json", ...(token ? { authorization: `Bearer ${token}` } : {}) },
          body: body === undefined ? undefined : JSON.stringify(body),
        });
        return res.json() as Promise<any>;
      };
      token = (await call("POST", "/v1/accounts")).token;
      const user = makeUser(2, "demo");
      await call("POST", "/v1/game", { starter: "water", installDate: clock, history: makeDays(user, addDays(clock, -28), 28, "demo") });
      let view: any;
      // At least 24 days, then until a day opens with a walk wish, so the Today screen shows its daytime progress.
      for (const [i, day] of makeDays(user, clock, 60, "demo").entries()) {
        if (i >= 24 && view?.wish?.kind === "walk") break;
        const { date: _d, ...health } = day;
        const r = await call("POST", "/v1/days", { date: day.date, health });
        view = r.view;
        if (view.bossPending) view = await call("POST", "/v1/boss/fight", { charge: 0.7 });
        if (view.chatsLeft > 2) view = await call("POST", "/v1/chat", { reply: "cheer" });
        clock = addDays(clock, 1);
      }
      const file = new URL(`../../apple/Shared/Demo/pet-${lang}.json`, import.meta.url);
      const json = JSON.stringify(view, null, 2) + "\n";
      // The account id (and so the game's seed) is random, so the saved file is checked against the schema, not byte for byte.
      if (process.env.UPDATE_OPENAPI) writeFileSync(file, json);
      const saved = PetView.safeParse(JSON.parse(readFileSync(file, "utf8")));
      expect(saved.success, saved.error?.message).toBe(true);
    }
  });

  // The same fixtures drive the Swift HealthKit tests (Tests/PulselingKitTests/HealthContractTests.swift):
  // raw samples in, one DailyHealth out. Here we check every expected row is what the server and engine accept.
  it("every HealthKit fixture's expected day is valid upload data", () => {
    const fixtures = JSON.parse(readFileSync(new URL("Tests/PulselingKitTests/Fixtures/health-days.json", KIT), "utf8")) as {
      name: string;
      expected: Record<string, unknown>;
    }[];
    expect(fixtures.length).toBeGreaterThan(2);
    for (const f of fixtures) {
      const parsed = DatedHealth.safeParse(f.expected);
      expect(parsed.success, `${f.name}: ${parsed.error?.message}`).toBe(true);
      const { date, ...day } = parsed.data!;
      const s = createGame({ userId: "fixture", starter: "grass", installDate: date, history: [] });
      expect(() => liveDay(s, day), f.name).not.toThrow();
    }
  });
});
