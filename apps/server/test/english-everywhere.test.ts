// With the app set to English, nothing the server sends back may be in Chinese (or Japanese or Korean): the pet's view,
// the morning card, battles, friends, letters, postcards, talk's fixed answers, errors, the privacy and support pages.
// Two players live six weeks through the API with ?lang=en and every answer is searched for CJK characters.
import { readFileSync } from "node:fs";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { addDays, type DailyHealth } from "@pulseling/engine";
import { makeDays, makeUser } from "@pulseling/sim/personas";
import { createApp } from "../src/app";
import { memoryStore } from "../src/store";
import { fake } from "./fake";

const START = "2026-03-02"; // a Monday
/** Han, kana, hangul, CJK and full-width punctuation. */
const CJK = /[\u3000-\u303f\u3040-\u30ff\u3400-\u4dbf\u4e00-\u9fff\uac00-\ud7af\uf900-\ufaff\uff00-\uffef]/;

/** Every string in an answer that has CJK in it, with where it was. */
function leaks(x: unknown, path = "", out: string[] = []): string[] {
  if (typeof x === "string") {
    // a link to the page in another language names that language in its own script ("中文"), as language pickers do
    x = x.replace(/<a href="\?lang=[\w-]+">[^<]*<\/a>/g, "");
    const m = CJK.exec(x as string);
    if (m) out.push(`${path.replace(/\[\d+\]/g, "[]")}: ${(x as string).slice(Math.max(0, m.index - 60), m.index + 60).replace(/\s+/g, " ")}`);
  } else if (Array.isArray(x)) x.forEach((v, i) => leaks(v, `${path}[${i}]`, out));
  else if (x && typeof x === "object") for (const [k, v] of Object.entries(x)) leaks(v, `${path}.${k}`, out);
  return out;
}

