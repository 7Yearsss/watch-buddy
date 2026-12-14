-- "That's not right" (docs/design/44 §3.4): one turn the owner flagged from the chat, kept for review for 90 days.
-- Only that turn: what they said and what it answered. Deleted with "forget everything" and with the account.
CREATE TABLE talk_reports (
  user_id TEXT NOT NULL,
  day     TEXT NOT NULL,   -- the day it was flagged
  you     TEXT NOT NULL,
  it      TEXT NOT NULL
);
CREATE INDEX talk_reports_user_day ON talk_reports (user_id, day);
CREATE INDEX talk_reports_day ON talk_reports (day);
