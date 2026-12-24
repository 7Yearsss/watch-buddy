import { describe, expect, it } from "vitest";
import { createApp } from "../src/app";
import { memoryStore } from "../src/store";

const TODAY = "2026-01-05";

/** Two players on one in-memory server; `as(n)` switches whose token is sent. */
function setup() {
  const store = memoryStore();
  const app = createApp({ store, now: () => new Date(`${TODAY}T12:00:00Z`) });
  const tokens: string[] = [];
  let who = 0;
  const call = async (method: string, path: string, body?: unknown) => {
    const res = await app.request(path, {
      method,
      headers: { "content-type": "application/json", authorization: `Bearer ${tokens[who]}` },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    const text = await res.text();
    return { status: res.status, body: text ? JSON.parse(text) : null };
  };
  const player = async (starter: string) => {
    const r = await app.request("/v1/accounts", { method: "POST" });
    const { token, userId } = (await r.json()) as { token: string; userId: string };
    tokens.push(token);
    who = tokens.length - 1;
    expect((await call("POST", "/v1/game", { starter, installDate: TODAY, history: [] })).status).toBe(201);
    return userId;
  };
  return { call, player, store, as: (n: number) => void (who = n) };
}

describe("friends", () => {
  it("add by code, spar once a day, see it from both sides, react once", async () => {
    const t = setup();
    const a = await t.player("fire");
    const b = await t.player("grass");

    t.as(1);
    expect((await t.call("PUT", "/v1/name", { name: "  阿跑  " })).body.petName).toBe("阿跑");
    expect((await t.call("PUT", "/v1/defence", { tactic: "ambush" })).body.defence).toBe("ambush");
    const code = (await t.call("GET", "/v1/friends")).body.code as string;
    expect(code).toMatch(/^[2-9A-Z]{6}$/);

    t.as(0);
    expect((await t.call("POST", "/v1/friends", { code: "ZZZZZZ" })).status).toBe(404);
    const mine = (await t.call("GET", "/v1/friends")).body.code;
    expect((await t.call("POST", "/v1/friends", { code: mine })).status).toBe(409);
    const added = await t.call("POST", "/v1/friends", { code: code.toLowerCase() });
    expect(added.status).toBe(200);
    expect(added.body.friends.map((f: { id: string; name: string }) => [f.id, f.name])).toEqual([[b, "阿跑"]]);

    const spar = await t.call("POST", `/v1/friends/${b}/spar`, { attack: "assault", charge: 1 });
    expect(spar.status).toBe(200);
    expect(spar.body.spar.guess).toBe("me"); // assault beats ambush
    expect(spar.body.spar.replay.log[0].side).toBe("pet");
    expect(spar.body.friends.sparsLeft).toBe(2);
    expect(spar.body.friends.friends[0].sparredToday).toBe(true);
    expect((await t.call("POST", `/v1/friends/${b}/spar`, { attack: "guard", charge: 0 })).status).toBe(409);

    // The other side sees the same fight, mirrored.
    t.as(1);
    const theirs = (await t.call("GET", "/v1/friends")).body;
    expect(theirs.friends.map((f: { id: string }) => f.id)).toEqual([a]);
    const seen = theirs.recent[0];
    expect(seen.challenged).toBe(false);
    expect(seen.guess).toBe("them");
    expect(seen.won).toBe(spar.body.spar.won === null ? null : !spar.body.spar.won);
    expect(seen.replay.log[0].side).toBe("boss");
    expect(theirs.friends[0].wins + theirs.friends[0].losses).toBe(1);

    const reacted = await t.call("POST", `/v1/spars/${seen.id}/react`, { emoji: "respect" });
    expect(reacted.body.recent[0].myReaction).toBe("respect");
    await t.call("POST", `/v1/spars/${seen.id}/react`, { emoji: "lol" });
    expect((await t.call("GET", "/v1/friends")).body.recent[0].myReaction).toBe("respect");
    t.as(0);
    expect((await t.call("GET", "/v1/friends")).body.recent[0].theirReaction).toBe("respect");

    // Defence history shows what they defended with.
    expect((await t.call("GET", "/v1/friends")).body.friends[0].defenceHistory).toEqual(["ambush"]);

    // Removing works both ways.
    expect((await t.call("DELETE", `/v1/friends/${b}`)).body.friends).toEqual([]);
    t.as(1);
    expect((await t.call("GET", "/v1/friends")).body.friends).toEqual([]);
  });
});

describe("gifts", () => {
  it("one a day per friend, wrapped until the friend opens it, then it's in their book", async () => {
    const t = setup();
    const a = await t.player("water");
    const b = await t.player("fire");
    t.as(1);
    const code = (await t.call("GET", "/v1/friends")).body.code as string;
    t.as(0);
    expect((await t.call("POST", `/v1/friends/${b}/gift`)).status).toBe(404); // not friends yet
    await t.call("POST", "/v1/friends", { code });

    const sent = await t.call("POST", `/v1/friends/${b}/gift`);
    expect(sent.status).toBe(200);
    expect(sent.body.friends[0].giftedToday).toBe(true);
    expect((await t.call("POST", `/v1/friends/${b}/gift`)).status).toBe(409);
    // A brand-new pair has walked nothing together this week: no reward yet.
    expect((await t.call("POST", `/v1/friends/${b}/together`)).status).toBe(409);
    expect(sent.body.friends[0]).toMatchObject({ togetherSteps: 0, togetherClaimed: false });

    t.as(1);
    const view = (await t.call("GET", "/v1/friends")).body;
    expect(view.friends[0].giftedToday).toBe(false);
    expect(view.gifts).toHaveLength(1);
    expect(view.gifts[0].fromId).toBe(a);
    const opened = await t.call("POST", `/v1/gifts/${view.gifts[0].id}/open`);
    expect(opened.status).toBe(200);
    expect(opened.body.friends.gifts).toHaveLength(0);
    expect(opened.body.itemName.length).toBeGreaterThan(0);
    expect((await t.call("POST", `/v1/gifts/${view.gifts[0].id}/open`)).status).toBe(404);
    const pet = (await t.call("GET", "/v1/game")).body;
    expect(pet.feed[0].text).toContain(opened.body.itemName);
  });

  it("can be something from the pocket instead: it leaves yours and lands in theirs, to use", async () => {
    const t = setup();
    const a = await t.player("water");
    const b = await t.player("fire");
    const code = (await t.call("GET", "/v1/friends")).body.code as string;
    t.as(0);
    await t.call("POST", "/v1/friends", { code });
    const pocket = async () => Object.fromEntries(((await t.call("GET", "/v1/game")).body.world.pocket as { item: string; count: number }[]).map((p) => [p.item, p.count]));
    // Nothing in the pocket yet: refused, and today's gift is still to give.
    expect((await t.call("POST", `/v1/friends/${b}/gift?item=shell`)).status).toBe(409);
    expect((await t.call("POST", `/v1/friends/${b}/gift?item=mirror`)).status).toBe(409);
    const g = await t.store.getGame(a);
    g!.state.world.pocket = { shell: 2 };
    await t.store.saveGame(a, g!.state, g!.rev, `${TODAY}T12:00:00Z`);
    expect((await t.call("POST", `/v1/friends/${b}/gift?item=shell`)).status).toBe(200);
    expect((await pocket()).shell).toBe(1);
    expect((await t.call("POST", `/v1/friends/${b}/gift?item=shell`)).status).toBe(409); // one a day
    expect((await pocket()).shell).toBe(1);

    t.as(1);
    const gift = (await t.call("GET", "/v1/friends")).body.gifts[0];
    expect((await t.call("POST", `/v1/gifts/${gift.id}/open`)).body.item).toBe("shell");
    expect((await pocket()).shell).toBe(1);
  });
});

describe("walk together", () => {
  it("lets Sunday close last week's walk once, without borrowing this week's steps", async () => {
    const t = setup();
    const a = await t.player("water");
    const b = await t.player("fire");
    const code = (await t.call("GET", "/v1/friends")).body.code;
    t.as(0);
    await t.call("POST", "/v1/friends", { code });
    for (const id of [a, b]) {
      const g = (await t.store.getGame(id))!;
      g.state.today = "2026-01-12";
      g.state.history = Array.from({ length: 7 }, (_, i) => ({
        date: "2026-01-" + String(i + 5).padStart(2, "0"), worn: true, steps: 9000,
      }));
      await t.store.saveGame(id, g.state, g.rev, new Date().toISOString());
    }
    expect((await t.call("GET", "/v1/friends")).body.friends[0]).toMatchObject({ previousReward: true, togetherSteps: 0 });
    for (let i = 0; i < 2; i++) {
      const result = await t.call("POST", `/v1/friends/${b}/together`);
      expect(result.body.friends[0]).toMatchObject({ previousReward: false, togetherClaimed: false });
    }
    expect((await t.store.getGame(a))!.state.collection["friend-band"]).toBe(1);
  });
  it("once both players' steps close the ring, each takes a band once", async () => {
    const t = setup();
    const a = await t.player("water");
    const b = await t.player("fire");
    const code = (await t.call("GET", "/v1/friends")).body.code as string;
    t.as(0);
    await t.call("POST", "/v1/friends", { code });
    expect((await t.call("POST", `/v1/friends/${b}/together`)).status).toBe(409);
    // A big Monday for both (written straight into the saves).
    for (const id of [a, b]) {
      const g = (await t.store.getGame(id))!;
      g.state.history.push({ date: TODAY, worn: true, steps: 70000 } as never);
      await t.store.saveGame(id, g.state, g.rev, new Date().toISOString());
    }
    const view = (await t.call("GET", "/v1/friends")).body;
    expect(view.friends[0].togetherSteps).toBe(140000);
    const took = await t.call("POST", `/v1/friends/${b}/together`);
    expect(took.status).toBe(200);
    expect(took.body.friends[0].togetherClaimed).toBe(true);
    const pet = (await t.call("GET", "/v1/game")).body;
    expect(pet.itemBook.find((i: { id: string }) => i.id === "friend-band").count).toBe(1);
    await t.call("POST", `/v1/friends/${b}/together`);
    expect((await t.call("GET", "/v1/game")).body.itemBook.find((i: { id: string }) => i.id === "friend-band").count).toBe(1);
  });
});

describe("waves", () => {
  it("a wave sends your pet to their hill once a day; waving back clears it off yours", async () => {
    const t = setup();
    const a = await t.player("water");
    const b = await t.player("fire");
    const code = (await t.call("GET", "/v1/friends")).body.code as string;
    t.as(0);
    await t.call("POST", "/v1/friends", { code });
    const sent = await t.call("POST", `/v1/friends/${b}/wave`);
    expect(sent.status).toBe(200);
    expect(sent.body.friends[0].wavedToday).toBe(true);
    await t.call("POST", `/v1/friends/${b}/wave`);

    t.as(1);
    expect((await t.call("GET", "/v1/game")).body.waves).toEqual([a]);
    expect((await t.call("GET", "/v1/friends")).body.friends[0].wavedToday).toBe(false);
    await t.call("POST", `/v1/friends/${a}/wave`);
    expect((await t.call("GET", "/v1/game")).body.waves).toEqual([]);
    t.as(0);
    expect((await t.call("GET", "/v1/game")).body.waves).toEqual([b]);
    expect((await t.call("POST", "/v1/friends/nobody/wave")).status).toBe(404);
  });
});

describe("island visits", () => {
  it("a friend's island shows what they built, and they hear you came once a day", async () => {
    const t = setup();
    await t.player("water");
    const b = await t.player("fire");
    const code = (await t.call("GET", "/v1/friends")).body.code as string;
    t.as(0);
    await t.call("POST", "/v1/friends", { code });
    const seen = await t.call("POST", `/v1/friends/${b}/visit`);
    expect(seen.status).toBe(200);
    expect(seen.body.stageSteps.length).toBeGreaterThan(1);
    expect(Array.isArray(seen.body.placed)).toBe(true);
    expect(seen.body.pocket).toBeUndefined();
    await t.call("POST", `/v1/friends/${b}/visit`);
    t.as(1);
    const feed = (await t.call("GET", "/v1/game")).body.feed as { text: string }[];
    expect(feed.filter((f) => f.text.includes("逛了一圈")).length).toBe(1);
    expect((await t.call("POST", "/v1/friends/nobody/visit")).status).toBe(404);
  });
});

describe("invite page", () => {
  it("shows whose pet it is and opens the app", async () => {
    const store = memoryStore();
    const app = createApp({ store, now: () => new Date(`${TODAY}T12:00:00Z`) });
    const r = await app.request("/v1/accounts", { method: "POST" });
    const { token } = (await r.json()) as { token: string };
    const auth = { "content-type": "application/json", authorization: `Bearer ${token}` };
    await app.request("/v1/game", { method: "POST", headers: auth, body: JSON.stringify({ starter: "fire", installDate: TODAY, history: [] }) });
    await app.request("/v1/name", { method: "PUT", headers: auth, body: JSON.stringify({ name: "阿跑" }) });
    const { code } = (await (await app.request("/v1/friends", { headers: auth })).json()) as { code: string };
    const page = await app.request(`/f/${code.toLowerCase()}`, { headers: { "accept-language": "zh-CN" } });
    expect(page.status).toBe(200);
    const html = await page.text();
    expect(html).toContain("阿跑");
    expect(html).toContain(`pulseling://f/${code}`);
    expect((await app.request("/f/NOPE00")).status).toBe(404);
  });
});
