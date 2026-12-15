import { readFileSync, writeFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { addDays } from "@pulseling/engine";
import { createGame, liveDay } from "@pulseling/game";
import { makeDays, makeUser } from "@pulseling/sim/personas";
import { createApp } from "../src/app";
import { DatedHealth, FriendsView, PetView, SquadView } from "../src/schema";
import { petView } from "../src/view";
import { memoryStore } from "../src/store";

// The Swift package builds its client from this file (swift-openapi-generator), so it must match the server.
// After changing a route or schema: UPDATE_OPENAPI=1 pnpm test
const KIT = new URL("../../apple/Packages/PulselingKit/", import.meta.url);
const SPEC = new URL("Sources/PulselingAPI/openapi.json", KIT);

/** The demo's languages and its pets' names in each (Shared/Demo/<kind>-<lang>.json). */
const DEMO_LANGS = ["zh", "en", "ja", "ko", "zh-hant"] as const;
const DEMO_NAMES: Record<(typeof DEMO_LANGS)[number], { pet: string; dash: string; mochi: string; snooze: string; cheer: string }> = {
  zh: { pet: "泡泡", dash: "阿跑", mochi: "团子", snooze: "小眠", cheer: "喝彩" },
  en: { pet: "Bubble", dash: "Dash", mochi: "Mochi", snooze: "Snooze", cheer: "cheered" },
  ja: { pet: "アワ", dash: "ダッシュ", mochi: "モチ", snooze: "スヤ", cheer: "応援" },
  ko: { pet: "방울", dash: "달리", mochi: "떡이", snooze: "새근", cheer: "응원" },
  "zh-hant": { pet: "泡泡", dash: "阿跑", mochi: "團子", snooze: "小眠", cheer: "喝彩" },
};

describe("contract with the Apple apps", () => {
  it("apps/apple has the current openapi.json", async () => {
    const res = await createApp({ store: memoryStore() }).request("/openapi.json");
    const spec = JSON.stringify(await res.json(), null, 2) + "\n";
    if (process.env.UPDATE_OPENAPI) writeFileSync(SPEC, spec);
    expect(readFileSync(SPEC, "utf8").replace(/\r\n/g, "\n")).toBe(spec);
  });

  // Demo views the iOS app shows with `-demo` (CI screenshots, previews): a real 24-day game, in each language the app
  // speaks (files named by the `lang` sent; the app picks by its own language).
  it("apps/apple has current demo pet views", async () => {
    for (const lang of DEMO_LANGS) {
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
      await call("PUT", "/v1/name", { name: DEMO_NAMES[lang].pet });
      // It wears its first topper once a badge is earned (set again at the end below).
      let view: any;
      // At least 24 days, then until a day opens with a walk wish, so the Today screen shows its daytime progress.
      for (const [i, day] of makeDays(user, clock, 60, "demo").entries()) {
        if (i >= 24 && view?.wish?.kind === "walk") break;
        // A watch game a few days back: snacks saved for the phone.
        if (i === 20) await call("POST", "/v1/catch", { caught: 9 });
        // The phone has sent the sky for a few days now: rain.
        if (i >= 20) await call("PUT", "/v1/sky", { kind: "rain" });
        const { date: _d, ...health } = day;
        // The last days have a proper workout, so the demo morning shows an expedition.
        if (i >= 20 && health.worn) health.cardioMinutes = Math.max(health.cardioMinutes ?? 0, 35);
        const r = await call("POST", "/v1/days", { date: day.date, health });
        view = r.view;
        if (view.bossPending) view = await call("POST", "/v1/boss/fight", { charge: 0.7 });
        if (view.chatsLeft > 2) view = await call("POST", "/v1/chat", { reply: "cheer" });
        clock = addDays(clock, 1);
      }
      // Its first topper on, once a badge has unlocked one.
      if (view.toppers.length) view = await call("PUT", "/v1/topper", { id: view.toppers[0] });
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
  it("each evolution path carries its progress and what feeds it", () => {
    const date = "2026-03-01";
    const lifter = (mins: number) =>
      Array.from({ length: 21 }, (_, i) => ({
        date: addDays(date, i - 20),
        worn: true,
        steps: 6000,
        standHours: 9,
        sleepMinutes: 420,
        ...(i % 7 === 1 ? { strengthMinutes: mins } : {}),
      }));
    const pathsFor = (mins: number) => {
      const s = createGame({ userId: "paths", starter: "water", installDate: date, history: lifter(mins) });
      s.pet = { ...s.pet, stage: "juvenile" };
      const view = petView(s, "en");
      expect(PetView.shape.display.safeParse(view.display).success).toBe(true);
      return view.display.evolution.options;
    };
    const some = pathsFor(20);
    expect(some.find((o) => o.variant === "pure")).toMatchObject({ met: true, progress: 1, feeds: [] });
    const fighting = some.find((o) => o.variant === "fighting")!;
    expect(fighting.met).toBe(false);
    expect(fighting.progress).toBeGreaterThan(0);
    expect(fighting.progress).toBeLessThan(1);
    expect(fighting.feeds.map((x) => x.key)).toEqual(["strength"]);
    expect(pathsFor(30).find((o) => o.variant === "fighting")!.progress).toBeGreaterThan(fighting.progress);
    expect(pathsFor(60).find((o) => o.variant === "fighting")).toMatchObject({ met: true, progress: 1 });
    for (const o of some) expect(o.progress === 1).toBe(o.met);
  });

  // The friends page with `-demo`: four players live 24 days side by side, name their pets, add each other and spar on
  // the last days (both directions, so the list has a record, a grudge and spars against "me").
  it("apps/apple has current demo friends views", async () => {
    for (const lang of DEMO_LANGS) {
      const store = memoryStore();
      let clock = "2026-03-01";
      const app = createApp({ store, now: () => new Date(`${clock}T12:00:00Z`) });
      const call = async (token: string, method: string, path: string, body?: unknown) => {
        const res = await app.request(`${path}?lang=${lang}`, {
          method,
          headers: { "content-type": "application/json", ...(token ? { authorization: `Bearer ${token}` } : {}) },
          body: body === undefined ? undefined : JSON.stringify(body),
        });
        return res.json() as Promise<any>;
      };
      const cast = [
        { starter: "water", persona: 2, name: null as string | null, defence: "guard" },
        { starter: "grass", persona: 0, name: DEMO_NAMES[lang].dash, defence: "ambush" },
        { starter: "fire", persona: 4, name: DEMO_NAMES[lang].mochi, defence: "assault" },
        { starter: "grass", persona: 1, name: DEMO_NAMES[lang].snooze, defence: "guard" },
      ];
      const players = [];
      for (const [i, c] of cast.entries()) {
        const { token, userId } = await call("", "POST", "/v1/accounts");
        const user = makeUser(c.persona, `demo-${i}`);
        await call(token, "POST", "/v1/game", { starter: c.starter, installDate: clock, history: makeDays(user, addDays(clock, -28), 28, `demo-${i}`) });
        if (c.name) await call(token, "PUT", "/v1/name", { name: c.name });
        await call(token, "PUT", "/v1/defence", { tactic: c.defence });
        if (i === 1) await call(token, "PUT", "/v1/topper", { id: "leaf" });
        players.push({ token, userId, days: makeDays(user, clock, 24, `demo-${i}`) });
      }
      const me = players[0];
      for (const p of players.slice(1)) {
        const { code } = await call(p.token, "GET", "/v1/friends");
        await call(me.token, "POST", "/v1/friends", { code });
      }
      const attacks = ["assault", "ambush", "guard"];
      for (let d = 0; d < 24; d++) {
        for (const p of players) {
          const { date: _d, ...health } = p.days[d];
          const r = await call(p.token, "POST", "/v1/days", { date: p.days[d].date, health });
          if (r.view?.bossPending) await call(p.token, "POST", "/v1/boss/fight", { charge: 0.5 });
        }
        clock = addDays(clock, 1);
        if (d >= 16) {
          // The last week: "me" spars one friend a day, and one friend spars "me".
          const friend = players[1 + (d % 3)];
          await call(me.token, "POST", `/v1/friends/${friend.userId}/spar`, { attack: attacks[d % 3], charge: 0.6 });
          const back = players[1 + ((d + 1) % 3)];
          await call(back.token, "POST", `/v1/friends/${me.userId}/spar`, { attack: attacks[(d + 1) % 3], charge: 0.4 });
        }
      }
      // A squad of three that's been hitting this week's big boss; one more friend invited "me" elsewhere is skipped.
      await call(me.token, "POST", "/v1/squad/invite", { friendId: players[1].userId });
      await call(me.token, "POST", "/v1/squad/invite", { friendId: players[2].userId });
      for (const p of players.slice(1, 3)) {
        const { invites } = await call(p.token, "GET", "/v1/squad");
        await call(p.token, "POST", "/v1/squad/join", { squadId: invites[0].squadId });
      }
      const squad = await call(me.token, "GET", "/v1/squad");
      const squadFile = new URL(`../../apple/Shared/Demo/squad-${lang}.json`, import.meta.url);
      if (process.env.UPDATE_OPENAPI) writeFileSync(squadFile, JSON.stringify(squad, null, 2) + "\n");
      expect(SquadView.safeParse(JSON.parse(readFileSync(squadFile, "utf8"))).success).toBe(true);

      // Friends played today's fruit game; "me" hasn't yet.
      for (const [i, p] of players.slice(1).entries()) await call(p.token, "POST", "/v1/catch", { caught: [12, 7, 15][i] });
      // Two friends' gifts wait wrapped; "me" has already sent one back today.
      for (const p of players.slice(1, 3)) await call(p.token, "POST", `/v1/friends/${me.userId}/gift`);
      await call(me.token, "POST", `/v1/friends/${players[1].userId}/gift`);

      // Friends' news: cheer the first one; the friend's pet hears about it, and a second cheer changes nothing.
      // (Account ids are random, so a quiet three days with no news can happen; the cheer is checked when there is some.)
      const before = await call(me.token, "GET", "/v1/friends");
      const first = before.news[0];
      if (first) {
        const cheered = await call(me.token, "POST", `/v1/news/${encodeURIComponent(first.key)}/cheer`);
        expect(cheered.news.find((n: { key: string }) => n.key === first.key).cheered).toBe(true);
        await call(me.token, "POST", `/v1/news/${encodeURIComponent(first.key)}/cheer`);
        const friend = players.find((p) => p.userId === first.friendId)!;
        const theirs = await call(friend.token, "GET", "/v1/game");
        expect(theirs.feed.filter((f: { text: string }) => f.text.includes(DEMO_NAMES[lang].cheer))).toHaveLength(1);
      }

      const view = await call(me.token, "GET", "/v1/friends");
      const file = new URL(`../../apple/Shared/Demo/friends-${lang}.json`, import.meta.url);
      if (process.env.UPDATE_OPENAPI) writeFileSync(file, JSON.stringify(view, null, 2) + "\n");
      const saved = FriendsView.safeParse(JSON.parse(readFileSync(file, "utf8")));
      expect(saved.success, saved.error?.message).toBe(true);
    }
  }, 15000);
});
