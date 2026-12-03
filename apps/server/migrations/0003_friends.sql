-- Friends (docs/design/04, 好友玩法 v2). A short code to add each other; friendships are stored both ways.
ALTER TABLE users ADD COLUMN code TEXT;
CREATE UNIQUE INDEX users_code ON users(code);

CREATE TABLE friends (
  user_id     TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  friend_id   TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  created_at  TEXT NOT NULL,
  PRIMARY KEY (user_id, friend_id)
);

-- One row per spar: who challenged whom, the two tactics, and the engine's result (JSON) so both sides can replay it.
-- Each side can answer once with an emoji.
CREATE TABLE spars (
  id                   TEXT PRIMARY KEY,
  challenger           TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  defender             TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  date                 TEXT NOT NULL,
  attack               TEXT NOT NULL,
  defence              TEXT NOT NULL,
  result               TEXT NOT NULL,
  challenger_reaction  TEXT,
  defender_reaction    TEXT,
  created_at           TEXT NOT NULL
);
CREATE INDEX spars_challenger ON spars(challenger, date);
CREATE INDEX spars_defender ON spars(defender, date);
