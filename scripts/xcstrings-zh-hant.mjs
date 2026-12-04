// Adds a Traditional Chinese (zh-Hant) localization to every string of the Apple apps' String Catalogs, generated from
// the Simplified source by OpenCC s2twp (Simplified → Traditional, Taiwan phrasing). Rerun after adding or changing
// strings in Xcode:   pnpm xcstrings:zh-hant
//
// Source text per key: its zh-Hans localization when it has one (InfoPlist keys like NSHealthShareUsageDescription),
// else the key itself (sourceLanguage is zh-Hans, so the key is the Chinese text). Every stringUnit leaf is converted,
// so plural / device variations and substitutions come through with the same shape. OpenCC only touches Chinese
// characters, so %lld / %@ / %1$@ stay as they are. zh-Hant is regenerated on every run: fix wording in zh-Hans.
// Output keeps Xcode's own layout (2-space JSON, `"key" : value` or `"key": value` as the file has it, keys in place,
// localizations sorted), so the diff is only the new zh-Hant blocks.
import { readFileSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import OpenCC from "opencc-js";

const root = (p) => fileURLToPath(new URL(`../${p}`, import.meta.url));
export const CATALOGS = ["apps/apple/Shared/Resources/Localizable.xcstrings", "apps/apple/iOS/InfoPlist.xcstrings", "apps/apple/Watch/InfoPlist.xcstrings"];

const toHant = OpenCC.Converter({ from: "cn", to: "twp" });
const SPECIFIERS = /%(?:\d+\$)?[-+ #0]*\d*(?:\.\d+)?(?:hh|h|ll|l|q|L|z|t|j)?[@dDuUxXoOfeEgGcCsSpaAi%]|%#@\w+@/g;
const specs = (s) => (s.match(SPECIFIERS) ?? []).sort().join(" ");

function convertText(s, where) {
  const out = toHant(s);
  if (specs(out) !== specs(s)) throw new Error(`format specifiers changed in ${where}: ${JSON.stringify(s)} → ${JSON.stringify(out)}`);
  return out;
}

/** Deep copy of a localization with every stringUnit value converted. */
function convertTree(node, where) {
  if (Array.isArray(node)) return node.map((x) => convertTree(x, where));
  if (!node || typeof node !== "object") return node;
  const out = {};
  for (const [k, v] of Object.entries(node)) {
    out[k] = k === "stringUnit" ? { ...v, state: "translated", value: convertText(v.value, where) } : convertTree(v, where);
  }
  return out;
}

export function addZhHant(catalog) {
  const source = catalog.sourceLanguage;
  if (source !== "zh-Hans") throw new Error(`expected sourceLanguage zh-Hans, got ${source}`);
  let added = 0;
  for (const [key, entry] of Object.entries(catalog.strings)) {
    if (entry.shouldTranslate === false) continue;
    const hans = entry.localizations?.["zh-Hans"];
    const hant = hans ? convertTree(hans, key) : { stringUnit: { state: "translated", value: convertText(key, key) } };
    const locs = { ...(entry.localizations ?? {}), "zh-Hant": hant };
    entry.localizations = Object.fromEntries(Object.keys(locs).sort().map((l) => [l, locs[l]]));
    added++;
  }
  return added;
}

/** JSON in the file's own style: Xcode writes `"key" : value`; JSON.stringify writes `"key": value`. */
export function format(obj, like) {
  let out = JSON.stringify(obj, null, 2);
  if (/^\s*"[^"\n]*" : /m.test(like)) out = out.replace(/^(\s*"(?:[^"\\]|\\.)*"): /gm, "$1 : ");
  if (like.includes("\r\n")) out = out.replace(/\n/g, "\r\n");
  return out + (like.match(/\r?\n$/)?.[0] ?? "");
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) {
  for (const rel of CATALOGS) {
    const path = root(rel);
    const text = readFileSync(path, "utf8");
    const catalog = JSON.parse(text);
    const n = addZhHant(catalog);
    const out = format(catalog, text);
    JSON.parse(out);
    writeFileSync(path, out);
    console.log(`${rel}: zh-Hant for ${n} strings`);
  }
}
