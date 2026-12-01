import { describe, expect, it } from "vitest";
import { createApp } from "../src/app";
import { memoryStore } from "../src/store";

describe("fruit game", () => {
  it("once a day: growth for the catch, a find at the goal, a best remembered", async () => {
    const app = createApp({ store: memoryStore(), now: () => new Date("2026-01-05T12:00:00Z") });
    const { token } = (await (await app.request("/v1/accounts", { method: "POST" })).json()) as { token: string };
    const call = async (method: string, path: string, body?: unknown) => {
      const res = await app.request(path, { method, headers: { "content-type": "application/json", authorization: `Bearer ${token}` }, body: body === undefined ? undefined : JSON.stringify(body) });
      return { status: res.status, body: (await res.json()) as any };
    };
    await call("POST", "/v1/game", { starter: "water", installDate: "2026-01-05", history: [] });
    expect((await call("GET", "/v1/game")).body.playedToday).toBe(false);

    const out = await call("POST", "/v1/catch", { caught: 11 });
    expect(out.status).toBe(200);
    expect(out.body.growth).toBe(5);
    expect(out.body.best).toBe(true);
    expect(out.body.item).toBeTruthy();
    expect(out.body.pet.playedToday).toBe(true);
    expect(out.body.pet.bestCatch).toBe(11);
    expect(out.body.pet.collection.some((c: { id: string }) => c.id === out.body.item)).toBe(true);
    expect((await call("POST", "/v1/catch", { caught: 15 })).status).toBe(409);

    // Five of the eleven are kept as snacks; it eats three today.
    expect(out.body.pet).toMatchObject({ snacks: 5, feedsLeft: 3 });
    for (let i = 0; i < 3; i++) expect((await call("POST", "/v1/snack")).status).toBe(200);
    const full = await call("POST", "/v1/snack");
    expect(full.status).toBe(409);
    expect((await call("GET", "/v1/game")).body).toMatchObject({ snacks: 2, feedsLeft: 0 });

    // Goodnight: said once, a promise to sleep well tonight.
    expect((await call("POST", "/v1/goodnight")).body.saidGoodnight).toBe(true);
    expect((await call("POST", "/v1/goodnight")).status).toBe(200);
  });
});
