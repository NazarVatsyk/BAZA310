
DROP INDEX IF EXISTS exams.time_slot_center_type_cat_start_idx;
DROP INDEX IF EXISTS exams.registrations_slot_active_idx;
DROP INDEX IF EXISTS exams.registrations_candidate_idx;
DROP INDEX IF EXISTS exams.time_slot_type_start_idx;

-- I1: Q1, пошук слотів за центром, типом, категорією й періодом
CREATE INDEX time_slot_center_type_cat_start_idx
    ON exams.time_slot (center_id, exam_type, category_code, starts_at);

-- I2: Q1, реєстрації слота, що займають місце
CREATE INDEX registrations_slot_active_idx
    ON exams.registrations (slot_id)
    WHERE status != 'cancelled';

-- I3: Q2, реєстрації кандидата
CREATE INDEX registrations_candidate_idx
    ON exams.registrations (candidate_id);

-- I4: Q3, слоти заданого типу за період
CREATE INDEX time_slot_type_start_idx
    ON exams.time_slot (exam_type, starts_at);