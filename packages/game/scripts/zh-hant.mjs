// Traditional Chinese game copy, generated (never hand-edited): src/copy/zh.ts run through OpenCC s2twp
// (Simplified → Traditional, Taiwan phrasing). The whole source file is converted so zh-hant.ts keeps zh.ts's layout
// line for line; keys and `{params}` are ASCII and pass through untouched.
//   pnpm --filter @pulseling/game copy:zh-hant     (or: pnpm copy:zh-hant from the repo root)
import { readFileSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import OpenCC from "opencc-js";

const here = (p) => fileURLToPath(new URL(p, import.meta.url));
export const SOURCE = here("../src/copy/zh.ts");
export const TARGET = here("../src/copy/zh-hant.ts");

const HEADER = `/**
 * Traditional Chinese (Taiwan) game copy. GENERATED from zh.ts by OpenCC s2twp — do not edit by hand; change zh.ts
 * and run \`pnpm copy:zh-hant\` (packages/game/scripts/zh-hant.mjs). The test suite fails when this file is stale.
 */
`;

let convert;
/** zh.ts source text → zh-hant.ts source text. */
export function generate(source) {
  convert ??= OpenCC.Converter({ from: "cn", to: "twp" });
  const body = source.replace(/^\/\*\*[\s\S]*?\*\/\r?\n/, "");
  const out = convert(body).replace(/^export const zh: /m, "export const zhHant: ");
  if (!/^export const zhHant: /m.test(out)) throw new Error("zh.ts no longer starts its catalog with `export const zh: `");
  return HEADER + out;
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) {
  const out = generate(readFileSync(SOURCE, "utf8"));
  writeFileSync(TARGET, out);
  console.log(`wrote ${TARGET}`);
}
