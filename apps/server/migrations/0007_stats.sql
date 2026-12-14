-- How far people really walk (docs/design/23): one counter per 2,000-step band, no user ids, no dates. Read it
-- with `wrangler d1 execute pulseling --remote --command "SELECT * FROM step_bands ORDER BY band"` to tune the world's stages.
CREATE TABLE step_bands (
  band  INTEGER PRIMARY KEY,   -- 0 = 0–1,999 steps … 15 = 30,000 and over
  days  INTEGER NOT NULL DEFAULT 0
);
