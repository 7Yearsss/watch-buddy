// Fills the App Store listing through the App Store Connect API (docs/AppStore-上架文案.md, docs/release/app-review.md):
// the version's description, keywords and promotional text in Chinese and English, the subtitle and privacy policy
// URL, the review notes, the age rating answers, and the screenshots (the [storeshots] run's 6.9-inch set, in every
// store language that has listing text). Safe to run again: text is set to what asc-listing.json says, and a
// screenshot set that already has pictures is left alone.
//
// It never submits anything for review, accepts no agreement and sets no price. The review contact (name, phone) is
// left to App Store Connect unless REVIEW_FIRST_NAME, REVIEW_LAST_NAME, REVIEW_PHONE and REVIEW_EMAIL are set as
// secrets: the repo is public, so a person's details never go in it.
//
// Needs ASC_KEY_ID, ASC_ISSUER_ID, BUNDLE_PREFIX and the .p8 key's path as the first argument; screenshots are read
// from the folder given as the second argument (files named <lang>-light-<screen>.png).
import { createHash, createPrivateKey, sign } from "node:crypto";
import { existsSync, readdirSync, readFileSync, statSync } from "node:fs";
import { join } from "node:path";

const [keyPath, shotsDir] = process.argv.slice(2);
const { ASC_KEY_ID: kid, ASC_ISSUER_ID: iss, BUNDLE_PREFIX: bundleId } = process.env;
if (!keyPath || !kid || !iss || !bundleId) throw new Error("Needs ASC_KEY_ID, ASC_ISSUER_ID, BUNDLE_PREFIX and the key path");
const L = JSON.parse(readFileSync(new URL("./asc-listing.json", import.meta.url), "utf8"));
const note = (s) => console.log(`::notice::${s}`);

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
    // one line, so a run's annotations show the whole reason
    if (!res.ok) throw new AscError(`${method} ${path} → ${res.status} ${text.replace(/\s+/g, " ").slice(0, 900)}`);
    return text ? JSON.parse(text) : {};
  }
}
const get = (p) => call("GET", p);
const post = (type, attributes, relationships) => call("POST", `/v1/${type}`, { data: { type, attributes, relationships } });
const patch = (type, id, attributes) => call("PATCH", `/v1/${type}/${id}`, { data: { type, id, attributes } });
const rel = (type, id) => ({ data: { type, id } });
async function all(path) {
  const out = [];
  for (let next = path; next; ) {
    const page = await get(next);
    out.push(...(page.data ?? []));
    next = page.links?.next;
  }
  return out;
}
/** One step that may fail on its own (a field App Store Connect won't take yet) without stopping the rest. */
const failures = [];
async function step(name, fn) {
  try { await fn(); } catch (e) { failures.push(name); console.log(`::warning::${name}: ${e.message}`); }
}

const app = (await get(`/v1/apps?filter[bundleId]=${encodeURIComponent(bundleId)}`)).data.find((a) => a.attributes.bundleId === bundleId);
if (!app) throw new Error(`No app with bundle id ${bundleId}`);
note(`App ${app.attributes.name} (${app.id}), primary locale ${app.attributes.primaryLocale}`);

// The version being prepared (made as 1.0 if there's none yet). Nothing here submits it.
const EDITABLE = ["PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"];
const versions = await all(`/v1/apps/${app.id}/appStoreVersions?filter[platform]=IOS&limit=50`);
let version = versions.find((v) => EDITABLE.includes(v.attributes.appVersionState ?? v.attributes.appStoreState));
if (!version) {
  version = (await post("appStoreVersions", { platform: "IOS", versionString: "1.0" }, { app: rel("apps", app.id) })).data;
  note("Made version 1.0");
}
note(`Version ${version.attributes.versionString} (${version.attributes.appVersionState ?? version.attributes.appStoreState})`);

// The version's text, per language.
const vlocs = await all(`/v1/appStoreVersions/${version.id}/appStoreVersionLocalizations?limit=50`);
const versionLoc = {};
for (const [locale, t] of Object.entries(L.locales)) {
  await step(`listing ${locale}`, async () => {
    const attributes = { description: t.description, keywords: t.keywords, promotionalText: t.promotionalText, supportUrl: L.urls.support, marketingUrl: L.urls.marketing };
    let loc = vlocs.find((l) => l.attributes.locale === locale);
    if (loc) await patch("appStoreVersionLocalizations", loc.id, attributes);
    else loc = (await post("appStoreVersionLocalizations", { locale, ...attributes }, { appStoreVersion: rel("appStoreVersions", version.id) })).data;
    versionLoc[locale] = loc.id;
    note(`Listing text ${locale}`);
  });
}

