BEGIN;

SELECT *
FROM exams.registrations
WHERE reg_id = 57236
FOR UPDATE;

WITH reg AS (
    SELECT r.reg_id, r.candidate_id,
           t.category_code, t.exam_type,
           (t.starts_at AT TIME ZONE 'Europe/Kyiv')::date AS exam_date
    FROM exams.registrations r
    JOIN exams.time_slot t
        ON t.slot_id = r.slot_id
    WHERE r.reg_id = 57236
      AND r.status = 'active'
), medical AS (
    SELECT 1
    FROM exams.medical_certificate m
    JOIN reg ON reg.candidate_id = m.candidate_id
    WHERE reg.exam_date BETWEEN m.issued_at AND m.valid_until
), training AS (
    SELECT 1
    FROM exams.training_certificate c
    JOIN reg ON reg.candidate_id = c.candidate_id AND reg.category_code = c.category_code
    WHERE reg.exam_type = 'theory'
       OR (c.kind = 'practice'
           AND reg.exam_date BETWEEN c.issued_at AND c.valid_until)
), paid AS (
    SELECT 1
    FROM exams.payment
    WHERE reg_id = 57236
), new_attempt AS (
    INSERT INTO exams.attempt (attempt_id, reg_id, examiner_id, result, errors_count)
    SELECT 48554, reg_id, 1, 'passed', 2
    FROM reg
    WHERE EXISTS (SELECT 1 FROM medical)
      AND EXISTS (SELECT 1 FROM training)
      AND EXISTS (SELECT 1 FROM paid)
    RETURNING reg_id
)
UPDATE exams.registrations
SET status = 'finished'
WHERE reg_id IN (SELECT reg_id FROM new_attempt);

COMMIT;

-- test setting
-- DELETE FROM exams.attempt WHERE attempt_id = 48554;
-- UPDATE exams.registrations SET status = 'active' WHERE reg_id = 57236;