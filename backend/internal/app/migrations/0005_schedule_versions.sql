CREATE TABLE IF NOT EXISTS feeding_schedule_versions (
    id BIGSERIAL PRIMARY KEY,
    schedule_id BIGINT NOT NULL,
    cat_id BIGINT NOT NULL REFERENCES cats(id) ON DELETE CASCADE,
    time_of_day TIME NOT NULL,
    portions INTEGER NOT NULL CHECK (portions > 0),
    portion_weight_g DOUBLE PRECISION NOT NULL DEFAULT 10 CHECK (portion_weight_g > 0),
    active BOOLEAN NOT NULL,
    effective_from TIMESTAMPTZ NOT NULL,
    effective_to TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CHECK (effective_to IS NULL OR effective_to >= effective_from)
);

CREATE INDEX IF NOT EXISTS feeding_schedule_versions_cat_time_idx
    ON feeding_schedule_versions(cat_id, effective_from, effective_to);
CREATE INDEX IF NOT EXISTS feeding_schedule_versions_schedule_idx
    ON feeding_schedule_versions(schedule_id, effective_from);

INSERT INTO feeding_schedule_versions (
    schedule_id, cat_id, time_of_day, portions, portion_weight_g, active, effective_from, effective_to
)
SELECT id, cat_id, time_of_day, portions, portion_weight_g, active, created_at, NULL
FROM feeding_schedules
ON CONFLICT DO NOTHING;
