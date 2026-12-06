DROP INDEX IF EXISTS exams.payment_paid_at;
DROP INDEX IF EXISTS exams.lot_starts_at;
DROP INDEX IF EXISTS exams.idx_registrations_slot_id;
DROP INDEX IF EXISTS exams.registrations_active_slot;
DROP INDEX IF EXISTS exams.payment_reg_id_paid;

-- I5: Q4, payments in a paid_at date range
CREATE INDEX payment_paid_at
    ON exams.payment (paid_at)
    WHERE paid_at IS NOT NULL;

-- I6: Q5, slots in a starts_at date range
CREATE INDEX lot_starts_at
    ON exams.time_slot (starts_at);

-- I7: Q5, registrations of a slot
CREATE INDEX idx_registrations_slot_id
    ON exams.registrations (slot_id);

-- I8: Q6, active registrations
CREATE INDEX registrations_active_slot
    ON exams.registrations (slot_id, candidate_id)
    WHERE status = 'active';

-- I9: Q6, paid payments of a registration
CREATE INDEX payment_reg_id_paid
    ON exams.payment (reg_id)
    WHERE paid_at IS NOT NULL;
