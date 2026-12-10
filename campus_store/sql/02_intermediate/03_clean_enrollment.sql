-- SESSION 1, task 5: Clean the enrollment extracts
\set ON_ERROR_STOP on

CREATE OR REPLACE VIEW int.int_enroll_students_clean AS
SELECT DISTINCT
    UPPER(TRIM(student_id)) AS student_id,
    TRIM(full_name)         AS full_name,
    NULLIF(UPPER(TRIM(COALESCE(program_code, ''))), '') AS program_code,
    CASE UPPER(REGEXP_REPLACE(TRIM(COALESCE(college, '')), '\s+', ' ', 'g'))
        WHEN 'CCS' THEN 'CCS'
        WHEN 'COLLEGE OF COMPUTER STUDIES' THEN 'CCS'
        WHEN 'COLL. OF COMPUTER STUDIES' THEN 'CCS'
        WHEN 'COE' THEN 'CoE'
        WHEN 'COLLEGE OF ENGINEERING' THEN 'CoE'
        WHEN 'COLL. OF ENGINEERING' THEN 'CoE'
        WHEN 'CBA' THEN 'CBA'
        WHEN 'COLLEGE OF BUSINESS ADMINISTRATION' THEN 'CBA'
        WHEN 'COLLEGE OF BUSINESS ADMIN.' THEN 'CBA'
        WHEN 'COLL. OF BUSINESS ADMINISTRATION' THEN 'CBA'
        WHEN 'CAL' THEN 'CAL'
        WHEN 'COLLEGE OF ARTS AND LETTERS' THEN 'CAL'
        WHEN 'COLLEGE OF ARTS & LETTERS' THEN 'CAL'
        WHEN 'COLL. OF ARTS AND LETTERS' THEN 'CAL'
        WHEN 'COLL. OF ARTS & LETTERS' THEN 'CAL'
        WHEN 'COS' THEN 'CoS'
        WHEN 'COLLEGE OF SCIENCE' THEN 'CoS'
        WHEN 'COLL. OF SCIENCE' THEN 'CoS'
        ELSE NULL
    END AS college_code,
    CASE LOWER(TRIM(COALESCE(year_level, '')))
        WHEN '1' THEN 1::smallint
        WHEN '1st' THEN 1::smallint
        WHEN '2' THEN 2::smallint
        WHEN 'two' THEN 2::smallint
        WHEN '3' THEN 3::smallint
        WHEN '4' THEN 4::smallint
        WHEN '5' THEN 5::smallint
        ELSE NULL::smallint
    END AS year_level
FROM stg.stg_enroll_students
WHERE UPPER(TRIM(COALESCE(student_id, ''))) ~ '^S[0-9]{7}$';

CREATE OR REPLACE VIEW int.int_enroll_courses_clean AS
SELECT DISTINCT
    UPPER(TRIM(course_code)) AS course_code,
    TRIM(course_title)       AS course_title,
    CASE LOWER(TRIM(COALESCE(units, '')))
        WHEN 'three' THEN 3::numeric(4,1)
        WHEN '' THEN NULL::numeric(4,1)
        ELSE CASE
            WHEN TRIM(units) ~ '^[0-9]+(\.[0-9]+)?$' THEN TRIM(units)::numeric(4,1)
            ELSE NULL::numeric(4,1)
        END
    END AS units,
    CASE UPPER(REGEXP_REPLACE(TRIM(COALESCE(college, '')), '\s+', ' ', 'g'))
        WHEN 'CCS' THEN 'CCS'
        WHEN 'COLLEGE OF COMPUTER STUDIES' THEN 'CCS'
        WHEN 'COLL. OF COMPUTER STUDIES' THEN 'CCS'
        WHEN 'COE' THEN 'CoE'
        WHEN 'COLLEGE OF ENGINEERING' THEN 'CoE'
        WHEN 'COLL. OF ENGINEERING' THEN 'CoE'
        WHEN 'CBA' THEN 'CBA'
        WHEN 'COLLEGE OF BUSINESS ADMINISTRATION' THEN 'CBA'
        WHEN 'COLLEGE OF BUSINESS ADMIN.' THEN 'CBA'
        WHEN 'COLL. OF BUSINESS ADMINISTRATION' THEN 'CBA'
        WHEN 'CAL' THEN 'CAL'
        WHEN 'COLLEGE OF ARTS AND LETTERS' THEN 'CAL'
        WHEN 'COLLEGE OF ARTS & LETTERS' THEN 'CAL'
        WHEN 'COLL. OF ARTS AND LETTERS' THEN 'CAL'
        WHEN 'COLL. OF ARTS & LETTERS' THEN 'CAL'
        WHEN 'COS' THEN 'CoS'
        WHEN 'COLLEGE OF SCIENCE' THEN 'CoS'
        WHEN 'COLL. OF SCIENCE' THEN 'CoS'
        ELSE NULL
    END AS college_code
FROM stg.stg_enroll_courses
WHERE TRIM(COALESCE(course_code, '')) <> '';

CREATE OR REPLACE VIEW int.int_enroll_enrollments_clean AS
SELECT DISTINCT
    TRIM(enrollment_id)      AS enrollment_id,
    UPPER(TRIM(student_id))  AS student_id,
    UPPER(TRIM(course_code)) AS course_code,
    CASE
        WHEN UPPER(TRIM(COALESCE(academic_term, ''))) IN ('2025-1', 'AY2025-26 S1', '1ST SEMESTER 2025-2026', '2025-2026 1ST SEM') THEN '2025-1'
        WHEN UPPER(TRIM(COALESCE(academic_term, ''))) IN ('2025-2', 'AY2025-26 S2', '2ND SEMESTER 2025-2026', '2025-2026 2ND SEM') THEN '2025-2'
        WHEN UPPER(TRIM(COALESCE(academic_term, ''))) IN ('2025-3', 'AY2025-26 S3', 'SPECIAL TERM', 'SUMMER') THEN '2025-3'
        ELSE NULL
    END AS term_code,
    CASE
        WHEN TRIM(enrollment_date) ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' THEN TRIM(enrollment_date)::date
        WHEN TRIM(enrollment_date) ~ '^[0-9]{2}/[0-9]{2}/[0-9]{4}$' THEN TO_DATE(TRIM(enrollment_date), 'MM/DD/YYYY')
        ELSE NULL
    END AS enrollment_date,
    CASE UPPER(TRIM(COALESCE(status, '')))
        WHEN 'ENROLLED' THEN 'ENROLLED'
        WHEN 'COMPLETED' THEN 'COMPLETED'
        WHEN 'COMPLEATED' THEN 'COMPLETED'
        WHEN 'DROPPED' THEN 'DROPPED'
        WHEN 'DRP' THEN 'DROPPED'
        ELSE 'UNKNOWN'
    END AS enrollment_status
FROM stg.stg_enroll_enrollments
WHERE TRIM(COALESCE(enrollment_id, '')) <> '';