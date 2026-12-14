import { fileURLToPath } from "node:url";
import { defineConfig } from "vitest/config";

// The talk exam only (talk.eval.ts): kept out of the normal test run, which must not call a real model.
export default defineConfig({
  root: fileURLToPath(new URL(".", import.meta.url)),
  test: {
    include: ["*.eval.ts"],
    // one model at a time, one case at a time: the gateway's rate limit, and the table in order
    fileParallelism: false,
    sequence: { concurrent: false },
  },
});
