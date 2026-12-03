-- Friend gifts (docs/design/12, 每天给好友送一件): one a day from each friend to each friend, opened by the receiver.
CREATE TABLE gifts (
  id          TEXT PRIMARY KEY,
  sender      TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  receiver    TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  date        TEXT NOT NULL,
  item        TEXT NOT NULL,
  rare        INTEGER NOT NULL DEFAULT 0,
  opened_at   TEXT,
  created_at  TEXT NOT NULL,
  UNIQUE (sender, receiver, date)
);
CREATE INDEX gifts_receiver ON gifts(receiver, opened_at);
CREATE INDEX gifts_sender ON gifts(sender, date);
