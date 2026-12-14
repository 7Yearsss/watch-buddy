// Prints wrangler.jsonc as JSON without the recall bindings (ai, vectorize), for a deploy where the Vectorize index
// isn't there (a token without Vectorize rights). Whole-line comments only; the config has no others.
import { readFileSync } from "node:fs";
const text = readFileSync(new URL("../wrangler.jsonc", import.meta.url), "utf8")
  .split("\n")
  .filter((l) => !/^\s*\/\//.test(l))
  .join("\n");
const config = JSON.parse(text);
delete config.ai;
delete config.vectorize;
process.stdout.write(JSON.stringify(config, null, 2));
