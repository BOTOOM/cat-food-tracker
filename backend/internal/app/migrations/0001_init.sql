CREATE TABLE IF NOT EXISTS cats (
    id BIGSERIAL PRIMARY KEY,
    name TEXT NOT NULL UNIQUE,
    sex TEXT NOT NULL DEFAULT '',
    breed TEXT NOT NULL DEFAULT '',
    color TEXT NOT NULL DEFAULT '',
    microchip TEXT NOT NULL DEFAULT '',
    birth_date DATE,
    bowl_weight_g DOUBLE PRECISION NOT NULL CHECK (bowl_weight_g >= 0),
    notes TEXT NOT NULL DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    archived_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS feeding_schedules (
    id BIGSERIAL PRIMARY KEY,
    cat_id BIGINT NOT NULL REFERENCES cats(id) ON DELETE CASCADE,
    time_of_day TIME NOT NULL,
    portions INTEGER NOT NULL CHECK (portions > 0),
    portion_weight_g DOUBLE PRECISION NOT NULL DEFAULT 10 CHECK (portion_weight_g > 0),
    active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS portion_events (
    id BIGSERIAL PRIMARY KEY,
    cat_id BIGINT NOT NULL REFERENCES cats(id) ON DELETE CASCADE,
    occurred_at TIMESTAMPTZ NOT NULL,
    portions INTEGER NOT NULL CHECK (portions > 0),
    portion_weight_g DOUBLE PRECISION NOT NULL DEFAULT 10 CHECK (portion_weight_g > 0),
    source TEXT NOT NULL DEFAULT 'manual',
    notes TEXT NOT NULL DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS bowl_measurements (
    id BIGSERIAL PRIMARY KEY,
    cat_id BIGINT NOT NULL REFERENCES cats(id) ON DELETE CASCADE,
    measured_at TIMESTAMPTZ NOT NULL,
    total_weight_g DOUBLE PRECISION NOT NULL CHECK (total_weight_g >= 0),
    empty_bowl_weight_g DOUBLE PRECISION NOT NULL CHECK (empty_bowl_weight_g >= 0),
    food_weight_g DOUBLE PRECISION NOT NULL,
    notes TEXT NOT NULL DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX IF NOT EXISTS bowl_measurements_cat_measured_unique_idx ON bowl_measurements(cat_id, measured_at);
CREATE INDEX IF NOT EXISTS bowl_measurements_cat_time_idx ON bowl_measurements(cat_id, measured_at);
CREATE INDEX IF NOT EXISTS portion_events_cat_time_idx ON portion_events(cat_id, occurred_at);

CREATE TABLE IF NOT EXISTS cat_weights (
    id BIGSERIAL PRIMARY KEY,
    cat_id BIGINT NOT NULL REFERENCES cats(id) ON DELETE CASCADE,
    measured_at TIMESTAMPTZ NOT NULL,
    weight_g DOUBLE PRECISION NOT NULL CHECK (weight_g > 0),
    notes TEXT NOT NULL DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS cat_weights_cat_time_idx ON cat_weights(cat_id, measured_at);

CREATE TABLE IF NOT EXISTS incidents (
    id BIGSERIAL PRIMARY KEY,
    cat_id BIGINT REFERENCES cats(id) ON DELETE CASCADE,
    occurred_at TIMESTAMPTZ NOT NULL,
    type TEXT NOT NULL DEFAULT 'other',
    title TEXT NOT NULL,
    notes TEXT NOT NULL DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS incidents_time_idx ON incidents(occurred_at);
