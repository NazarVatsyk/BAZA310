-- Case 1: book, candidate 900001, success
-- Setup SQL: reset only
-- Expected result: candidate 900001 is registered and paid, CTE returns 1 row (amount 250)
-- Operation file / candidate ID / A-B steps: book.sql / 900001 / session A: BEGIN..COMMIT
-- Assertion SQL:
SELECT e.candidate_id, COUNT(r.reg_id) AS actual, e.expected,
       (COUNT(r.reg_id) = e.expected) AS pass
FROM (VALUES (900001,1),(900002,0)) AS e(candidate_id, expected)
LEFT JOIN exams.registrations r ON r.candidate_id = e.candidate_id AND r.slot_id = 900001
GROUP BY e.candidate_id, e.expected
ORDER BY e.candidate_id;

SELECT COUNT(p.payment_id) AS actual, 1 AS expected,
       (COUNT(p.payment_id) = 1) AS pass
FROM exams.registrations r
JOIN exams.payment p ON p.reg_id = r.reg_id
WHERE r.slot_id = 900001;

-- Case 2: book, repeat of an already registered candidate
-- Setup SQL: no reset, run after Case 1
-- Expected result: rejected, CTE returns 0 rows, still 1 registration and 1 payment
-- Operation file / candidate ID / A-B steps: book.sql / 900001 / session A: BEGIN..COMMIT
-- Assertion SQL:
SELECT e.candidate_id, COUNT(r.reg_id) AS actual, e.expected,
       (COUNT(r.reg_id) = e.expected) AS pass
FROM (VALUES (900001,1),(900002,0)) AS e(candidate_id, expected)
LEFT JOIN exams.registrations r ON r.candidate_id = e.candidate_id AND r.slot_id = 900001
GROUP BY e.candidate_id, e.expected
ORDER BY e.candidate_id;

SELECT COUNT(p.payment_id) AS actual, 1 AS expected,
       (COUNT(p.payment_id) = 1) AS pass
FROM exams.registrations r
JOIN exams.payment p ON p.reg_id = r.reg_id
WHERE r.slot_id = 900001;

-- Case 3: book, no free places
-- Setup SQL: no reset, run after Case 1
-- Expected result: slot 900001 has capacity 1 and it is taken, so candidate 900002 is rejected, CTE returns 0 rows
-- Operation file / candidate ID / A-B steps: book.sql / 900002 / session A: BEGIN..COMMIT
-- Assertion SQL:
SELECT e.candidate_id, COUNT(r.reg_id) AS actual, e.expected,
       (COUNT(r.reg_id) = e.expected) AS pass
FROM (VALUES (900001,1),(900002,0)) AS e(candidate_id, expected)
LEFT JOIN exams.registrations r ON r.candidate_id = e.candidate_id AND r.slot_id = 900001
GROUP BY e.candidate_id, e.expected
ORDER BY e.candidate_id;

SELECT COUNT(p.payment_id) AS actual, 1 AS expected,
       (COUNT(p.payment_id) = 1) AS pass
FROM exams.registrations r
JOIN exams.payment p ON p.reg_id = r.reg_id
WHERE r.slot_id = 900001;

-- Case 4: concurrent book, candidates 900001 and 900002 compete for the last place
-- Setup SQL: reset only
-- Expected result: exactly one wins. 900001 is registered and paid, 900002 is rejected after the wait (CTE returns 0 rows)
-- Operation file / candidate ID / A-B steps:
--   0. A: SET application_name = 'baza_A';   B: SET application_name = 'baza_B';
--   1. A: BEGIN; book.sql for 900001 up to and including the CTE, no COMMIT
--   2. B: BEGIN; then only the SELECT ... FOR UPDATE of book.sql for 900002 -> waits. Do NOT run the CTE yet.
--   3. O: run observe.sql -> B has wait_event_type = Lock, blocker_pids = A's pid. Take a screenshot.
--   4. A: COMMIT;
--   5. The waiting SELECT of B finishes. Now run the rest of book.sql for 900002. B: COMMIT;
-- Assertion SQL:
SELECT e.candidate_id, COUNT(r.reg_id) AS actual, e.expected,
       (COUNT(r.reg_id) = e.expected) AS pass
FROM (VALUES (900001,1),(900002,0)) AS e(candidate_id, expected)
LEFT JOIN exams.registrations r ON r.candidate_id = e.candidate_id AND r.slot_id = 900001
GROUP BY e.candidate_id, e.expected
ORDER BY e.candidate_id;