// The app's info: subtitle and privacy policy, per language; the age rating answers.
const infos = await all(`/v1/apps/${app.id}/appInfos?limit=10`);
const info = infos.find((i) => EDITABLE.includes(i.attributes.appStoreState ?? i.attributes.state)) ?? infos[0];
if (info) {
  const ilocs = await all(`/v1/appInfos/${info.id}/appInfoLocalizations?limit=50`);
  for (const [locale, t] of Object.entries(L.locales)) {
    await step(`app info ${locale}`, async () => {
      const attributes = { subtitle: t.subtitle, privacyPolicyUrl: L.urls.privacy };
      const loc = ilocs.find((l) => l.attributes.locale === locale);
      if (loc) await patch("appInfoLocalizations", loc.id, attributes);
      else await post("appInfoLocalizations", { locale, name: app.attributes.name, ...attributes }, { appInfo: rel("appInfos", info.id) });
      note(`Subtitle and privacy policy ${locale}`);
    });
  }
  await step("age rating", async () => {
    const decl = (await get(`/v1/appInfos/${info.id}/ageRatingDeclaration`)).data;
    try {
      await patch("ageRatingDeclarations", decl.id, L.ageRating);
      note("Age rating answers set (docs/AppStore-上架文案.md)");
    } catch (e) {
      // All at once was refused: one answer at a time, so the ones it takes are set and the rest are named.
      console.log(`::warning::age rating all at once: ${e.message}`);
      const refused = [];
      for (const [k, v] of Object.entries(L.ageRating)) {
        try { await patch("ageRatingDeclarations", decl.id, { [k]: v }); } catch (e2) { refused.push(k); console.log(`::warning::age rating ${k}: ${e2.message}`); }
      }
      if (refused.length) throw new Error(`refused: ${refused.join(", ")}`);
      note("Age rating answers set one by one");
    }
  });
}

// Review notes; the contact only from secrets.
await step("review details", async () => {
  const contact = {};
  const env = process.env;
  if (env.REVIEW_FIRST_NAME) contact.contactFirstName = env.REVIEW_FIRST_NAME;
  if (env.REVIEW_LAST_NAME) contact.contactLastName = env.REVIEW_LAST_NAME;
  if (env.REVIEW_PHONE) contact.contactPhone = env.REVIEW_PHONE;
  if (env.REVIEW_EMAIL) contact.contactEmail = env.REVIEW_EMAIL;
  const attributes = { notes: L.reviewNotes, demoAccountRequired: false, ...contact };
  let detail = null;
  try { detail = (await get(`/v1/appStoreVersions/${version.id}/appStoreReviewDetail`)).data; } catch (e) { if (!(e instanceof AscError) || !/ 404 /.test(e.message)) throw e; }
  if (detail) await patch("appStoreReviewDetails", detail.id, attributes);
  else await post("appStoreReviewDetails", attributes, { appStoreVersion: rel("appStoreVersions", version.id) });
  note(`Review notes set${Object.keys(contact).length ? ", contact from secrets" : "; contact name and phone still to fill in App Store Connect"}`);
});

// Screenshots: the 6.9-inch iPhone set (APP_IPHONE_67 is the slot App Store Connect uses for 6.9"), in order.
const ORDER = ["today", "pet", "dex", "battle", "friends", "data"];
const LANG = { "zh-Hans": "zh-Hans", "en-US": "en" };
if (shotsDir && existsSync(shotsDir)) {
  const files = readdirSync(shotsDir);
  for (const [locale, lang] of Object.entries(LANG)) {
    const locId = versionLoc[locale];
    if (!locId) continue;
    await step(`screenshots ${locale}`, async () => {
      const sets = await all(`/v1/appStoreVersionLocalizations/${locId}/appScreenshotSets?limit=50`);
      let set = sets.find((s) => s.attributes.screenshotDisplayType === "APP_IPHONE_67");
      if (set) {
        const have = await all(`/v1/appScreenshotSets/${set.id}/appScreenshots?limit=50`);
        if (have.length) {
          const states = have.map((x) => `${x.attributes.fileName}:${x.attributes.assetDeliveryState?.state}${x.attributes.assetDeliveryState?.errors?.length ? `(${x.attributes.assetDeliveryState.errors.map((er) => er.code).join("/")})` : ""}`);
          note(`Screenshots ${locale}: ${have.length} already there, left alone; ${states.join(" ")}`);
          return;
        }
      } else {
        set = (await post("appScreenshotSets", { screenshotDisplayType: "APP_IPHONE_67" }, { appStoreVersionLocalization: rel("appStoreVersionLocalizations", locId) })).data;
      }
      let n = 0;
      for (const screen of ORDER) {
        const name = files.find((f) => f === `${lang}-light-${screen}.png`);
        if (!name) continue;
        const path = join(shotsDir, name);
        const bytes = readFileSync(path);
        const shot = (await post("appScreenshots", { fileName: name, fileSize: statSync(path).size }, { appScreenshotSet: rel("appScreenshotSets", set.id) })).data;
        for (const op of shot.attributes.uploadOperations) {
          const res = await fetch(op.url, { method: op.method, headers: Object.fromEntries(op.requestHeaders.map((h) => [h.name, h.value])), body: bytes.subarray(op.offset, op.offset + op.length) });
          if (!res.ok) throw new Error(`upload ${name} → ${res.status}`);
        }
        await patch("appScreenshots", shot.id, { uploaded: true, sourceFileChecksum: createHash("md5").update(bytes).digest("hex") });
        n++;
      }
      note(`Screenshots ${locale}: ${n} uploaded`);
      // Apple checks each picture after the upload (size, format): say which it didn't take.
      await new Promise((r) => setTimeout(r, 20000));
      const states = (await all(`/v1/appScreenshotSets/${set.id}/appScreenshots?limit=50`)).map((x) => `${x.attributes.fileName}:${x.attributes.assetDeliveryState?.state}${x.attributes.assetDeliveryState?.errors?.length ? `(${x.attributes.assetDeliveryState.errors.map((er) => er.code).join("/")})` : ""}`);
      note(`Screenshots ${locale} state: ${states.join(" ")}`);
    });
  }
} else note("No screenshot folder: screenshots skipped");

if (failures.length) note(`Not done: ${failures.join(", ")}`);
else note("All done. Still in App Store Connect: agreements, tax and bank; the privacy label; the review contact if not set; submitting.");
