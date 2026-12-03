ALTER TABLE portion_events DROP CONSTRAINT IF EXISTS portion_events_portions_check;
ALTER TABLE portion_events ADD CONSTRAINT portion_events_portions_check CHECK (portions <> 0);
