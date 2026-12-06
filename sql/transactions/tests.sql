-- Regression cases for registration.sql, attempt.sql and cancel.sql.
-- Slot 18415: practice, category B, center 20, starts 2026-12-26 10:00 (Kyiv), capacity 1 in the seed data.
-- Candidate 1 (age 19) has a valid medical certificate and training certificates for B on 2026-12-26.
-- Each case starts with a reset of the rows it uses, so the cases can be run one by one or top to bottom.
-- For the concurrent case, run the A and B parts in two separate query tools in the order shown.


-- Normal runs: every check passes

-- Case 1: Candidate 1 books slot 18415, one place is left
-- Steps: reset, then run registration.sql
DELETE FROM exams.attempt WHERE reg_id IN (57236, 57237);
DELETE FROM exams.payment WHERE reg_id IN (57236, 57237);
DELETE FROM exams.registrations WHERE reg_id IN (57236, 57237) OR reg_id BETWEEN 900001 AND 900005;
UPDATE exams.time_slot SET capacity = 1 WHERE slot_id = 18415;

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

SELECT t.capacity, r.reg_id, r.status
FROM exams.time_slot t
LEFT JOIN exams.registrations r ON r.slot_id = t.slot_id AND r.reg_id = 57236
WHERE t.slot_id = 18415;
-- INSERT 0 1: registration 57236 is 'active' and the capacity of slot 18415 goes from 1 to 0

-- Case 2: Candidate 1 has paid and takes the exam
-- Steps: run right after Case 1 (registration 57236 is 'active'), add the payment, then run attempt.sql
INSERT INTO exams.payment (payment_id, reg_id, amount, paid_at)
VALUES (54079, 57236, 200, '2026-12-02 15:00 Europe/Kyiv');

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

SELECT r.reg_id, r.status, a.attempt_id, a.result
FROM exams.registrations r
LEFT JOIN exams.attempt a ON a.reg_id = r.reg_id
WHERE r.reg_id = 57236;
-- UPDATE 1: attempt 48554 with result 'passed' is created and registration 57236 becomes 'finished'

-- Case 3: Candidate 1 cancels the paid registration more than 2 hours before the exam
-- Steps: run right after Case 2, bring registration 57236 back to 'active', then run cancel.sql
DELETE FROM exams.attempt WHERE attempt_id = 48554;
UPDATE exams.registrations SET status = 'active' WHERE reg_id = 57236;

BEGIN;

SELECT *
FROM exams.registrations
WHERE reg_id = 57236
FOR UPDATE;

SELECT *
FROM exams.time_slot
WHERE slot_id = (SELECT slot_id FROM exams.registrations WHERE reg_id = 57236)
FOR UPDATE;

WITH target AS (
    SELECT r.reg_id, r.slot_id
    FROM exams.registrations r
    JOIN exams.time_slot t ON t.slot_id = r.slot_id
    WHERE r.reg_id = 57236
      AND r.status = 'active'
      AND t.starts_at > now() + interval '2 hour'
), return_payment AS (
    UPDATE exams.payment
    SET amount = -1*amount
    WHERE reg_id IN (SELECT reg_id FROM target)
    RETURNING reg_id, amount
), upd_reg AS (
    UPDATE exams.registrations
    SET status = 'cancelled'
    WHERE reg_id IN (SELECT reg_id FROM target)
    RETURNING slot_id
)
UPDATE exams.time_slot
SET capacity = capacity + 1
WHERE slot_id IN (SELECT slot_id FROM upd_reg);

COMMIT;

SELECT r.reg_id, r.status, p.amount, t.capacity
FROM exams.registrations r
JOIN exams.time_slot t ON t.slot_id = r.slot_id
LEFT JOIN exams.payment p ON p.reg_id = r.reg_id
WHERE r.reg_id = 57236;
-- UPDATE 1: registration 57236 becomes 'cancelled', the payment goes from 200 to -200 (refund)
-- and the capacity of slot 18415 goes back from 0 to 1


-- Business rules in registration

-- Case 4: Candidate 1 tries to register for the fifth time in a month
-- Rule: up to four registration attempts per month, cancelled ones count too
-- Steps: reset, add four cancelled registrations of candidate 1 made in December, then run registration.sql
DELETE FROM exams.attempt WHERE reg_id IN (57236, 57237);
DELETE FROM exams.payment WHERE reg_id IN (57236, 57237);
DELETE FROM exams.registrations WHERE reg_id IN (57236, 57237) OR reg_id BETWEEN 900001 AND 900005;
UPDATE exams.time_slot SET capacity = 1 WHERE slot_id = 18415;

