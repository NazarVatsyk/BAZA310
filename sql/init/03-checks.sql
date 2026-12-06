-- 1. CHECK at_least_16_years (exams.candidates.age >= 16)
BEGIN;
INSERT INTO exams.candidates (candidate_id, rnokpp, full_name, age, phone)
VALUES (999001, '0000000001', 'Тестовий Неповнолітній', 15, '+380000000001');
ROLLBACK;


-- 2. UNIQUE unique_rnokpp (exams.candidates.rnokpp)
BEGIN;
INSERT INTO exams.candidates (candidate_id, rnokpp, full_name, age, phone)
VALUES (999002, '3910777358', 'Тестовий Дублікат', 25, '+380000000002');
ROLLBACK;


-- 3. Composite FOREIGN KEY avail_examiner_cat_fk: examiner himself doesn't have the category
BEGIN;
INSERT INTO exams.examiner_availability (slot_id, examiner_id, category_code)
VALUES (21, 1, 'C');
ROLLBACK;
