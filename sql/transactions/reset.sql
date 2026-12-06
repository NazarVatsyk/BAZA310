-- reset.sql: test data for the transaction cases (safe to repeat)

BEGIN;

CREATE SEQUENCE IF NOT EXISTS exams.reg_id_seq;
CREATE SEQUENCE IF NOT EXISTS exams.payment_id_seq;

DELETE FROM exams.payment
WHERE reg_id IN (SELECT reg_id FROM exams.registrations WHERE slot_id = 900001);
DELETE FROM exams.registrations WHERE slot_id = 900001;

SELECT setval('exams.reg_id_seq', (SELECT COALESCE(MAX(reg_id), 0) + 1 FROM exams.registrations), false);
SELECT setval('exams.payment_id_seq', (SELECT COALESCE(MAX(payment_id), 0) + 1 FROM exams.payment), false);

INSERT INTO exams.time_slot (slot_id, exam_type, category_code, center_id, starts_at, duration, capacity)
VALUES (900001, 'theory', 'B', 1, timestamptz '2027-01-15 10:00 Europe/Kyiv', 30, 1)
ON CONFLICT (slot_id) DO NOTHING;

INSERT INTO exams.candidates (candidate_id, rnokpp, full_name, age, phone)
VALUES (900001, '9000000001', 'Test Candidate One', 20, '+380000000001'),
       (900002, '9000000002', 'Test Candidate Two', 22, '+380000000002')
ON CONFLICT (candidate_id) DO NOTHING;

COMMIT;