-- Squads (docs/design/04, 合作 Boss): up to 3 friends face one big boss each week. Damage comes from each member's own
-- settled days (how they did against their own usual), so nothing needs to be stored per hit.
CREATE TABLE squads (
  id          TEXT PRIMARY KEY,
  created_at  TEXT NOT NULL
);

CREATE TABLE squad_members (
  user_id     TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  squad_id    TEXT NOT NULL REFERENCES squads(id) ON DELETE CASCADE,
  joined_at   TEXT NOT NULL
);
CREATE INDEX squad_members_squad ON squad_members(squad_id);

CREATE TABLE squad_invites (
  squad_id    TEXT NOT NULL REFERENCES squads(id) ON DELETE CASCADE,
  from_id     TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  to_id       TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  created_at  TEXT NOT NULL,
  PRIMARY KEY (squad_id, to_id)
);
