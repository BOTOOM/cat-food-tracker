CREATE TABLE IF NOT EXISTS health_records (
    id BIGSERIAL PRIMARY KEY,
    cat_id BIGINT NOT NULL REFERENCES cats(id) ON DELETE CASCADE,
    category TEXT NOT NULL CHECK (category IN ('vaccine', 'surgery', 'medication', 'deworming')),
    name TEXT NOT NULL,
    occurred_on DATE NOT NULL,
    next_due_on DATE,
    dosage TEXT NOT NULL DEFAULT '',
    frequency TEXT NOT NULL DEFAULT '',
    notes TEXT NOT NULL DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CHECK (next_due_on IS NULL OR next_due_on >= occurred_on)
);

CREATE INDEX IF NOT EXISTS health_records_cat_category_date_idx
    ON health_records (cat_id, category, occurred_on DESC);
