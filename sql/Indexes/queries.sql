--Q1 Вільні місця на іспит
-- Питання: Скільки вільних місць є в конкретному місті по днях для заданого типу і категорії екзамену
-- Один рядок: центр × день, у який є хоча б один слот, що підходить під фільтри
-- Параметри: тип іспиту, категорія, місто, період за київським часом
-- Рішення:
--   - місце займає будь-яка реєстрація, крім cancelled;
--   - місто визначаємо за початком адреси (LIKE 'м. Київ,%'), бо окремої колонки міста немає
WITH free_slot AS(
    SELECT  s.slot_id, 
    s.center_id, 
    s.starts_at, 
    s.capacity, 
    COUNT(r.reg_id) AS occupied, 
    s.capacity - COUNT(r.reg_id) AS free,
    (s.starts_at AT TIME ZONE 'Europe/Kyiv')::date AS slot_date
    FROM exams.time_slot s
    JOIN exams.examination_center c ON s.center_id = c.center_id
    LEFT JOIN exams.registrations r on s.slot_id = r.slot_id AND r.status != 'cancelled'
    WHERE exam_type = 'theory'
    AND category_code = 'B'
    AND starts_at >= timestamptz '2026-12-10 00:00 Europe/Kyiv'
    AND starts_at <  timestamptz '2027-01-01 00:00 Europe/Kyiv'
    AND c.address LIKE 'м. Київ,%'
    GROUP BY s.slot_id, s.center_id, s.starts_at, s.capacity
)SELECT fs.center_id, 
    c.address, fs.slot_date, 
    COUNT(*) AS total_slots, 
    COUNT(CASE WHEN fs.free > 0 THEN 1 END) AS free_slots,
    SUM(fs.free) AS free_places
FROM free_slot fs
JOIN exams.examination_center c ON fs.center_id = c.center_id
GROUP BY fs.center_id, c.address, fs.slot_date
ORDER BY fs.slot_date ASC, fs.center_id ASC;

--Q2 Картка кандидата
-- Питання: Який статус кандидата на конкретну дату у кожній категорії, і чи допущений він до іспиту на конкретну дату
-- Один рядок: кандидат × категорія, в якій у нього є хоча б одна реєстрація
-- Параметри: РНОКПП кандидата, дата перевірки
-- Правила допуску до практики:
--   1) практику ще не склав
--   2) склав теорію або категорія її не вимагає
--   3) медична довідка чинна на дату перевірки
--   4) свідоцтво про практичне навчання з цієї категорії чинне на дату перевірки
--   5) вік не менший за min_age категорії

WITH params AS (
    SELECT DATE '2026-12-15' AS check_date, '3548084650'::varchar AS check_rnokpp
),  
candidate_card AS(
    SELECT c.candidate_id, c.rnokpp, c.full_name, cat.code AS category_code, 
    count(a.attempt_id) FILTER (WHERE s.exam_type = 'theory') AS theory_attempts,
    count(a.attempt_id) FILTER (WHERE s.exam_type = 'practice') AS practice_attempts,
    COALESCE(bool_or(a.result='passed') FILTER (WHERE s.exam_type = 'theory'), FALSE) AS theory_passed,
    COALESCE(bool_or(a.result='passed') FILTER (WHERE s.exam_type = 'practice'), FALSE) AS practice_passed,
    COUNT(*) FILTER (WHERE r.status = 'ignored') AS no_shows,
    cat.theory_required,
    c.age>= cat.min_age AS age_ok,
    EXISTS (
    SELECT 1
    FROM exams.medical_certificate mc
    WHERE mc.candidate_id = c.candidate_id
    AND mc.issued_at   <= p.check_date
    AND mc.valid_until >= p.check_date) AS medical_ok,
    EXISTS (
    SELECT 1
    FROM exams.training_certificate tc
    WHERE tc.candidate_id = c.candidate_id
      AND tc.category_code = cat.code        
      AND tc.kind = 'practice'
        AND tc.issued_at   <= p.check_date
        AND tc.valid_until >= p.check_date) AS training_ok
FROM params p
JOIN exams.candidates c ON c.rnokpp = p.check_rnokpp
JOIN exams.registrations r ON c.candidate_id = r.candidate_id
JOIN exams.time_slot s ON r.slot_id = s.slot_id
LEFT JOIN exams.attempt a ON a.reg_id = r.reg_id 
JOIN exams.category cat ON s.category_code = cat.code
WHERE c.rnokpp = p.check_rnokpp
GROUP BY c.candidate_id, cat.code, p.check_date) 
SELECT cc.*,
    CASE 
        WHEN cc.practice_passed THEN 'licensed'
        WHEN (cc.theory_passed = FALSE AND cc.theory_required) THEN 'theory_not_passed'
        WHEN NOT (medical_ok AND training_ok AND age_ok) THEN 'not_eligible'
        ELSE 'eligible'
        END AS status
FROM candidate_card cc
ORDER BY cc.category_code ASC;

--Q3 Статистика центрів
-- Питання: яка частка складених іспитів, скільки в середньому помилок і яка частка неявок у центрах за категорією й місяцем
-- Один рядок: центр × категорія × місяць для заданого типу іспиту
-- Параметри: період часу, тип іспиту 
-- Рішення:
--   - враховуємо тільки іспити, що відбулися або мали відбутися (finished, ignored);
--   - no_show_rate = неявки / заплановані іспити;
--   - якщо спроб не було, pass_rate = NULL    
WITH params AS (
    SELECT 
    timestamptz '2025-01-01 00:00 Europe/Kyiv' AS start_date, 
    timestamptz '2027-01-01 00:00 Europe/Kyiv' AS end_date,
    'theory' AS exam_type
), analysis AS(
    SELECT s.center_id, s.category_code, p.exam_type, 
    date_trunc('month', s.starts_at AT TIME ZONE 'Europe/Kyiv')::date AS month,
    COUNT(r.reg_id) AS scheduled,
    COUNT(a.attempt_id) AS attempts,
    COUNT(a.result) FILTER (WHERE a.result = 'passed') AS passed,
    AVG(a.errors_count) AS avg_errors,
    COUNT(r.status) FILTER (WHERE r.status = 'ignored') AS no_shows
FROM params p
JOIN exams.time_slot s ON s.starts_at >= p.start_date AND s.starts_at < p.end_date AND s.exam_type = p.exam_type
JOIN exams.registrations r ON s.slot_id = r.slot_id AND r.status IN ('finished', 'ignored')
LEFT JOIN exams.attempt a ON a.reg_id = r.reg_id
GROUP BY s.center_id, s.category_code, p.exam_type, month
)SELECT an.*,
      ROUND(an.passed::numeric   / NULLIF(an.attempts, 0), 2)  AS pass_rate,
      ROUND(an.no_shows::numeric / NULLIF(an.scheduled, 0), 2) AS no_show_rate
from analysis an
ORDER BY an.center_id, an.category_code, an.month;