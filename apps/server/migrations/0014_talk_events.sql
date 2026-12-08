-- How talk goes, anonymously (docs/design/44 §3.4): one counter per month and kind, no user ids, no words.
-- Kinds: answered, failed (no line passed), heavy / urgent / injury / diet (fixed answers), health (a question about
-- your numbers), health_fallback (its answer didn't pass, the numbers showed alone), numbers_only (the switch was on),
-- flagged ("这句不对"), and topic:<sleep|steps|heart|ready|train|fitness|week>. Read it with
-- `wrangler d1 execute pulseling --remote --command "SELECT * FROM talk_events ORDER BY month DESC, n DESC"`;
-- the flagged turns themselves: `SELECT day, you, it FROM talk_reports ORDER BY day DESC LIMIT 50`.
CREATE TABLE talk_events (
  month TEXT NOT NULL,   -- YYYY-MM
  kind  TEXT NOT NULL,
  n     INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (month, kind)
);
