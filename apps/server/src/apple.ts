/**
 * Apple's two signed things the server trusts (docs/design/15):
 * - Sign in with Apple identity tokens: an RS256 JWT, checked against Apple's published keys.
 * - App Store transactions (StoreKit 2 `jwsRepresentation`): an ES256 JWS whose x5c chain must end at Apple Root CA - G3.
 * Only WebCrypto, so it runs on Workers without Node's X.509.
 */

const b64urlBytes = (s: string) => Uint8Array.from(atob(s.replace(/-/g, "+").replace(/_/g, "/") + "===".slice((s.length + 3) % 4)), (c) => c.charCodeAt(0));
const b64Bytes = (s: string) => Uint8Array.from(atob(s), (c) => c.charCodeAt(0));
const json = (bytes: Uint8Array) => JSON.parse(new TextDecoder().decode(bytes));
const hex = (bytes: ArrayBuffer | Uint8Array) => [...new Uint8Array(bytes)].map((b) => b.toString(16).padStart(2, "0")).join("");

export class AppleProofError extends Error {}
const fail = (why: string): never => {
  throw new AppleProofError(why);
};

// ───── Sign in with Apple ─────

export interface AppleKey extends JsonWebKey {
  kid: string;
}
export type AppleKeys = () => Promise<AppleKey[]>;

let keyCache: { at: number; keys: AppleKey[] } | null = null;
/** Apple's signing keys for identity tokens, cached for an hour (they rotate rarely, and a new kid refetches). */
export const appleKeys: AppleKeys = async () => {
  if (keyCache && Date.now() - keyCache.at < 3600_000) return keyCache.keys;
  const res = await fetch("https://appleid.apple.com/auth/keys");
  if (!res.ok) fail(`Apple keys: ${res.status}`);
  const keys = ((await res.json()) as { keys: AppleKey[] }).keys;
  keyCache = { at: Date.now(), keys };
  return keys;
};

/** Checks an identity token from ASAuthorizationAppleIDCredential and returns the stable user id (`sub`). */
export async function verifyIdentityToken(token: string, audiences: string[], now: Date, keys: AppleKeys = appleKeys): Promise<{ sub: string }> {
  const [h, p, sig] = token.split(".");
  if (!h || !p || !sig) fail("not a JWT");
  const header = json(b64urlBytes(h!)) as { alg?: string; kid?: string };
  const claims = json(b64urlBytes(p!)) as { iss?: string; aud?: string; exp?: number; sub?: string };
  if (header.alg !== "RS256") fail("unexpected alg");
  let jwk = (await keys()).find((k) => k.kid === header.kid);
  if (!jwk && keys === appleKeys) {
    keyCache = null;
    jwk = (await keys()).find((k) => k.kid === header.kid);
  }
  if (!jwk) fail("unknown key");
  const key = await crypto.subtle.importKey("jwk", { kty: jwk!.kty, n: jwk!.n, e: jwk!.e, alg: "RS256", ext: true }, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["verify"]);
  const ok = await crypto.subtle.verify("RSASSA-PKCS1-v1_5", key, b64urlBytes(sig!), new TextEncoder().encode(`${h}.${p}`));
  if (!ok) fail("bad signature");
  if (claims.iss !== "https://appleid.apple.com") fail("wrong issuer");
  if (!claims.aud || !audiences.includes(claims.aud)) fail("wrong audience");
  if (!claims.exp || claims.exp * 1000 < now.getTime() - 60_000) fail("expired");
  if (!claims.sub) fail("no subject");
  return { sub: claims.sub! };
}

// ───── App Store transactions ─────

/** SHA-256 of Apple Root CA - G3 (DER), https://www.apple.com/certificateauthority/. */
export const APPLE_ROOT_G3_SHA256 = "63343abfb89a6a03ebb57e9b3f5fa7be7c4f5c756f3017b3a8c488c3653e9179";
/** Marker extensions: the leaf is an App Store receipt signer, the intermediate is Apple's WWDR CA (as Apple's library checks). */
const LEAF_OID = Uint8Array.of(0x06, 0x0a, 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x63, 0x64, 0x06, 0x0b, 0x01); // 1.2.840.113635.100.6.11.1
const INTERMEDIATE_OID = Uint8Array.of(0x06, 0x0a, 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x63, 0x64, 0x06, 0x02, 0x01); // 1.2.840.113635.100.6.2.1

/** The fields of a signed transaction the server uses. */
export interface AppStoreTransaction {
  bundleId: string;
  productId: string;
  originalTransactionId: string;
  transactionId: string;
  /** ms since 1970; subscriptions only. */
  expiresDate?: number;
  revocationDate?: number;
  appAccountToken?: string;
  environment?: string;
  type?: string;
}

interface Der {
  tag: number;
  /** The whole element, header included. */
  all: Uint8Array;
  body: Uint8Array;
}

function der(bytes: Uint8Array, at = 0): Der & { end: number } {
  const tag = bytes[at]!;
  let len = bytes[at + 1]!;
  let head = 2;
  if (len & 0x80) {
    const n = len & 0x7f;
    len = 0;
    for (let i = 0; i < n; i++) len = len * 256 + bytes[at + 2 + i]!;
    head += n;
  }
  const end = at + head + len;
  if (end > bytes.length) fail("truncated DER");
  return { tag, all: bytes.subarray(at, end), body: bytes.subarray(at + head, end), end };
}

function children(el: Der): Der[] {
  const out: Der[] = [];
  for (let at = 0; at < el.body.length; ) {
    const c = der(el.body, at);
    out.push(c);
    at = c.end;
  }
  return out;
}

const contains = (hay: Uint8Array, needle: Uint8Array) => {
  outer: for (let i = 0; i + needle.length <= hay.length; i++) {
    for (let j = 0; j < needle.length; j++) if (hay[i + j] !== needle[j]) continue outer;
    return true;
  }
  return false;
};

