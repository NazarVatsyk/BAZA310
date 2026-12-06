-- Tests for sql/transactions: registration.sql, cancel.sql, attempt.sql
-- Run every case in order, in a console connected to driving_exams (Tx: Auto).
-- For each case: 1) run the Setup SQL, 2) run the operation file, 3) run the Assertion SQL (pass must be true).
-- Operation files contain BEGIN..COMMIT; select the whole file and execute it at once.

-- Case 1: registration, success
-- Expected result: candidate 1 is registered in slot 18415, capacity 1 -> 0
-- Operation file / candidate ID / A-B steps: registration.sql / candidate 1 / session A: BEGIN..COMMIT
-- Setup SQL:
DELETE FROM exams.attempt WHERE attempt_id = 48554;
DELETE FROM exams.payment WHERE payment_id = 54079;
DELETE FROM exams.registrations WHERE reg_id IN (57236, 57237) OR reg_id BETWEEN 800001 AND 800006;
UPDATE exams.time_slot SET capacity = 1 WHERE slot_id = 18415;
UPDATE exams.candidates SET age = 33 WHERE candidate_id = 1;
-- Assertion SQL:
SELECT COUNT(*) AS actual, 1 AS expected, (COUNT(*) = 1) AS pass FROM exams.registrations WHERE reg_id = 57236;
SELECT capacity AS actual, 0 AS expected, (capacity = 0) AS pass FROM exams.time_slot WHERE slot_id = 18415;

-- Case 2: registration, another registration within 10 days
-- Expected result: rejected by the 10-day rule: no registration 57236, capacity stays 1
-- Operation file / candidate ID / A-B steps: registration.sql / candidate 1 / session A: BEGIN..COMMIT
-- Setup SQL:
DELETE FROM exams.attempt WHERE attempt_id = 48554;
DELETE FROM exams.payment WHERE payment_id = 54079;
DELETE FROM exams.registrations WHERE reg_id IN (57236, 57237) OR reg_id BETWEEN 800001 AND 800006;
UPDATE exams.time_slot SET capacity = 1 WHERE slot_id = 18415;
UPDATE exams.candidates SET age = 33 WHERE candidate_id = 1;
INSERT INTO exams.registrations VALUES (800001, 1, 85, timestamptz '2026-12-02 12:00:00', 'active');
-- Assertion SQL:
SELECT COUNT(*) AS actual, 0 AS expected, (COUNT(*) = 0) AS pass FROM exams.registrations WHERE reg_id = 57236;
SELECT capacity AS actual, 1 AS expected, (capacity = 1) AS pass FROM exams.time_slot WHERE slot_id = 18415;

-- Case 3: cancel, success
-- Expected result: registration and payment are deleted, capacity 0 -> 1
-- Operation file / candidate ID / A-B steps: cancel.sql / registration 57236 / session A: BEGIN..COMMIT
-- Setup SQL:
DELETE FROM exams.attempt WHERE attempt_id = 48554;
DELETE FROM exams.payment WHERE payment_id = 54079;
DELETE FROM exams.registrations WHERE reg_id IN (57236, 57237) OR reg_id BETWEEN 800001 AND 800006;
UPDATE exams.time_slot SET capacity = 1 WHERE slot_id = 18415;
UPDATE exams.candidates SET age = 33 WHERE candidate_id = 1;
INSERT INTO exams.registrations VALUES (57236, 1, 18415, timestamptz '2026-12-02 12:00:00', 'active');
UPDATE exams.time_slot SET capacity = 0 WHERE slot_id = 18415;
INSERT INTO exams.payment VALUES (54079, 57236, 500, timestamptz '2026-12-02 12:30:00');
-- Assertion SQL:
SELECT COUNT(*) AS actual, 0 AS expected, (COUNT(*) = 0) AS pass FROM exams.registrations WHERE reg_id = 57236;
SELECT COUNT(*) AS actual, 0 AS expected, (COUNT(*) = 0) AS pass FROM exams.payment WHERE reg_id = 57236;
SELECT capacity AS actual, 1 AS expected, (capacity = 1) AS pass FROM exams.time_slot WHERE slot_id = 18415;

