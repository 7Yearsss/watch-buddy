import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { createApp } from "../src/app";
import { AppleProofError, verifyIdentityToken, verifyNotice, verifyTransaction, type AppleKey, type AppStoreTransaction } from "../src/apple";
import { memoryStore } from "../src/store";

const BUNDLE = "app.pulseling.test";
const b64url = (b: Uint8Array | string) => Buffer.from(b).toString("base64url");
const fixture = (name: string) => readFileSync(new URL(`fixtures/storekit/${name}`, import.meta.url), "utf8");
const pemBody = (pem: string) => pem.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");

/** A stand-in for appleid.apple.com: one RSA key, tokens signed with it. */
async function fakeApple() {
  const pair = (await crypto.subtle.generateKey({ name: "RSASSA-PKCS1-v1_5", modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: "SHA-256" }, true, ["sign", "verify"])) as CryptoKeyPair;
  const jwk = { ...(await crypto.subtle.exportKey("jwk", pair.publicKey)), kid: "k1" } as AppleKey;
  const sign = async (claims: Record<string, unknown>) => {
    const head = b64url(JSON.stringify({ alg: "RS256", kid: "k1" })) + "." + b64url(JSON.stringify(claims));
    return head + "." + b64url(new Uint8Array(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", pair.privateKey, new TextEncoder().encode(head))));
  };
  const token = (sub: string, over: Record<string, unknown> = {}) => sign({ iss: "https://appleid.apple.com", aud: BUNDLE, sub, exp: Date.parse("2027-03-01T13:00:00Z") / 1000, ...over });
  return { keys: async () => [jwk], token };
}

/** A notification from Apple's server around a signed transaction, signed by the same test chain. */
async function signedNotice(type: string, transaction?: string, bundleId = BUNDLE) {
  return signed({ notificationType: type, data: { bundleId, environment: "Sandbox", signedTransactionInfo: transaction } });
}

/** A transaction signed by the test chain in fixtures/storekit, like StoreKit's jwsRepresentation. */
async function signedTransaction(tx: Partial<AppStoreTransaction>) {
  return signed({ bundleId: BUNDLE, productId: "plus.monthly", originalTransactionId: "1000", transactionId: "1001", ...tx });
}

async function signed(payload: unknown) {
  const key = await crypto.subtle.importKey("pkcs8", Buffer.from(pemBody(fixture("leaf-key.txt")), "base64"), { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const head = b64url(JSON.stringify({ alg: "ES256", x5c: ["leaf.pem", "mid.pem", "root.pem"].map((f) => pemBody(fixture(f))) }));
  const body = b64url(JSON.stringify(payload));
  const sig = new Uint8Array(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, new TextEncoder().encode(`${head}.${body}`)));
  return `${head}.${body}.${b64url(sig)}`;
}
const testRoot = async () => Buffer.from(await crypto.subtle.digest("SHA-256", Buffer.from(pemBody(fixture("root.pem")), "base64"))).toString("hex");

function setup(apple: Awaited<ReturnType<typeof fakeApple>>) {
  const store = memoryStore();
  let clock = "2027-03-01";
  const app = createApp({
    store,
    now: () => new Date(`${clock}T12:00:00Z`),
    appleBundleIds: [BUNDLE],
    appleKeys: apple.keys,
    verifyPurchase: async (jws, now) => verifyTransaction(jws, now, await testRoot()),
    verifyNotice: async (jws, now) => verifyNotice(jws, now, await testRoot()),
  });
  const notify = async (payload: string) => (await app.request("/v1/apple/notifications", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ signedPayload: payload }) })).status;
  const call = async (token: string, method: string, path: string, body?: unknown) => {
    const res = await app.request(path, { method, headers: { "content-type": "application/json", authorization: `Bearer ${token}` }, body: body === undefined ? undefined : JSON.stringify(body) });
    const text = await res.text();
    return { status: res.status, body: text ? JSON.parse(text) : null };
  };
  const phone = async () => (await (await app.request("/v1/accounts", { method: "POST" })).json()) as { userId: string; token: string };
  return { store, call, phone, notify, setNow: (d: string) => void (clock = d) };
}

describe("Sign in with Apple", () => {
  it("links the first phone's save, and a second phone switches to it", async () => {
    const apple = await fakeApple();
    const t = setup(apple);
    const a = await t.phone();
    expect((await t.call(a.token, "GET", "/v1/account")).body).toEqual({ userId: a.userId, apple: false, plus: null });

    const first = await t.call(a.token, "POST", "/v1/account/apple", { identityToken: await apple.token("sub-1") });
    expect(first.status).toBe(200);
    expect(first.body.userId).toBe(a.userId);
    expect((await t.call(first.body.token, "GET", "/v1/account")).body.apple).toBe(true);

    const b = await t.phone();
    const second = await t.call(b.token, "POST", "/v1/account/apple", { identityToken: await apple.token("sub-1") });
    expect(second.body.userId).toBe(a.userId);
    // both phones now reach the same save
    expect((await t.call(second.body.token, "GET", "/v1/account")).body.userId).toBe(a.userId);
    expect((await t.call(a.token, "GET", "/v1/account")).body.userId).toBe(a.userId);
  });

  it("refuses tokens for another app, expired ones, forged ones, and a second Apple account", async () => {
    const apple = await fakeApple();
    const t = setup(apple);
    const a = await t.phone();
    const send = async (identityToken: string) => (await t.call(a.token, "POST", "/v1/account/apple", { identityToken })).status;
    expect(await send(await apple.token("s", { aud: "com.other.app" }))).toBe(422);
    expect(await send(await apple.token("s", { exp: Date.parse("2027-02-01T00:00:00Z") / 1000 }))).toBe(422);
    const real = await apple.token("s");
    expect(await send(real.slice(0, -4) + "AAAA")).toBe(422);
    expect(await send(real)).toBe(200);
    expect(await send(await apple.token("someone-else"))).toBe(409);
  });

  it("checks the signature with the key named in the header", async () => {
    const apple = await fakeApple();
    const token = await apple.token("x");
    await expect(verifyIdentityToken(token, [BUNDLE], new Date("2027-03-01T12:00:00Z"), async () => [])).rejects.toBeInstanceOf(AppleProofError);
    expect(await verifyIdentityToken(token, [BUNDLE], new Date("2027-03-01T12:00:00Z"), apple.keys)).toEqual({ sub: "x" });
  });
});

