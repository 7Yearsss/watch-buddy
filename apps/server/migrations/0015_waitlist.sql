-- The site's waitlist (docs/design/10): an email and the site's language, used only to say the app is out, then
-- deleted. Read it with `wrangler d1 execute pulseling --remote --command "SELECT lang, COUNT(*) FROM waitlist GROUP BY lang"`.
CREATE TABLE waitlist (
  email      TEXT PRIMARY KEY,  -- lower-cased
  lang       TEXT NOT NULL,     -- the site page it was left on (zh, en, ja, ...)
  created_at TEXT NOT NULL
);
