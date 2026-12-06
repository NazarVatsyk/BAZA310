DROP SCHEMA IF EXISTS exams CASCADE;
CREATE SCHEMA exams;
CREATE TABLE exams.category (
    code varchar PRIMARY KEY,
    min_age smallint,
    theory_required boolean
);
CREATE TABLE exams.examination_center(
    center_id integer PRIMARY KEY,
    address varchar NOT NULL
);
CREATE TABLE exams.candidates(
    candidate_id integer PRIMARY KEY,
    rnokpp varchar(10)
        CONSTRAINT unique_rnokpp UNIQUE,
    full_name varchar,
    age integer NOT NULL
        CONSTRAINT at_least_16_years CHECK(age>=16),
    phone varchar NOT NULL,
    email varchar
);

CREATE TABLE exams.medical_certificate(
    medical_certificate_id integer PRIMARY KEY,
    candidate_id integer
        CONSTRAINT candidate_id_fk REFERENCES exams.candidates (candidate_id),
    issued_at date
        CONSTRAINT issued_in_past CHECK(issued_at<=current_date),
    valid_until date
        CONSTRAINT valid_for CHECK (issued_at < valid_until)
);

CREATE TABLE exams.training_certificate(
    training_certificate_id integer PRIMARY KEY,
    candidate_id integer
        CONSTRAINT candidate_id_fk REFERENCES exams.candidates (candidate_id),
    category_code varchar
        CONSTRAINT code_fk REFERENCES exams.category (code),
    kind varchar NOT NULL
        CONSTRAINT theory_or_practice CHECK(kind IN ('theory', 'practice')),
    issued_at date NOT NULL
        CONSTRAINT issued_in_past CHECK(issued_at<=current_date),
    valid_until date
        CONSTRAINT valid_for CHECK (issued_at < valid_until)
);

CREATE TABLE exams.time_slot(
    slot_id integer PRIMARY KEY,
    exam_type varchar NOT NULL
        CONSTRAINT theory_or_practice CHECK(exam_type IN ('theory', 'practice')),
    category_code varchar NOT NULL
        CONSTRAINT code_fk REFERENCES exams.category (code),
    center_id integer NOT NULL
        CONSTRAINT center_id_fk REFERENCES exams.examination_center(center_id),
    starts_at timestamptz NOT NULL,
    duration integer
        CONSTRAINT exam_duration CHECK(duration IN (30,60)),
    capacity integer
        CONSTRAINT capacity_nonnegative CHECK(capacity>=0),
    CONSTRAINT slot_category_uq UNIQUE (slot_id, category_code)
);

CREATE TABLE exams.registrations(
    reg_id integer PRIMARY KEY,
    candidate_id integer NOT NULL
        CONSTRAINT candidate_id_fk REFERENCES exams.candidates (candidate_id),
    slot_id integer NOT NULL
        CONSTRAINT slot_id_fk REFERENCES exams.time_slot (slot_id),
    registered_at timestamptz NOT NULL
        CONSTRAINT feasible CHECK (
            (registered_at AT TIME ZONE 'Europe/Kyiv')::time
            BETWEEN '06:00' AND '22:00'),
    status varchar
        CONSTRAINT canonical CHECK(status IN ('active','finished','cancelled','ignored'))
);

CREATE TABLE exams.examiners(
    examiner_id integer PRIMARY KEY,
    full_name varchar NOT NULL,
    center_id integer NOT NULL
        CONSTRAINT center_id_fk REFERENCES exams.examination_center(center_id)
);

CREATE TABLE exams.examiner_category(
    examiner_id integer
        CONSTRAINT examiner_id_fk REFERENCES exams.examiners(examiner_id),
    category_code varchar
        CONSTRAINT category_id_fk REFERENCES exams.category (code),
    PRIMARY KEY (examiner_id, category_code)
);

CREATE TABLE exams.payment(
    payment_id integer PRIMARY KEY,
    reg_id integer NOT NULL
        CONSTRAINT reg_id_fk REFERENCES exams.registrations(reg_id),
    amount numeric NOT NULL
        CONSTRAINT amount_nonnegative CHECK(amount>0),
    paid_at timestamptz
);

CREATE TABLE exams.attempt(
    attempt_id integer PRIMARY KEY,
    reg_id integer UNIQUE NOT NULL
        CONSTRAINT reg_id_fk REFERENCES exams.registrations(reg_id),
    examiner_id integer
        CONSTRAINT examiner_id_fk REFERENCES exams.examiners(examiner_id),
    result varchar
        CONSTRAINT valid_form CHECK(result IN ('passed', 'failed', 'interrupted')),
    errors_count smallint
);

CREATE TABLE exams.examiner_availability(
    slot_id integer
        CONSTRAINT slot_id_fk REFERENCES exams.time_slot (slot_id),
    examiner_id integer
        CONSTRAINT examiner_id_fk REFERENCES exams.examiners (examiner_id),
    category_code varchar NOT NULL,
    PRIMARY KEY (slot_id, examiner_id),
    CONSTRAINT avail_slot_cat_fk FOREIGN KEY (slot_id, category_code)
        REFERENCES exams.time_slot (slot_id, category_code),
    CONSTRAINT avail_examiner_cat_fk FOREIGN KEY (examiner_id, category_code)
        REFERENCES exams.examiner_category (examiner_id, category_code)

);
