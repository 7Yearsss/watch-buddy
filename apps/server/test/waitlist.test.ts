import { describe, expect, it } from "vitest";
import { createApp } from "../src/app";
import { memoryStore } from "../src/store";

const post = (app: ReturnType<typeof createApp>, body: unknown, origin = "https://pulseling.pages.dev") =>
  app.request("/waitlist", { method: "POST", headers: { "content-type": "application/json", origin, "cf-connecting-ip": "1.2.3.4" }, body: JSON.stringify(body) });

describe("the site's waitlist", () => {
  it("keeps an email once, lower-cased, and answers the site's own pages only", async () => {
    const store = memoryStore();
    const joined: [string, string][] = [];
    const join = store.joinWaitlist.bind(store);
    store.joinWaitlist = async (email, lang, now) => { joined.push([email, lang]); return join(email, lang, now); };
    const app = createApp({ store });
    const ok = await post(app, { email: " Kim@Example.com ", lang: "en" });
    expect(ok.status).toBe(200);
    expect(ok.headers.get("access-control-allow-origin")).toBe("https://pulseling.pages.dev");
    expect(joined).toEqual([["kim@example.com", "en"]]);
    expect((await post(app, { email: "kim@example.com" })).status).toBe(200); // again: fine, nothing new
    const preview = await post(app, { email: "a@b.co" }, "https://abc123.pulseling.pages.dev");
    expect(preview.headers.get("access-control-allow-origin")).toBe("https://abc123.pulseling.pages.dev");
    const other = await post(app, { email: "a@b.co" }, "https://evil.example");
    expect(other.headers.get("access-control-allow-origin")).toBeNull();
  });

  it("turns away what isn't an email, and too many tries", async () => {
    let tries = 0;
    const app = createApp({ store: memoryStore(), allowNewAccount: async () => ++tries <= 2 });
    expect((await post(app, { email: "not an email" })).status).toBe(422);
    expect((await post(app, null)).status).toBe(422);
    expect((await post(app, { email: "a@b.co" })).status).toBe(200);
    expect((await post(app, { email: "c@d.co" })).status).toBe(200);
    expect((await post(app, { email: "e@f.co" })).status).toBe(429);
  });
});