-- Case 4: attempt, success
-- Expected result: 1 attempt is created, status becomes finished
-- Operation file / candidate ID / A-B steps: attempt.sql / registration 57236 / session A: BEGIN..COMMIT
-- Setup SQL:
DELETE FROM exams.attempt WHERE attempt_id = 48554;
DELETE FROM exams.payment WHERE payment_id = 54079;
DELETE FROM exams.registrations WHERE reg_id IN (57236, 57237) OR reg_id BETWEEN 800001 AND 800006;
UPDATE exams.time_slot SET capacity = 1 WHERE slot_id = 18415;
UPDATE exams.candidates SET age = 33 WHERE candidate_id = 1;
INSERT INTO exams.registrations VALUES (57236, 1, 18415, timestamptz '2026-12-02 12:00:00', 'active');
UPDATE exams.time_slot SET capacity = 0 WHERE slot_id = 18415;
INSERT INTO exams.payment VALUES (54079, 57236, 500, timestamptz '2026-12-02 12:30:00');
-- Assertion SQL:
SELECT COUNT(*) AS actual, 1 AS expected, (COUNT(*) = 1) AS pass FROM exams.attempt WHERE reg_id = 57236;
SELECT status AS actual, 'finished' AS expected, (status = 'finished') AS pass FROM exams.registrations WHERE reg_id = 57236;

-- Case 5: registration, error inside the transaction and ROLLBACK
-- Expected result: the INSERT fails (duplicate key reg_id 57236) after capacity was decreased; after ROLLBACK capacity is 1 again and candidate 1 has no registration
-- Operation file / candidate ID / A-B steps: registration.sql / candidate 1 / session A: BEGIN..error..ROLLBACK
-- Setup SQL:
DELETE FROM exams.attempt WHERE attempt_id = 48554;
DELETE FROM exams.payment WHERE payment_id = 54079;
DELETE FROM exams.registrations WHERE reg_id IN (57236, 57237) OR reg_id BETWEEN 800001 AND 800006;
UPDATE exams.time_slot SET capacity = 1 WHERE slot_id = 18415;
UPDATE exams.candidates SET age = 33 WHERE candidate_id = 1;
INSERT INTO exams.registrations VALUES (57236, 2, 1, timestamptz '2026-12-02 12:00:00', 'cancelled');
-- Assertion SQL:
SELECT capacity AS actual, 1 AS expected, (capacity = 1) AS pass FROM exams.time_slot WHERE slot_id = 18415;
SELECT COUNT(*) AS actual, 0 AS expected, (COUNT(*) = 0) AS pass FROM exams.registrations WHERE reg_id = 57236 AND candidate_id = 1;

-- Case 6: registration, concurrent booking of the last place (candidate 1 and candidate 2)
-- Setup SQL:
DELETE FROM exams.registrations WHERE reg_id IN (57236, 57237);
UPDATE exams.time_slot SET capacity = 1 WHERE slot_id = 18415;
-- Expected result: exactly one candidate is registered (candidate 1, who locked the slot first); candidate 2 waits, then changes 0 rows
-- Operation file / candidate ID / A-B steps:
--   Session B uses a copy of registration.sql where "candidate_id = 1" is "candidate_id = 2" and "57236, 1," is "57237, 2,".
--   0. A: SET application_name = 'baza_A';   B: SET application_name = 'baza_B';
--   1. A: run registration.sql up to and including the CTE (INSERT), without COMMIT
--   2. B: run BEGIN; and the SELECT ... FOR UPDATE of the copy -> B waits. Do NOT run the CTE yet.
--   3. O: run observe.sql -> B has wait_event_type = Lock, A has state = idle in transaction
--   4. A: COMMIT;
--   5. The SELECT of B finishes. Run the rest of the copy in B (the CTE changes 0 rows), then COMMIT;
-- Assertion SQL:
SELECT COUNT(*) AS actual, 1 AS expected, (COUNT(*) = 1) AS pass
FROM exams.registrations WHERE reg_id IN (57236, 57237);

SELECT capacity AS actual, 0 AS expected, (capacity = 0) AS pass
FROM exams.time_slot WHERE slot_id = 18415;

-- Cleanup after the tests
DELETE FROM exams.attempt WHERE attempt_id = 48554;
DELETE FROM exams.payment WHERE payment_id = 54079;
DELETE FROM exams.registrations WHERE reg_id IN (57236, 57237) OR reg_id BETWEEN 800001 AND 800006;
UPDATE exams.time_slot SET capacity = 1 WHERE slot_id = 18415;
UPDATE exams.candidates SET age = 33 WHERE candidate_id = 1;