describe("App Store transactions", () => {
  it("verifies the chain, the pinned root and the signature", async () => {
    const jws = await signedTransaction({ expiresDate: Date.parse("2027-04-01T00:00:00Z") });
    const now = new Date("2027-03-01T12:00:00Z");
    expect((await verifyTransaction(jws, now, await testRoot())).productId).toBe("plus.monthly");
    // the real pin (Apple Root CA - G3) doesn't match a test root
    await expect(verifyTransaction(jws, now)).rejects.toBeInstanceOf(AppleProofError);
    // a changed payload breaks the signature
    const [h, , s] = jws.split(".");
    const forged = `${h}.${b64url(JSON.stringify({ bundleId: BUNDLE, productId: "plus.yearly", originalTransactionId: "1", transactionId: "1" }))}.${s}`;
    await expect(verifyTransaction(forged, now, await testRoot())).rejects.toBeInstanceOf(AppleProofError);
    await expect(verifyTransaction("a.b.c", now, await testRoot())).rejects.toThrow();
  });

  it("turns Plus on while the subscription lasts and off after", async () => {
    const t = setup(await fakeApple());
    const a = await t.phone();
    expect((await t.call(a.token, "POST", "/v1/game", { starter: "water", installDate: "2027-03-01", history: [] })).status).toBe(201);
    const jws = await signedTransaction({ expiresDate: Date.parse("2027-03-08T12:00:00Z") });
    const on = await t.call(a.token, "POST", "/v1/plus/sync", { transactions: [jws] });
    expect(on.status).toBe(200);
    expect(on.body.trial).toBe("active");
    expect((await t.call(a.token, "GET", "/v1/account")).body.plus).toEqual({ product: "plus.monthly", expires: "2027-03-08T12:00:00.000Z" });

    t.setNow("2027-03-09");
    const off = await t.call(a.token, "POST", "/v1/plus/sync", { transactions: [] });
    expect(off.body.trial).toBe("none");
    expect((await t.call(a.token, "GET", "/v1/account")).body.plus).toBeNull();
  });

  it("follows Apple's notifications without the app: first purchase by account token, then refund", async () => {
    const t = setup(await fakeApple());
    const a = await t.phone();
    await t.call(a.token, "POST", "/v1/game", { starter: "water", installDate: "2027-03-01", history: [] });
    const bought = await signedTransaction({ originalTransactionId: "77", appAccountToken: a.userId.toUpperCase(), expiresDate: Date.parse("2027-04-01T12:00:00Z") });
    expect(await t.notify(await signedNotice("SUBSCRIBED", bought))).toBe(200);
    expect((await t.call(a.token, "GET", "/v1/account")).body.plus).toEqual({ product: "plus.monthly", expires: "2027-04-01T12:00:00.000Z" });
    expect((await t.call(a.token, "GET", "/v1/game")).body.trial).toBe("active");

    // refunded: matched by the original transaction, no token needed
    const refunded = await signedTransaction({ originalTransactionId: "77", expiresDate: Date.parse("2027-04-01T12:00:00Z"), revocationDate: Date.parse("2027-03-02T12:00:00Z") });
    expect(await t.notify(await signedNotice("REFUND", refunded))).toBe(200);
    expect((await t.call(a.token, "GET", "/v1/account")).body.plus).toBeNull();
    expect((await t.call(a.token, "GET", "/v1/game")).body.trial).toBe("none");

    // nobody we know, another app, a forged payload
    expect(await t.notify(await signedNotice("SUBSCRIBED", await signedTransaction({ originalTransactionId: "99" })))).toBe(200);
    expect(await t.notify(await signedNotice("SUBSCRIBED", bought, "com.other"))).toBe(200);
    expect(await t.notify("a.b.c")).toBe(422);
  });

  it("serves the privacy policy without a token, in the asked language", async () => {
    const app = createApp({ store: memoryStore() });
    const en = await app.request("/privacy?lang=en");
    expect(en.status).toBe(200);
    expect(await en.text()).toContain("Privacy Policy");
    expect(await (await app.request("/privacy?lang=zh")).text()).toContain("隐私政策");
  });

  it("refuses another app's purchase and the old free trial switch", async () => {
    const t = setup(await fakeApple());
    const a = await t.phone();
    await t.call(a.token, "POST", "/v1/game", { starter: "water", installDate: "2027-03-01", history: [] });
    expect((await t.call(a.token, "POST", "/v1/plus/sync", { transactions: [await signedTransaction({ bundleId: "com.other" })] })).status).toBe(422);
    expect((await t.call(a.token, "POST", "/v1/trial")).status).toBe(409);
  });
});
