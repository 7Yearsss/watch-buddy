// Sets up Pulseling Plus in App Store Connect through its API (docs/design/15): the subscription group, the yearly
// and monthly subscriptions with their names in Chinese and English, availability everywhere, the price in every
// territory (the US price and Apple's equalized prices elsewhere), a 7-day free trial and the review screenshot.
// Safe to run again: it only adds what's missing, and changes no price that's already set.
//
// Needs ASC_KEY_ID, ASC_ISSUER_ID, BUNDLE_PREFIX (the app's bundle id) and the .p8 key's path as the first argument.
import { createHash, createPrivateKey, sign } from "node:crypto";
import { readFileSync, statSync } from "node:fs";

const [keyPath] = process.argv.slice(2);
const { ASC_KEY_ID: kid, ASC_ISSUER_ID: iss, BUNDLE_PREFIX: bundleId } = process.env;
if (!keyPath || !kid || !iss || !bundleId) throw new Error("Needs ASC_KEY_ID, ASC_ISSUER_ID, BUNDLE_PREFIX and the key path");

const GROUP = "Pulseling Plus";
const PRODUCTS = [
  {
    productId: "pulseling.plus.yearly", name: "Pulseling Plus Yearly", period: "ONE_YEAR", level: 1, usd: "19.99",
    loc: { "zh-Hans": ["Pulseling Plus 年度", "会说话的宠物、每周来信和全部历史"], "en-US": ["Pulseling Plus Yearly", "A pet that talks, weekly letters, all your history"] },
  },
  {
    productId: "pulseling.plus.monthly", name: "Pulseling Plus Monthly", period: "ONE_MONTH", level: 2, usd: "2.99",
    loc: { "zh-Hans": ["Pulseling Plus 每月", "会说话的宠物、每周来信和全部历史"], "en-US": ["Pulseling Plus Monthly", "A pet that talks, weekly letters, all your history"] },
  },
];
const GROUP_LOC = { "zh-Hans": "Pulseling Plus", "en-US": "Pulseling Plus" };
const SCREENSHOT = new URL("./plus-review.png", import.meta.url);

const b64u = (b) => Buffer.from(b).toString("base64url");
let token = "", tokenAt = 0;
function auth() {
  const now = Math.floor(Date.now() / 1000);
  if (now - tokenAt > 900) {
    const head = b64u(JSON.stringify({ alg: "ES256", kid, typ: "JWT" }));
    const body = b64u(JSON.stringify({ iss, iat: now, exp: now + 1200, aud: "appstoreconnect-v1" }));
    const sig = sign("sha256", Buffer.from(`${head}.${body}`), { key: createPrivateKey(readFileSync(keyPath)), dsaEncoding: "ieee-p1363" });
    token = `${head}.${body}.${b64u(sig)}`;
    tokenAt = now;
  }
  return { Authorization: `Bearer ${token}` };
}

const API = "https://api.appstoreconnect.apple.com";
class AscError extends Error {}
async function call(method, path, body) {
  for (let attempt = 0; ; attempt++) {
    const res = await fetch(path.startsWith("http") ? path : `${API}${path}`, {
      method,
      headers: { ...auth(), ...(body ? { "Content-Type": "application/json" } : {}) },
      body: body ? JSON.stringify(body) : undefined,
    });
    if (res.status === 429 && attempt < 5) { await new Promise((r) => setTimeout(r, 5000 * (attempt + 1))); continue; }
    const text = await res.text();
    if (!res.ok) throw new AscError(`${method} ${path} → ${res.status} ${text}`);
    return text ? JSON.parse(text) : {};
  }
}
const get = (p) => call("GET", p);
const post = (type, attributes, relationships) => call("POST", `/v1/${type}`, { data: { type, attributes, relationships } });
const rel = (type, id) => ({ data: { type, id } });
/** Every page of a list. */
async function all(path) {
  const out = { data: [], included: [] };
  for (let next = path; next; ) {
    const page = await get(next);
    out.data.push(...(page.data ?? []));
    out.included.push(...(page.included ?? []));
    next = page.links?.next;
  }
  return out;
}

