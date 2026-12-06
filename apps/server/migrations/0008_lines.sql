-- The pet's AI-written lines (docs/design/17, 23): one per user per day per scene, kept so the same morning
-- always shows the same words and a day costs at most one generation per scene.
CREATE TABLE lines (
  user_id  TEXT NOT NULL,
  date     TEXT NOT NULL,
  scene    TEXT NOT NULL,
  text     TEXT NOT NULL,
  PRIMARY KEY (user_id, date, scene)
);
