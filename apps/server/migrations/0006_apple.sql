-- Sign in with Apple and App Store purchases (docs/design/15).

-- The Apple account that owns this save (Sign in with Apple's stable `sub`), once linked.
ALTER TABLE users ADD COLUMN apple_sub TEXT;
CREATE UNIQUE INDEX users_apple_sub ON users (apple_sub);

-- More devices on one account: signing in on a new phone adds a token here instead of replacing the first.
CREATE TABLE tokens (
  token_hash  TEXT PRIMARY KEY,
  user_id     TEXT NOT NULL,
  created_at  TEXT NOT NULL
);
CREATE INDEX tokens_user ON tokens (user_id);

-- Verified App Store subscriptions, one row per original transaction (renewals update it).
CREATE TABLE purchases (
  original_id  TEXT PRIMARY KEY,
  user_id      TEXT NOT NULL,
  product      TEXT NOT NULL,
  expires_at   TEXT,
  revoked      INTEGER NOT NULL DEFAULT 0,
  updated_at   TEXT NOT NULL
);
CREATE INDEX purchases_user ON purchases (user_id);