INSERT INTO exams.registrations (reg_id, candidate_id, slot_id, registered_at, status) VALUES
    (900001, 1, 15823, '2026-12-01 10:00 Europe/Kyiv', 'cancelled'),  -- slot on 2026-12-09
    (900002, 1, 28845, '2026-12-02 10:00 Europe/Kyiv', 'cancelled'),  -- slot on 2026-12-11
    (900003, 1, 28614, '2026-12-03 10:00 Europe/Kyiv', 'cancelled'),  -- slot on 2026-12-12
    (900004, 1, 10291, '2026-12-04 10:00 Europe/Kyiv', 'cancelled');  -- slot on 2026-12-15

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

SELECT t.capacity, r.reg_id, r.status
FROM exams.time_slot t
LEFT JOIN exams.registrations r ON r.slot_id = t.slot_id AND r.reg_id = 57236
WHERE t.slot_id = 18415;
-- INSERT 0 0: month_count is 4, so the limit is reached. No registration 57236, the capacity stays 1

-- Case 5: Candidate 1 tries to register less than 10 days after another exam
-- Rule: at least 10 days between the exams of one candidate
-- Steps: reset, add an active registration of candidate 1 for slot 12724 (2026-12-18, 8 days before slot 18415),
-- then run registration.sql
DELETE FROM exams.attempt WHERE reg_id IN (57236, 57237);
DELETE FROM exams.payment WHERE reg_id IN (57236, 57237);
DELETE FROM exams.registrations WHERE reg_id IN (57236, 57237) OR reg_id BETWEEN 900001 AND 900005;
UPDATE exams.time_slot SET capacity = 1 WHERE slot_id = 18415;

INSERT INTO exams.registrations (reg_id, candidate_id, slot_id, registered_at, status) VALUES
    (900005, 1, 12724, '2026-12-03 10:00 Europe/Kyiv', 'active');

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

SELECT t.capacity, r.reg_id, r.status
FROM exams.time_slot t
LEFT JOIN exams.registrations r ON r.slot_id = t.slot_id AND r.reg_id = 57236
WHERE t.slot_id = 18415;
-- INSERT 0 0: too_close finds the active registration on 2026-12-18. No registration 57236, the capacity stays 1


-- Concurrency in registration

-- Case 6: A (candidate 1) and B (candidate 2) try to book the last place in slot 18415 at the same time
-- Steps: reset, then run the code in two separate query tools
DELETE FROM exams.attempt WHERE reg_id IN (57236, 57237);
DELETE FROM exams.payment WHERE reg_id IN (57236, 57237);
DELETE FROM exams.registrations WHERE reg_id IN (57236, 57237) OR reg_id BETWEEN 900001 AND 900005;
UPDATE exams.time_slot SET capacity = 1 WHERE slot_id = 18415;

-- A
SET application_name = 'baza_A';
BEGIN;
SELECT *
FROM exams.time_slot
WHERE slot_id = 18415
FOR UPDATE;
-- B
SET application_name = 'baza_B';
BEGIN;
SELECT *
FROM exams.time_slot
WHERE slot_id = 18415
FOR UPDATE;
-- B waits here for A (observe.sql shows baza_B waiting on a Lock)
-- A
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
-- B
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
    WHERE c.candidate_id = 2
      AND c.age >= k.min_age
), month_count AS (
    SELECT COUNT(*) AS n_reg
    FROM exams.registrations
    WHERE candidate_id = 2
      AND date_trunc('month', registered_at) = date_trunc('month', current_date)
), too_close AS (
    SELECT 1
    FROM exams.registrations r
    JOIN exams.time_slot t ON t.slot_id = r.slot_id
    CROSS JOIN new_slot n
    WHERE r.candidate_id = 2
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
SELECT 57237, 2, slot_id, timestamptz '2026-12-02 12:00:00', 'active'
FROM upd;
COMMIT;
RESET application_name;

SELECT t.capacity, r.reg_id, r.candidate_id, r.status
FROM exams.time_slot t
LEFT JOIN exams.registrations r ON r.slot_id = t.slot_id AND r.reg_id IN (57236, 57237)
WHERE t.slot_id = 18415;
-- A gets INSERT 0 1 and the capacity goes from 1 to 0. B's SELECT ... FOR UPDATE waits until A commits,
-- then B sees capacity 0, new_slot is empty and B gets INSERT 0 0: only registration 57236 exists, no overbooking