SELECT COUNT(p.payment_id) AS actual, 1 AS expected,
       (COUNT(p.payment_id) = 1) AS pass
FROM exams.registrations r
JOIN exams.payment p ON p.reg_id = r.reg_id
WHERE r.slot_id = 900001;

-- Case 5: rollback after book
-- Setup SQL: reset only
-- Expected result: inside the transaction 1 registration and 1 payment. After ROLLBACK both are gone.
-- Operation file / candidate ID / A-B steps (all in A):
--   1. book.sql / 900001 without the last COMMIT line
--   2. assertion 1 (inside the transaction, before ROLLBACK)
--   3. ROLLBACK;
--   4. assertion 2
-- Assertion SQL 1 (inside the transaction, before ROLLBACK):
SELECT e.candidate_id, COUNT(r.reg_id) AS actual, e.expected,
       (COUNT(r.reg_id) = e.expected) AS pass
FROM (VALUES (900001,1),(900002,0)) AS e(candidate_id, expected)
LEFT JOIN exams.registrations r ON r.candidate_id = e.candidate_id AND r.slot_id = 900001
GROUP BY e.candidate_id, e.expected
ORDER BY e.candidate_id;

SELECT COUNT(p.payment_id) AS actual, 1 AS expected,
       (COUNT(p.payment_id) = 1) AS pass
FROM exams.registrations r
JOIN exams.payment p ON p.reg_id = r.reg_id
WHERE r.slot_id = 900001;

-- Assertion SQL 2 (after ROLLBACK):
SELECT e.candidate_id, COUNT(r.reg_id) AS actual, e.expected,
       (COUNT(r.reg_id) = e.expected) AS pass
FROM (VALUES (900001,0),(900002,0)) AS e(candidate_id, expected)
LEFT JOIN exams.registrations r ON r.candidate_id = e.candidate_id AND r.slot_id = 900001
GROUP BY e.candidate_id, e.expected
ORDER BY e.candidate_id;

SELECT COUNT(p.payment_id) AS actual, 0 AS expected,
       (COUNT(p.payment_id) = 0) AS pass
FROM exams.registrations r
JOIN exams.payment p ON p.reg_id = r.reg_id
WHERE r.slot_id = 900001;

-- Case 6: error inside a transaction, ROLLBACK and retry
-- Setup SQL: reset only
-- Expected result: the injected statement violates constraint capacity_nonnegative (SQLSTATE 23514).
--   After ROLLBACK there is no registration and no payment. The retry succeeds.
-- Operation file / candidate ID / A-B steps (all in A):
--   1. BEGIN; book.sql for 900001 up to and including the CTE, no COMMIT
--   2. UPDATE exams.time_slot SET capacity = -1 WHERE slot_id = 900001;   -- injected test statement
--   3. ROLLBACK;
--   4. assertion 1
--   5. book.sql / 900001 again in a new transaction (BEGIN..COMMIT)
--   6. assertion 2
-- Assertion SQL 1 (after ROLLBACK):
SELECT e.candidate_id, COUNT(r.reg_id) AS actual, e.expected,
       (COUNT(r.reg_id) = e.expected) AS pass
FROM (VALUES (900001,0),(900002,0)) AS e(candidate_id, expected)
LEFT JOIN exams.registrations r ON r.candidate_id = e.candidate_id AND r.slot_id = 900001
GROUP BY e.candidate_id, e.expected
ORDER BY e.candidate_id;

SELECT COUNT(p.payment_id) AS actual, 0 AS expected,
       (COUNT(p.payment_id) = 0) AS pass
FROM exams.registrations r
JOIN exams.payment p ON p.reg_id = r.reg_id
WHERE r.slot_id = 900001;

-- Assertion SQL 2 (after the retry):
SELECT e.candidate_id, COUNT(r.reg_id) AS actual, e.expected,
       (COUNT(r.reg_id) = e.expected) AS pass
FROM (VALUES (900001,1),(900002,0)) AS e(candidate_id, expected)
LEFT JOIN exams.registrations r ON r.candidate_id = e.candidate_id AND r.slot_id = 900001
GROUP BY e.candidate_id, e.expected
ORDER BY e.candidate_id;

SELECT COUNT(p.payment_id) AS actual, 1 AS expected,
       (COUNT(p.payment_id) = 1) AS pass
FROM exams.registrations r
JOIN exams.payment p ON p.reg_id = r.reg_id
WHERE r.slot_id = 900001;