const apps = await get(`/v1/apps?filter[bundleId]=${encodeURIComponent(bundleId)}`);
const app = apps.data.find((a) => a.attributes.bundleId === bundleId);
if (!app) throw new Error(`No app with bundle id ${bundleId}`);
console.log(`App ${app.attributes.name} (${app.id})`);

// the group and its names
let group = (await all(`/v1/apps/${app.id}/subscriptionGroups?limit=50`)).data.find((g) => g.attributes.referenceName === GROUP);
if (!group) {
  group = (await post("subscriptionGroups", { referenceName: GROUP }, { app: rel("apps", app.id) })).data;
  console.log(`+ group ${GROUP}`);
} else console.log(`= group ${GROUP}`);
const groupLocs = (await all(`/v1/subscriptionGroups/${group.id}/subscriptionGroupLocalizations?limit=50`)).data;
for (const [locale, name] of Object.entries(GROUP_LOC)) {
  if (groupLocs.some((l) => l.attributes.locale === locale)) continue;
  await post("subscriptionGroupLocalizations", { locale, name }, { subscriptionGroup: rel("subscriptionGroups", group.id) });
  console.log(`+ group name ${locale}`);
}

const territories = (await all(`/v1/territories?limit=200`)).data.map((t) => t.id);
console.log(`${territories.length} territories`);

