-- Talking with the pet (docs/design/24): what the owner told it that it keeps (at most 20, the owner can read and
-- delete each), and the last two days of the conversation (so it can carry on; older turns are dropped on write).
CREATE TABLE talk_notes (
  user_id TEXT NOT NULL,
  id      TEXT NOT NULL,
  text    TEXT NOT NULL,
  at      TEXT NOT NULL,
  PRIMARY KEY (user_id, id)
);
CREATE TABLE talk_turns (
  user_id TEXT NOT NULL,
  day     TEXT NOT NULL,
  n       INTEGER NOT NULL,
  you     TEXT NOT NULL,
  it      TEXT NOT NULL,
  PRIMARY KEY (user_id, day, n)
);
