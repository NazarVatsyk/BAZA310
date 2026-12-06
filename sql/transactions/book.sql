-- book.sql, candidate 900001, slot 900001 (change the candidate ID for another booking)
-- Isolation: Read Committed + row lock on the time slot.

BEGIN;

SELECT slot_id, capacity, starts_at FROM exams.time_slot WHERE slot_id = 900001 FOR UPDATE;

WITH accepted AS (
    INSERT INTO exams.registrations (reg_id, candidate_id, slot_id, registered_at, status)
    SELECT nextval('exams.reg_id_seq'), 900001, slot_id, timestamptz '2026-12-05 12:00 Europe/Kyiv', 'active'
    FROM exams.time_slot
    WHERE slot_id = 900001
      AND starts_at > timestamptz '2026-12-05 12:00 Europe/Kyiv'
      AND (SELECT COUNT(*) FROM exams.registrations
           WHERE slot_id = 900001 AND status <> 'cancelled') < capacity
      AND (SELECT COUNT(*) FROM exams.registrations
           WHERE slot_id = 900001 AND candidate_id = 900001 AND status <> 'cancelled') = 0
    RETURNING reg_id, registered_at
),
paid AS (
    INSERT INTO exams.payment (payment_id, reg_id, amount, paid_at)
    SELECT nextval('exams.payment_id_seq'), reg_id, 250, registered_at
    FROM accepted
    RETURNING payment_id, reg_id, amount
)
SELECT reg_id, payment_id, amount FROM paid;

SELECT r.reg_id, r.candidate_id, r.status, p.payment_id, p.amount
FROM exams.registrations r
LEFT JOIN exams.payment p ON p.reg_id = r.reg_id
WHERE r.slot_id = 900001;

COMMIT;