BEGIN;

SELECT *
FROM exams.time_slot
WHERE slot_id = 18415
FOR UPDATE;

WITH new_slot AS (
    SELECT slot_id, starts_at
    FROM exams.time_slot
    WHERE slot_id = 18415 AND capacity > 0
), category AS(
    SELECT category_code
    FROM exams.time_slot
    WHERE slot_id = (SELECT slot_id FROM new_slot)
), valid_age AS(
    SELECT 1
    FROM exams.candidates c
    JOIN exams.category k ON k.code = (SELECT category_code FROM category)
    WHERE c.candidate_id = 1
      AND c.age >= k.min_age
), month_count AS (
    SELECT COUNT(*) AS n_reg
    FROM exams.registrations
    WHERE candidate_id = 1
      AND date_trunc('month', registered_at) = date_trunc('month', current_date)
), too_close AS (
    SELECT 1
    FROM exams.registrations r
    JOIN exams.time_slot t ON t.slot_id = r.slot_id
    CROSS JOIN new_slot n
    WHERE r.candidate_id = 1
      AND r.status IN ('active','finished')
      AND t.starts_at BETWEEN n.starts_at - interval '10 day'
                          AND n.starts_at + interval '10 day'
), upd AS (
    UPDATE exams.time_slot ts
    SET capacity = ts.capacity - 1
    FROM new_slot n
    WHERE ts.slot_id = n.slot_id
      AND (SELECT n_reg FROM month_count) < 4
      AND NOT EXISTS (SELECT 1 FROM too_close)
      AND EXISTS(SELECT 1 FROM valid_age)
    RETURNING ts.slot_id
)
INSERT INTO exams.registrations
SELECT 57236, 1, slot_id, timestamptz '2026-12-02 12:00:00', 'active'
FROM upd;
COMMIT;

-- test setting
-- DELETE FROM exams.registrations WHERE reg_id=57236;
--
--
-- UPDATE exams.time_slot
-- SET capacity=1
-- WHERE slot_id=18415;