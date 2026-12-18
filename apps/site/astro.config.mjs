import { defineConfig } from "astro/config";

// Static site for Cloudflare Pages (docs/design/10). No server code yet: the waitlist goes live with apps/server.
// English at /, other languages at /<code>/ (src/i18n). `site` makes hreflang, canonical and Open Graph URLs absolute:
// change it when the site moves to its own domain.
export default defineConfig({
  site: "https://pulseling.pages.dev",
  build: { inlineStylesheets: "auto" },
  i18n: { locales: ["en", "zh", "zh-hant", "ja", "ko", "de", "fr", "es"], defaultLocale: "en", routing: { prefixDefaultLocale: false } },
});
