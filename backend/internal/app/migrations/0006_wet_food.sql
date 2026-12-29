CREATE TABLE IF NOT EXISTS wet_food_dishes (
    id BIGSERIAL PRIMARY KEY,
    name TEXT NOT NULL,
    empty_weight_g DOUBLE PRECISION NOT NULL CHECK (empty_weight_g >= 0),
    active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX IF NOT EXISTS wet_food_dishes_active_name_unique_idx
    ON wet_food_dishes (lower(name)) WHERE active;

CREATE TABLE IF NOT EXISTS wet_food_entries (
    id BIGSERIAL PRIMARY KEY,
    cat_id BIGINT NOT NULL REFERENCES cats(id) ON DELETE CASCADE,
    dish_id BIGINT NOT NULL REFERENCES wet_food_dishes(id),
    measured_at TIMESTAMPTZ NOT NULL,
    total_weight_g DOUBLE PRECISION NOT NULL CHECK (total_weight_g >= 0),
    notes TEXT NOT NULL DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS wet_food_entries_cat_time_idx
    ON wet_food_entries (cat_id, measured_at DESC);
CREATE INDEX IF NOT EXISTS wet_food_entries_dish_idx
    ON wet_food_entries (dish_id);
