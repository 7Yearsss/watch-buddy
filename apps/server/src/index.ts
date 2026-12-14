import { createApp } from "./app";
import { d1Store } from "./store";
import { openAiGateway, withFallback, workersAiGateway } from "./ai";
import { vectorRecall } from "./recall";
import { vectorKnowledge } from "./knowledge";

export interface Env {
  DB: D1Database;
  /** "1" only in .dev.vars for `wrangler dev`: enables CORS for the web prototype and the debug state endpoint. */
  DEV?: string;
  /** wrangler.jsonc "ratelimits": new accounts per IP per minute. */
  ACCOUNTS_LIMITER?: RateLimit;
  /** The phone app's bundle id(s), comma-separated: Sign in with Apple and App Store purchases must be for it. */
  APPLE_BUNDLE_IDS?: string;
  /** The model gateway for the pet's words (OpenAI-compatible chat completions): URL, key (a secret) and model name. All three or none. */
  AI_URL?: string;
  AI_KEY?: string;
  AI_MODEL?: string;
  /** "numbers" turns health answers into the numbers alone, no advice (docs/design/44 §3.4); a dashboard variable, no deploy. */
  HEALTH_TALK?: string;
  /** Workers AI and the "talk-turns" Vectorize index, for recall by meaning; a deploy without the index leaves them out. */
  AI?: Ai;
  VEC?: VectorizeIndex;
}

/** One app per Worker instance (bindings don't change within one), so the config cache survives between requests. */
let app: ReturnType<typeof createApp> | null = null;

export default {
  fetch(req: Request, env: Env, ctx: ExecutionContext) {
    const limiter = env.ACCOUNTS_LIMITER;
    app ??= createApp({
      store: d1Store(env.DB),
      dev: env.DEV === "1",
      appleBundleIds: (env.APPLE_BUNDLE_IDS ?? "").split(",").map((s) => s.trim()).filter(Boolean),
      // the main gateway gets 5 s when Workers AI can step in, so a stuck request still leaves time for the fallback
      gateway: withFallback(
        env.AI_URL && env.AI_KEY && env.AI_MODEL ? openAiGateway(env.AI_URL, env.AI_KEY, env.AI_MODEL, fetch, env.AI ? 5000 : 8000) : undefined,
        env.AI ? workersAiGateway(env.AI) : undefined,
      ),
      recall: env.AI && env.VEC ? vectorRecall(env.AI, env.VEC) : undefined,
      knowledge: env.AI && env.VEC ? vectorKnowledge(env.AI, env.VEC) : undefined,
      healthTalk: env.HEALTH_TALK === "numbers" ? "numbers" : "full",
      allowNewAccount: limiter ? async (key) => (await limiter.limit({ key })).success : undefined,
    });
    return app.fetch(req, env, ctx);
  },
} satisfies ExportedHandler<Env>;
