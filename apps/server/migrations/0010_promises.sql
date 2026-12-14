-- What the owner said they'd do tomorrow (docs/design/24): checked against the real numbers the morning after.
CREATE TABLE talk_promises (
  user_id TEXT NOT NULL,
  day     TEXT NOT NULL,
  kind    TEXT NOT NULL,
  target  INTEGER NOT NULL,
  PRIMARY KEY (user_id, day, kind)
);