const existing = (await all(`/v1/subscriptionGroups/${group.id}/subscriptions?limit=50`)).data;
for (const p of PRODUCTS) {
  let sub = existing.find((s) => s.attributes.productId === p.productId);
  if (!sub) {
    sub = (await post("subscriptions", { name: p.name, productId: p.productId, subscriptionPeriod: p.period, groupLevel: p.level, familySharable: false }, { group: rel("subscriptionGroups", group.id) })).data;
    console.log(`+ ${p.productId}`);
  } else console.log(`= ${p.productId} (${sub.attributes.state})`);
  const subRel = { subscription: rel("subscriptions", sub.id) };

  // names
  const locs = (await all(`/v1/subscriptions/${sub.id}/subscriptionLocalizations?limit=50`)).data;
  for (const [locale, [name, description]] of Object.entries(p.loc)) {
    if (locs.some((l) => l.attributes.locale === locale)) continue;
    await post("subscriptionLocalizations", { locale, name, description }, subRel);
    console.log(`  + name ${locale}`);
  }

  // sold everywhere
  let available = null;
  try { available = (await get(`/v1/subscriptions/${sub.id}/subscriptionAvailability`)).data; } catch (e) { if (!(e instanceof AscError) || !/ 404 /.test(e.message)) throw e; }
  if (available) console.log("  = availability");
  else {
    await post("subscriptionAvailabilities", { availableInNewTerritories: true }, { ...subRel, availableTerritories: { data: territories.map((id) => ({ type: "territories", id })) } });
    console.log(`  + availability in ${territories.length} territories`);
  }

  // prices: the US point, then Apple's equalized point in every other territory
  const priced = new Set((await all(`/v1/subscriptions/${sub.id}/prices?include=territory&limit=200`)).data.map((x) => x.relationships?.territory?.data?.id).filter(Boolean));
  const usa = (await all(`/v1/subscriptions/${sub.id}/pricePoints?filter[territory]=USA&limit=200`)).data.find((x) => x.attributes.customerPrice === p.usd);
  if (!usa) throw new Error(`No US price point at ${p.usd}`);
  const eq = await all(`/v1/subscriptionPricePoints/${usa.id}/equalizations?include=territory&limit=200`);
  const points = [{ id: usa.id, territory: "USA" }, ...eq.data.map((x) => ({ id: x.id, territory: x.relationships?.territory?.data?.id })).filter((x) => x.territory)];
  let added = 0;
  for (const pt of points) {
    if (priced.has(pt.territory) || !territories.includes(pt.territory)) continue;
    await post("subscriptionPrices", { preserveCurrentPrice: false }, { ...subRel, subscriptionPricePoint: rel("subscriptionPricePoints", pt.id), territory: rel("territories", pt.territory) });
    added++;
  }
  console.log(`  ${added ? "+" : "="} prices (${priced.size + added} territories, US$${p.usd})`);

  // a week free, once per person
  const offers = (await all(`/v1/subscriptions/${sub.id}/introductoryOffers?include=territory&limit=200`)).data;
  const offered = new Set(offers.map((o) => o.relationships?.territory?.data?.id).filter(Boolean));
  let made = 0;
  for (const t of territories) {
    if (offered.has(t)) continue;
    await post("subscriptionIntroductoryOffers", { duration: "ONE_WEEK", offerMode: "FREE_TRIAL", numberOfPeriods: 1 }, { ...subRel, territory: rel("territories", t) });
    made++;
  }
  console.log(`  ${made ? "+" : "="} free week (${offered.size + made} territories)`);

  // the review screenshot
  let shot = null;
  try { shot = (await get(`/v1/subscriptions/${sub.id}/appStoreReviewScreenshot`)).data; } catch (e) { if (!(e instanceof AscError) || !/ 404 /.test(e.message)) throw e; }
  if (!shot) {
    const bytes = readFileSync(SCREENSHOT);
    const upload = (await post("subscriptionAppStoreReviewScreenshots", { fileName: "plus-review.png", fileSize: statSync(SCREENSHOT).size }, subRel)).data;
    for (const op of upload.attributes.uploadOperations) {
      const res = await fetch(op.url, {
        method: op.method,
        headers: Object.fromEntries(op.requestHeaders.map((h) => [h.name, h.value])),
        body: bytes.subarray(op.offset, op.offset + op.length),
      });
      if (!res.ok) throw new Error(`Screenshot upload ${res.status} ${await res.text()}`);
    }
    await call("PATCH", `/v1/subscriptionAppStoreReviewScreenshots/${upload.id}`, {
      data: { type: "subscriptionAppStoreReviewScreenshots", id: upload.id, attributes: { uploaded: true, sourceFileChecksum: createHash("md5").update(bytes).digest("hex") } },
    });
    console.log("  + review screenshot");
  } else console.log("  = review screenshot");

  const now = (await get(`/v1/subscriptions/${sub.id}`)).data;
  console.log(`  state: ${now.attributes.state}`);
}

// App Store Server Notifications V2 (docs/design/21): renewals, expiries and refunds reach the server without the app.
// Same URL for production and the sandbox (TestFlight); the server tells them apart by the signed payload.
const NOTICES = process.env.NOTICE_URL ?? "https://api.pulseling.workers.dev/v1/apple/notifications";
const a = app.attributes;
if (a.subscriptionStatusUrl === NOTICES && a.subscriptionStatusUrlForSandbox === NOTICES && a.subscriptionStatusUrlVersion === "V2" && a.subscriptionStatusUrlVersionForSandbox === "V2") {
  console.log("= server notifications");
} else {
  try {
    await call("PATCH", `/v1/apps/${app.id}`, {
      data: {
        type: "apps",
        id: app.id,
        attributes: { subscriptionStatusUrl: NOTICES, subscriptionStatusUrlVersion: "V2", subscriptionStatusUrlForSandbox: NOTICES, subscriptionStatusUrlVersionForSandbox: "V2" },
      },
    });
    console.log(`+ server notifications → ${NOTICES}`);
  } catch (e) {
    // Not fatal: the app still syncs on launch. Set it by hand under App Information → App Store Server Notifications.
    console.log(`::warning::Couldn't set the server notification URL (${e.message}); set it by hand to ${NOTICES} (V2, production and sandbox)`);
  }
}