const OID_P256 = "06082a8648ce3d030107";
const OID_P384 = "06052b81040022";
const OID_ECDSA_SHA256 = "06082a8648ce3d040302";
const OID_ECDSA_SHA384 = "06082a8648ce3d040303";

interface Cert {
  raw: Uint8Array;
  tbs: Uint8Array;
  sigHash: "SHA-256" | "SHA-384";
  signature: Uint8Array;
  spki: Uint8Array;
  curve: "P-256" | "P-384";
  notBefore: number;
  notAfter: number;
}

function parseTime(el: Der): number {
  const s = new TextDecoder().decode(el.body);
  // UTCTime YYMMDDHHMMSSZ or GeneralizedTime YYYYMMDDHHMMSSZ
  const full = el.tag === 0x17 ? (Number(s.slice(0, 2)) >= 50 ? "19" : "20") + s : s;
  return Date.UTC(+full.slice(0, 4), +full.slice(4, 6) - 1, +full.slice(6, 8), +full.slice(8, 10), +full.slice(10, 12), +full.slice(12, 14));
}

export function parseCert(raw: Uint8Array): Cert {
  const top = der(raw);
  const [tbs, alg, sig] = children(top);
  if (!tbs || !alg || !sig) fail("bad certificate");
  const algOid = hex(children(alg!)[0]!.all);
  const sigHash = algOid === OID_ECDSA_SHA256 ? "SHA-256" : algOid === OID_ECDSA_SHA384 ? "SHA-384" : fail("unsupported signature");
  const fields = children(tbs!);
  const i = fields[0]!.tag === 0xa0 ? 1 : 0; // explicit version
  const validity = children(fields[i + 3]!);
  const spki = fields[i + 5]!;
  const curveOid = hex(children(children(spki)[0]!)[1]!.all);
  const curve = curveOid === OID_P256 ? "P-256" : curveOid === OID_P384 ? "P-384" : fail("unsupported curve");
  return {
    raw,
    tbs: tbs!.all,
    sigHash: sigHash as Cert["sigHash"],
    signature: sig!.body.subarray(1), // BIT STRING: skip the unused-bits byte
    spki: spki.all,
    curve: curve as Cert["curve"],
    notBefore: parseTime(validity[0]!),
    notAfter: parseTime(validity[1]!),
  };
}

/** DER ECDSA-Sig-Value { r, s } → WebCrypto's fixed-width r‖s. */
function rawSignature(sig: Uint8Array, size: number): Uint8Array {
  const [r, s] = children(der(sig));
  const out = new Uint8Array(size * 2);
  for (const [k, v] of [r!, s!].entries()) {
    let b = v.body;
    while (b.length > size && b[0] === 0) b = b.subarray(1);
    out.set(b, size * (k + 1) - b.length);
  }
  return out;
}

const keyOf = (c: Cert) => crypto.subtle.importKey("spki", c.spki, { name: "ECDSA", namedCurve: c.curve }, false, ["verify"]);

/** `child` was signed by `parent`'s key. */
async function signedBy(child: Cert, parent: Cert): Promise<boolean> {
  const size = parent.curve === "P-256" ? 32 : 48;
  return crypto.subtle.verify({ name: "ECDSA", hash: child.sigHash }, await keyOf(parent), rawSignature(child.signature, size), child.tbs);
}

/**
 * Checks a StoreKit 2 signed transaction: the chain leaf → intermediate → Apple Root CA - G3 (pinned by hash), each
 * link's signature and dates, the marker extensions, then the JWS signature itself. `root` can be swapped in tests.
 */
export async function verifyTransaction(jws: string, now: Date, root = APPLE_ROOT_G3_SHA256): Promise<AppStoreTransaction> {
  return verifySigned<AppStoreTransaction>(jws, now, root);
}

/** An App Store Server Notification (V2), as far as the server reads it. */
export interface AppStoreNotice {
  notificationType: string;
  subtype?: string;
  notificationUUID?: string;
  data?: { bundleId?: string; environment?: string; signedTransactionInfo?: string };
}

/** Checks an App Store Server Notification's signedPayload: the same chain and signature as a transaction. */
export async function verifyNotice(jws: string, now: Date, root = APPLE_ROOT_G3_SHA256): Promise<AppStoreNotice> {
  return verifySigned<AppStoreNotice>(jws, now, root);
}

async function verifySigned<T>(jws: string, now: Date, root: string): Promise<T> {
  const [h, p, sig] = jws.split(".");
  if (!h || !p || !sig) fail("not a JWS");
  const header = json(b64urlBytes(h!)) as { alg?: string; x5c?: string[] };
  if (header.alg !== "ES256" || header.x5c?.length !== 3) fail("unexpected header");
  const [leaf, mid, top] = header.x5c!.map((c) => parseCert(b64Bytes(c)));
  if (hex(await crypto.subtle.digest("SHA-256", top!.raw)) !== root) fail("not Apple's root");
  const t = now.getTime();
  for (const c of [leaf!, mid!, top!]) if (t < c.notBefore || t > c.notAfter) fail("certificate out of date");
  if (!contains(leaf!.tbs, LEAF_OID) || !contains(mid!.tbs, INTERMEDIATE_OID)) fail("not an App Store signer");
  if (!(await signedBy(mid!, top!)) || !(await signedBy(leaf!, mid!))) fail("broken chain");
  if (leaf!.curve !== "P-256") fail("unexpected leaf key");
  const ok = await crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, await keyOf(leaf!), b64urlBytes(sig!), new TextEncoder().encode(`${h}.${p}`));
  if (!ok) fail("bad signature");
  return json(b64urlBytes(p!)) as T;
}