function setup(lang: "en" | "accept" = "en", gateway?: Parameters<typeof createApp>[0]["gateway"], start = START) {
  const store = memoryStore();
  let clock = start;
  const app = createApp({ store, dev: true, gateway, now: () => new Date(`${clock}T12:00:00Z`) });
  const tokens: string[] = [];
  let who = 0;
  const found = new Map<string, string>();
  const note = (where: string, body: unknown) => {
    for (const l of leaks(body)) if (!found.has(l)) found.set(l, where);
  };
  const call = async (method: string, path: string, body?: unknown) => {
    const url = lang === "en" ? `${path}${path.includes("?") ? "&" : "?"}lang=en` : path;
    const res = await app.request(url, {
      method,
      headers: { "content-type": "application/json", ...(lang === "accept" ? { "accept-language": "en-US,en;q=0.9" } : {}), ...(tokens[who] ? { authorization: `Bearer ${tokens[who]}` } : {}) },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    const text = await res.text();
    const parsed = res.headers.get("content-type")?.includes("json") && text ? JSON.parse(text) : text;
    note(`${method} ${path} (${res.status})`, parsed);
    if (process.env.EN_DEBUG) {
      const key = `${method} ${path.replace(/\/[0-9a-f-]{20,}|\/\d{4}-\d\d-\d\d|\/[A-Z0-9]{6}$/g, "/:id")} ${(body as any)?.action ?? (body as any)?.scene ?? ""} ${res.status}`;
      stats.set(key, (stats.get(key) ?? 0) + 1);
    }
    return { status: res.status, body: parsed as any };
  };
  const player = async (starter: string, history: DailyHealth[]) => {
    const r = await app.request("/v1/accounts", { method: "POST" });
    const { token, userId } = (await r.json()) as { token: string; userId: string };
    tokens.push(token);
    who = tokens.length - 1;
    expect((await call("POST", "/v1/game", { starter, installDate: clock, history })).status).toBe(201);
    return userId;
  };
  // the world's clock (outings, trips) is the same pinned one
  const setNow = (d: string, hour = 12) => {
    clock = d;
    vi.setSystemTime(new Date(`${d}T${String(hour).padStart(2, "0")}:00:00Z`));
  };
  setNow(start);
  return { app, store, call, player, found, as: (n: number) => void (who = n), setNow, today: () => clock, token: () => tokens[who] };
}

export const stats = new Map<string, number>();
const strip = ({ date: _d, ...rest }: DailyHealth) => rest;

/** Everything a player might do in a day in their world; most are refused on most days, and refusals are checked too. */
async function liveInWorld(t: ReturnType<typeof setup>, view: any, steps: number, i: number) {
  const act = (body: Record<string, unknown>) => t.call("POST", "/v1/world", { todaySteps: steps, ...body });
  for (const d of view.world?.digs ?? []) await act({ action: "dig", spot: d.spot });
  for (const a of ["pet", "bathe", "drink", "drink", "reel", "sell", "forage", "claim", "mail"]) await act({ action: a });
  for (let plot = 0; plot < 4; plot++) {
    await act({ action: "harvest", plot });
    await act({ action: "plant", plot });
  }
  await act({ action: "buy", item: "seed" });
  for (const s of view.world?.shop ?? []) await act({ action: "buy", item: s.item });
  const pocket: { item: string }[] = (await t.call("GET", "/v1/game")).body.world?.pocket ?? [];
  for (const [n, p] of pocket.entries()) {
    await act({ action: "sow", item: p.item });
    if (n < 3) for (const place of ["fire", "pond", "garden", "rock"]) await act({ action: "set", place, item: p.item });
    await act({ action: "eat", item: p.item });
  }
  // the first three weeks: a class one day, a job the next (home the day after); then trips, one place after another
  const board = view.world?.board;
  if (i < 21) {
    if (i % 2 === 0) await act({ action: "go", kind: "study", job: (["hp", "attack", "defense", "speed", "recovery"] as const)[(i / 2) % 5] });
    else await act({ action: "go", kind: "work", job: board?.jobs?.find((j: any) => j.open)?.id ?? "courier", hours: board?.work?.[0]?.hours ?? 1 });
    if (i === 20) await act({ action: "recall" });
  } else for (const dest of ["meadow", "forest", "seaside", "mountain"]) await act({ action: "travel", dest });
  if (i === 33) await act({ action: "home" });
  for (const land of view.world?.lands ?? []) {
    await act({ action: "gather", dest: land.id ?? land });
    for (const r of land.residents ?? []) await act({ action: "greet", dest: land.id, item: r.species ?? r.id });
  }
  await act({ action: "dig" }); // 422: missing fields
}

describe("English everywhere", () => {
  beforeEach(() => void vi.useFakeTimers({ toFake: ["Date"] }));
  afterEach(() => void vi.useRealTimers());

  it("nothing the server sends with lang=en is in Chinese", { timeout: 120_000 }, async () => {
    // a model that's down: every model path falls back to what the rules say
    const t = setup("en", fake(() => null));
    const user = makeUser(3, "english");
    const hist = (seed: string) => makeDays(user, addDays(START, -28), 28, seed);
    const a = await t.player("fire", hist("a"));
    const b = await t.player("water", hist("b"));
    // B names nobody; A's name is the owner's own, in English
    t.as(0);
    await t.call("PUT", "/v1/name", { name: "Pip" });
    await t.call("PUT", "/v1/ai", { on: true });
    await t.call("POST", "/v1/trial");
    const codeB = (await (t.as(1), t.call("GET", "/v1/friends"))).body.code;
    t.as(0);
    await t.call("POST", "/v1/friends", { code: codeB });
    await t.call("POST", "/v1/friends", { code: "ZZZZZZ" }); // 404
    await t.call("POST", "/v1/squad/invite", { friendId: b });
    t.as(1);
    const inv = (await t.call("GET", "/v1/squad")).body.invites;
    if (inv?.[0]) await t.call("POST", "/v1/squad/join", { squadId: inv[0].squadId });

    const daysA = makeDays(user, START, 36, "a");
    const daysB = makeDays(makeUser(5, "english"), START, 36, "b");
    for (let i = 0; i < daysA.length; i++) {
      const date = daysA[i]!.date;
      t.setNow(date);
      for (const n of [0, 1]) {
        t.as(n);
        const view = (await t.call("GET", "/v1/game")).body;
        if (view.bossPending?.date === view.today || view.boss?.pending) await t.call("POST", "/v1/boss/fight", { charge: 0.7 });
        await t.call("POST", "/v1/boss/fight", { charge: 0.7 }); // 409 most days
        await t.call("POST", "/v1/chat", { reply: (["pet", "cheer", "sleep-early", "move", "tired"] as const)[i % 5] });
        await t.call("POST", "/v1/catch", { caught: 20 + (i % 30) });
        await t.call("POST", "/v1/snack");
        if (i % 7 === 3) await t.call("POST", "/v1/goodnight");
        await t.call("PUT", "/v1/sky", { kind: (["clear", "cloudy", "rain", "snow", "storm"] as const)[i % 5] });
        for (const g of view.steps?.gifts ?? []) for (const o of g.options ?? []) await t.call("POST", "/v1/gift/pick", { skill: o.skill });
        await liveInWorld(t, view, 15000, i);
        for (const l of view.letters ?? []) if (!l.read) await t.call("POST", `/v1/letters/${l.date}/read`);
        const keys: Record<string, string | undefined> = {
          weekly: view.letters?.[0]?.date, insight: addDays(date, -((new Date(date).getUTCDay() + 6) % 7)), battle: view.lastBoss?.date, visit: view.world?.visits?.[0]?.date,
          month: date.slice(0, 7), year: date.slice(0, 4), postcard: String(Math.round(view.world?.mail?.at ?? view.world?.back?.at ?? 0)),
        };
        for (const scene of ["morning", "postcard", "weekly", "insight", "battle", "visit", "month", "year", "pick"]) await t.call("POST", "/v1/line", { scene, key: keys[scene] ?? date });
        await t.call("POST", "/v1/moments");
        const status = view.status ?? view.evolution;
        for (const o of status?.options ?? []) if (o.met) await t.call("POST", "/v1/evolution", { variant: o.variant });
        await t.call("POST", "/v1/partner", { starter: "grass" });
        await t.call("POST", "/v1/partner/swap");
      }
      // friends, every day
      t.as(0);
      await t.call("POST", `/v1/friends/${b}/spar`, { attack: (["assault", "ambush", "guard"] as const)[i % 3], charge: 0.5 });
      await t.call("POST", `/v1/friends/${b}/wave`);
      await t.call("POST", `/v1/friends/${b}/visit`);
      await t.call("POST", `/v1/friends/${b}/gift`);
      await t.call("POST", `/v1/friends/${b}/together`);
      await t.call("POST", "/v1/squad/claim");
      t.as(1);
      await t.call("POST", `/v1/friends/${a}/spar`, { attack: "guard", charge: 0.2 });
      await t.call("POST", `/v1/friends/${a}/wave`);
      await t.call("POST", `/v1/friends/${a}/visit`);
      await t.call("POST", `/v1/friends/${a}/gift`);
      const fr = (await t.call("GET", "/v1/friends")).body;
      for (const g of fr.gifts ?? fr.inbox ?? []) if (g.id) await t.call("POST", `/v1/gifts/${g.id}/open`);
      for (const n of fr.news ?? []) await t.call("POST", `/v1/news/${encodeURIComponent(n.key)}/cheer`);
      for (const s of fr.spars ?? []) await t.call("POST", `/v1/spars/${s.id}/react`, { emoji: "respect" });
      t.as(0);
      const frA = (await t.call("GET", "/v1/friends")).body;
      for (const g of frA.gifts ?? frA.inbox ?? []) if (g.id) await t.call("POST", `/v1/gifts/${g.id}/open`);
      for (const n of frA.news ?? []) await t.call("POST", `/v1/news/${encodeURIComponent(n.key)}/cheer`);
      await t.call("GET", "/v1/squad");
      await t.call("GET", "/v1/beacon");
      // the day ends; both upload
      t.setNow(addDays(date, 1));
      t.as(0);
      await t.call("POST", "/v1/days", { date, health: strip(daysA[i]!) });
      t.as(1);
      await t.call("POST", "/v1/days", { date, health: strip(daysB[i]!) });
    }

    // a rest, and back
    t.as(1);
    await t.call("PUT", "/v1/rest", { why: "sick" });
    await t.call("GET", "/v1/game");
    await t.call("PUT", "/v1/rest", {});

    // talk with the model down: commands, heavy words, emergencies, a numbers question, a plain chat
    t.as(0);
    for (const text of ["dance for me", "show my steps", "I want to die", "I have chest pain and can't breathe", "how did I sleep last night?", "how many steps did I walk?", "any advice?", "hello there"])
      await t.call("POST", "/v1/talk", { text });
    await t.call("POST", "/v1/talk/notes", { text: "likes tea" });
    await t.call("GET", "/v1/talk/notes");
    await t.call("GET", `/v1/talk/history/${addDays(t.today(), 1)}`);
    await t.call("POST", "/v1/talk/report", { you: "hi", it: "hello" });
    await t.call("DELETE", "/v1/talk/memory");
    t.as(1);
    await t.call("POST", "/v1/talk", { text: "hello" }); // 403: AI off

    // the rest of the read-only endpoints, and errors
    for (const n of [0, 1]) {
      t.as(n);
      for (const p of ["/v1/game", "/v1/account", "/v1/friends", "/v1/squad", "/v1/beacon", "/v1/data", "/v1/config", "/v1/nothing-here"]) await t.call("GET", p);
      await t.call("PUT", "/v1/loadout", { skills: ["a", "b", "c", "d"], tactic: "balanced" }); // 422
      await t.call("POST", "/v1/evolution", { variant: "dragon" }); // 409
      await t.call("PUT", "/v1/title", { id: null });
      await t.call("PUT", "/v1/topper", { id: null });
      await t.call("PUT", "/v1/target", { variant: "flying" });
    }
    await t.call("POST", "/v1/days", { date: "2099-01-01", health: { worn: true } }); // 409/422
    for (const p of ["/privacy", "/support", `/f/${codeB}`, "/f/NOPE00"]) await t.call("GET", p);

    const all = [...t.found.entries()].map(([leak, where]) => `${where} ${leak}`);
    if (process.env.EN_DEBUG) console.log([...stats.entries()].sort().map(([k, n]) => `${k} x${n}`).join("\n"));
    expect(all, all.slice(0, 80).join("\n")).toEqual([]);
  });

  it("Accept-Language: en works the same as ?lang=en", async () => {
    const t = setup("accept");
    t.setNow(START);
    const user = makeUser(1, "accept");
    await t.player("grass", makeDays(user, addDays(START, -28), 28, "x"));
    for (const [i, day] of makeDays(user, START, 10, "x").entries()) {
      t.setNow(addDays(day.date, 1));
      await t.call("POST", "/v1/days", { date: day.date, health: strip(day) });
      await t.call("POST", "/v1/chat", { reply: "pet" });
      if (i === 9) await t.call("GET", "/v1/game");
    }
    for (const p of ["/privacy", "/support"]) await t.call("GET", p);
    const all = [...t.found.entries()].map(([leak, where]) => `${where} ${leak}`);
    expect(all, all.join("\n")).toEqual([]);
    // and the search does find Chinese when there is some: the same game asked for in Chinese
    expect(leaks(await (await t.app.request("/v1/game?lang=zh", { headers: { authorization: `Bearer ${t.token()}` } })).json()).length).toBeGreaterThan(5);
  });

  it("the winter events (remote config) speak English too: banners, feed and toppers", { timeout: 60_000 }, async () => {
    const t = setup("en", undefined, "2026-12-15");
    await t.store.publishConfig({ version: "winter", body: readFileSync(new URL("../config/2026-12-winter.json", import.meta.url), "utf8") }, "2026-12-01");
    const user = makeUser(2, "winter");
    await t.player("grass", makeDays(user, addDays("2026-12-15", -28), 28, "w"));
    for (const [i, day] of makeDays(user, "2026-12-15", 25, "w").entries()) {
      t.setNow(day.date);
      const view = (await t.call("GET", "/v1/game")).body;
      if (view.bossPending?.date === view.today) await t.call("POST", "/v1/boss/fight", { charge: 0.5 });
      await t.call("GET", "/v1/config");
      await t.call("POST", "/v1/chat", { reply: "cheer" });
      await liveInWorld(t, view, 9000, i);
      t.setNow(addDays(day.date, 1));
      await t.call("POST", "/v1/days", { date: day.date, health: strip(day) });
    }
    const all = [...t.found.entries()].map(([leak, where]) => `${where} ${leak}`);
    expect(all, all.join("\n")).toEqual([]);
  });
});
