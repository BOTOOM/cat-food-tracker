INSERT INTO cats (name, sex, breed, color, birth_date, bowl_weight_g, notes)
VALUES
    ('Jack', 'male', 'Tabby', '', NULL, 114, 'Edad reportada: 4 años.'),
    ('Rosie', 'female', '', 'Negra', NULL, 113, '')
ON CONFLICT (name) DO UPDATE SET
    sex = EXCLUDED.sex,
    breed = EXCLUDED.breed,
    color = EXCLUDED.color,
    bowl_weight_g = EXCLUDED.bowl_weight_g;

INSERT INTO bowl_measurements (cat_id, measured_at, total_weight_g, empty_bowl_weight_g, food_weight_g, notes)
SELECT id, '2026-12-02T12:03:00-05:00'::timestamptz, 217, 114, 103, 'Registro inicial reportado a las 12:03 del 2026-12-02.'
FROM cats WHERE name = 'Jack'
ON CONFLICT (cat_id, measured_at) DO NOTHING;

INSERT INTO bowl_measurements (cat_id, measured_at, total_weight_g, empty_bowl_weight_g, food_weight_g, notes)
SELECT id, '2026-12-02T12:03:00-05:00'::timestamptz, 201, 113, 88, 'Registro inicial reportado a las 12:03 del 2026-12-02.'
FROM cats WHERE name = 'Rosie'
ON CONFLICT (cat_id, measured_at) DO NOTHING;
