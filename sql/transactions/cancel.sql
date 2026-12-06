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