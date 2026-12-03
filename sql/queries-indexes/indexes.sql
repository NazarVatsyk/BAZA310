-- Q1: Revenue & payment speed by (category_code, exam_type) over a paid_at date range
CREATE INDEX payment_paid_at
    ON exams.payment (paid_at)
    WHERE paid_at IS NOT NULL;

-- Q2: Center x Day errors & failure-rate ranking over a time_slot.starts_at date range
CREATE INDEX lot_starts_at
    ON exams.time_slot (starts_at);

CREATE INDEX idx_registrations_slot_id
    ON exams.registrations (slot_id);

-- Q3: Unpaid currently active registrations (anti-join)
CREATE INDEX registrations_active_slot
    ON exams.registrations (slot_id, candidate_id)
    WHERE status = 'active';

CREATE INDEX payment_reg_id_paid
    ON exams.payment (reg_id)
    WHERE paid_at IS NOT NULL;
