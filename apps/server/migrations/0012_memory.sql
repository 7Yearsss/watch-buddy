-- Memory (docs/design/43 §4): each note gets a kind, an end date for things that pass ("Friday's exam"), and whether
-- the owner wrote it themself; a short profile of the owner, rewritten from the notes once a week and editable; and
-- the conversation kept longer (free 30 days, Plus all) so an old line can come back when it's relevant.
ALTER TABLE talk_notes ADD COLUMN kind TEXT NOT NULL DEFAULT 'fact';
ALTER TABLE talk_notes ADD COLUMN until TEXT;
ALTER TABLE talk_notes ADD COLUMN mine INTEGER NOT NULL DEFAULT 0;
CREATE TABLE talk_profile (
  user_id TEXT PRIMARY KEY,
  text    TEXT NOT NULL,
  at      TEXT NOT NULL,   -- the day it was written
  by      TEXT NOT NULL    -- 'pet' (rewritten from the notes) or 'owner' (edited)
);
CREATE INDEX talk_turns_user_day ON talk_turns (user_id, day);
