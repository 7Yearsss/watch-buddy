-- The lighthouse everyone lights together (docs/design/39 §6.3): one row per week, no user ids.
CREATE TABLE beacon (
  week    TEXT PRIMARY KEY,          -- Monday, YYYY-MM-DD
  lights  INTEGER NOT NULL DEFAULT 0,
  target  INTEGER NOT NULL           -- set at the week's first light from the week before
);
