BEGIN;

CREATE SEQUENCE IF NOT EXISTS exams.reg_id_seq START 900001;
CREATE SEQUENCE IF NOT EXISTS exams.payment_id_seq START 900001;

DELETE FROM exams.payment
WHERE reg_id IN (SELECT reg_id FROM exams.registrations WHERE slot_id = 900001);

DELETE FROM exams.registrations WHERE slot_id = 900001;
DELETE FROM exams.time_slot WHERE slot_id = 900001;
DELETE FROM exams.candidates WHERE candidate_id IN (900001, 900002);

INSERT INTO exams.time_slot (slot_id, exam_type, category_code, center_id, starts_at, duration, capacity)
VALUES (900001, 'theory', 'B', 1, timestamptz '2027-01-15 10:00 Europe/Kyiv', 30, 1);

INSERT INTO exams.candidates (candidate_id, rnokpp, full_name, age, phone)
VALUES (900001, '9000000001', 'Test Candidate One', 20, '+380000000001'),
       (900002, '9000000002', 'Test Candidate Two', 22, '+380000000002');

COMMIT;