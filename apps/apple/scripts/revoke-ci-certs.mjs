// Each TestFlight run signs on a fresh Mac, and Xcode's cloud signing makes a new Apple Development certificate
// there every time ("Created via API"). The account only holds a few, so once they're used up the archive fails with
// "Your account has reached the maximum number of certificates". This revokes those CI-made development certificates
// before the archive. Certificates made any other way (on your own Mac, distribution ones) are left alone.
// Revoking a development certificate doesn't touch builds already on TestFlight or the App Store.
//
// Needs ASC_KEY_ID, ASC_ISSUER_ID and the .p8 key's path as the first argument (the workflow writes it from secrets).
import { readFileSync } from "node:fs";
import { createPrivateKey, sign } from "node:crypto";

const [keyPath] = process.argv.slice(2);
const { ASC_KEY_ID: kid, ASC_ISSUER_ID: iss } = process.env;
if (!keyPath || !kid || !iss) { console.log("No API key; skipping."); process.exit(0); }

const b64u = b => Buffer.from(b).toString("base64url");
const now = Math.floor(Date.now() / 1000);
const head = b64u(JSON.stringify({ alg: "ES256", kid, typ: "JWT" }));
const body = b64u(JSON.stringify({ iss, iat: now, exp: now + 600, aud: "appstoreconnect-v1" }));
const sig = sign("sha256", Buffer.from(`${head}.${body}`), { key: createPrivateKey(readFileSync(keyPath)), dsaEncoding: "ieee-p1363" });
const auth = { Authorization: `Bearer ${head}.${body}.${b64u(sig)}` };

const api = "https://api.appstoreconnect.apple.com/v1/certificates";
const res = await fetch(`${api}?limit=200&fields[certificates]=name,displayName,certificateType,expirationDate`, { headers: auth });
if (!res.ok) { console.log(`Listing certificates failed: ${res.status} ${await res.text()}`); process.exit(0); }
const certs = (await res.json()).data ?? [];

const dev = c => ["DEVELOPMENT", "IOS_DEVELOPMENT"].includes(c.attributes.certificateType);
const fromCI = c => /created via api/i.test(`${c.attributes.name} ${c.attributes.displayName}`);
for (const c of certs.filter(dev)) console.log(`${fromCI(c) ? "revoke" : "keep  "} ${c.attributes.certificateType} "${c.attributes.displayName ?? c.attributes.name}" until ${c.attributes.expirationDate}`);

for (const c of certs.filter(c => dev(c) && fromCI(c))) {
  const r = await fetch(`${api}/${c.id}`, { method: "DELETE", headers: auth });
  console.log(`  ${c.id}: ${r.ok ? "revoked" : `failed ${r.status} ${await r.text()}`}`);
}
