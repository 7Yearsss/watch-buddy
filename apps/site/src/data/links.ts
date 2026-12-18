/**
 * Where the site points outside itself. The privacy policy and help page are served by apps/server (legal.ts) at the
 * same URLs the app and App Store Connect use (docs/release/app-review.md); ?lang= picks their language.
 */
const API = "https://api.pulseling.workers.dev";
// Those pages exist in Chinese and English only, and the server falls back to Chinese for a language it doesn't know
// (packages/game pickLocale), so every other page language asks for English.
const legalLang = (lang: string) => (lang === "zh" || lang === "zh-hant" ? "zh" : "en");
export const privacyUrl = (lang: string) => `${API}/privacy?lang=${legalLang(lang)}`;
export const supportUrl = (lang: string) => `${API}/support?lang=${legalLang(lang)}`;
/** Subscriptions use Apple's standard EULA (docs/release/app-review.md). */
export const TERMS_URL = "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/";
/**
 * The App Store page. Set it once the app is live: every "Join the waitlist" button then becomes an App Store link and
 * the waitlist form gives way to it.
 */
export const APP_STORE_URL: string | null = null;
