SET timezone = 'UTC';
ANALYZE;

\echo '=== Indexes'
SELECT indexrelname, pg_relation_size(indexrelid) AS bytes
FROM pg_stat_user_indexes
WHERE schemaname = 'exams'
ORDER BY indexrelname;

\echo '=== Q1'
EXPLAIN (ANALYZE, BUFFERS)
WITH params AS (
    SELECT
        timestamptz '2026-08-01 00:00 Europe/Kyiv' AS start_date,
        timestamptz '2026-12-01 00:00 Europe/Kyiv' AS end_date
)
SELECT
    s.category_code,
    s.exam_type,
    COUNT(p.payment_id) AS payments_count,
    SUM(p.amount) AS total_revenue,
    DENSE_RANK() OVER (ORDER BY SUM(p.amount) DESC) AS revenue_rank,
    ROUND(
        AVG(EXTRACT(EPOCH FROM (p.paid_at - r.registered_at)) / 3600.0),
        2
    ) AS avg_hours_to_pay
FROM params prm
JOIN exams.payment p
    ON p.paid_at IS NOT NULL
   AND p.paid_at >= prm.start_date
   AND p.paid_at < prm.end_date
JOIN exams.registrations r
    ON r.reg_id = p.reg_id
JOIN exams.time_slot s
    ON s.slot_id = r.slot_id
GROUP BY s.category_code, s.exam_type
ORDER BY total_revenue DESC, s.category_code ASC, s.exam_type ASC;

\echo '=== Q2'
EXPLAIN (ANALYZE, BUFFERS)
WITH params AS (
    SELECT
        timestamptz '2026-09-01 00:00 Europe/Kyiv' AS start_date,
        timestamptz '2026-12-01 00:00 Europe/Kyiv' AS end_date
)
SELECT
    c.center_id,
    c.address,
    (s.starts_at AT TIME ZONE 'Europe/Kyiv')::date AS exam_day,
    COUNT(a.attempt_id) AS attempts_count,
    COUNT(*) FILTER (WHERE a.result = 'failed') AS failed_attempts,
    ROUND(
        COUNT(*) FILTER (WHERE a.result = 'failed')::numeric
        / NULLIF(COUNT(a.attempt_id), 0),
        2
    ) AS fail_rate,
    COALESCE(SUM(a.errors_count), 0) AS total_errors,
    ROUND(AVG(a.errors_count), 2) AS avg_errors,
    DENSE_RANK() OVER (
        PARTITION BY c.center_id
        ORDER BY
            COALESCE(SUM(a.errors_count), 0) DESC,
            COUNT(*) FILTER (WHERE a.result = 'failed')::numeric
            / NULLIF(COUNT(a.attempt_id), 0) DESC
    ) AS error_rank
FROM params prm
JOIN exams.time_slot s
    ON s.starts_at >= prm.start_date
   AND s.starts_at < prm.end_date
JOIN exams.examination_center c
    ON c.center_id = s.center_id
JOIN exams.registrations r
    ON r.slot_id = s.slot_id
JOIN exams.attempt a
    ON a.reg_id = r.reg_id
GROUP BY
    c.center_id,
    (s.starts_at AT TIME ZONE 'Europe/Kyiv')::date
ORDER BY c.center_id ASC, error_rank ASC, exam_day ASC;

\echo '=== Q3'
EXPLAIN (ANALYZE, BUFFERS)
SELECT
    r.reg_id,
    cand.candidate_id,
    cand.full_name,
    cand.phone,
    ec.center_id,
    ec.address,
    s.category_code,
    s.exam_type,
    r.registered_at AT TIME ZONE 'Europe/Kyiv' AS registered_kyiv,
    s.starts_at AT TIME ZONE 'Europe/Kyiv' AS slot_starts_kyiv
FROM exams.registrations r
JOIN exams.candidates cand
    ON cand.candidate_id = r.candidate_id
JOIN exams.time_slot s
    ON s.slot_id = r.slot_id
JOIN exams.examination_center ec
    ON ec.center_id = s.center_id
LEFT JOIN exams.payment p
    ON p.reg_id = r.reg_id
   AND p.paid_at IS NOT NULL
WHERE r.status = 'active'
  AND p.payment_id IS NULL
ORDER BY s.starts_at ASC, r.registered_at ASC;


