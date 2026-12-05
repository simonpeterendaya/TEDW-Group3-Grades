\set ON_ERROR_STOP on

BEGIN;

-- 1. Create staging table
CREATE TABLE IF NOT EXISTS stg.stg_grades (
    grade_id TEXT,
    student_id TEXT,
    course_code TEXT,
    section_code TEXT,
    academic_term TEXT,
    final_grade TEXT,
    units TEXT,
    posted_at TEXT,
    encoded_by TEXT,
    updated_at TEXT
);

-- Refresh staging from the original source
TRUNCATE stg.stg_grades;

INSERT INTO stg.stg_grades
SELECT grade_id, student_id, course_code, section_code,
       academic_term, final_grade, units, posted_at,
       encoded_by, updated_at
FROM src.grades;

-- 2. Identify duplicate and superseded records
CREATE OR REPLACE VIEW int.int_grades_ranked AS
SELECT *,
    ROW_NUMBER() OVER (
        PARTITION BY TRIM(grade_id)
        ORDER BY updated_at DESC NULLS LAST,
                 student_id, course_code, section_code,
                 academic_term, final_grade, units,
                 posted_at, encoded_by
    ) AS row_rank
FROM stg.stg_grades;

-- 3. Clean and validate records
CREATE OR REPLACE VIEW int.int_grades_validated AS
WITH normalized AS (
    SELECT *,
        UPPER(TRIM(student_id)) AS clean_student_id,
        UPPER(TRIM(course_code)) AS clean_course_code,
        UPPER(TRIM(section_code)) AS clean_section_code,
        UPPER(TRIM(final_grade)) AS clean_grade,

        CASE
            WHEN UPPER(TRIM(academic_term)) IN (
                '2025-1',
                '1ST SEMESTER 2025-2026',
                '2025-2026 1ST SEM',
                'AY2025-26 S1'
            ) THEN '2025-1'

            WHEN UPPER(TRIM(academic_term)) IN (
                '2025-2',
                '2ND SEMESTER 2025-2026',
                '2025-2026 2ND SEM',
                'AY2025-26 S2'
            ) THEN '2025-2'
        END AS clean_term,

        CASE
            WHEN posted_at ~ '^[0-9]{2}/[0-9]{2}/[0-9]{4} [0-9]{2}:[0-9]{2}$'
            THEN SUBSTRING(posted_at, 7, 4) || '-' ||
                 SUBSTRING(posted_at, 1, 2) || '-' ||
                 SUBSTRING(posted_at, 4, 2) || ' ' ||
                 SUBSTRING(posted_at, 12, 5) || ':00'
            ELSE posted_at
        END AS clean_posted_at

    FROM int.int_grades_ranked
    WHERE row_rank = 1
),

typed AS (
    SELECT *,
        CASE
            WHEN pg_input_is_valid(clean_grade, 'numeric')
            THEN clean_grade::NUMERIC
        END AS grade_num,

        CASE
            WHEN pg_input_is_valid(units, 'smallint')
            THEN units::SMALLINT
        END AS units_num,

        CASE
            WHEN pg_input_is_valid(
                clean_posted_at, 'timestamp without time zone'
            )
            THEN clean_posted_at::TIMESTAMP
        END AS posted_ts,

        CASE
            WHEN pg_input_is_valid(
                updated_at, 'timestamp without time zone'
            )
            THEN updated_at::TIMESTAMP
        END AS updated_ts

    FROM normalized
)

SELECT g.*,
    s.student_key,
    c.course_key,
    se.section_key,
    t.term_key,
    d.date_key,

    CASE
        WHEN grade_id IS NULL OR TRIM(grade_id) = ''
            THEN 'Missing grade ID'

        WHEN clean_student_id IS NULL
             OR clean_student_id !~ '^S[0-9]{7}$'
            THEN 'Invalid student ID'

        WHEN clean_grade IS DISTINCT FROM 'INC'
             AND (
                 grade_num IS NULL OR grade_num NOT IN (
                     1.00, 1.25, 1.50, 1.75, 2.00,
                     2.25, 2.50, 2.75, 3.00, 5.00
                 )
             )
            THEN 'Invalid final grade'

        WHEN units_num IS NULL OR units_num <= 0
            THEN 'Invalid units'

        WHEN posted_ts IS NULL
            THEN 'Invalid posting date'

        WHEN updated_ts IS NULL
            THEN 'Invalid update timestamp'

        WHEN s.student_key IS NULL
            THEN 'Student not found for posted date'

        WHEN c.course_key IS NULL
            THEN 'Unknown course'

        WHEN t.term_key IS NULL
            THEN 'Unknown academic term'

        WHEN se.section_key IS NULL
            THEN 'Unknown section for course and term'

        WHEN d.date_key IS NULL
            THEN 'Unknown posting date'

        ELSE NULL
    END AS reject_reason

FROM typed g

LEFT JOIN shared.dim_student s
    ON g.clean_student_id = s.student_id
    AND g.posted_ts::DATE >= s.valid_from
    AND g.posted_ts::DATE < s.valid_to
    AND s.student_key <> -1

LEFT JOIN shared.dim_course c
    ON g.clean_course_code = c.course_code
    AND c.course_key <> -1

LEFT JOIN shared.dim_term t
    ON g.clean_term = t.term_code

LEFT JOIN shared.dim_section se
    ON c.course_key = se.course_key
    AND t.term_key = se.term_key
    AND g.clean_section_code = se.section_code

LEFT JOIN shared.dim_date d
    ON g.posted_ts::DATE = d.full_date;

-- 4. Separate valid data
CREATE OR REPLACE VIEW int.int_grades AS
SELECT
    TRIM(grade_id) AS grade_id,
    student_key,
    course_key,
    section_key,
    term_key,
    date_key,
    grade_num AS grade_value,
    units_num AS units,
    posted_ts AS posted_at,
    updated_ts AS updated_at
FROM int.int_grades_validated
WHERE reject_reason IS NULL;

-- 5. Store rejected records
CREATE TABLE IF NOT EXISTS rej.rej_grades (
    LIKE stg.stg_grades
);

ALTER TABLE rej.rej_grades
ADD COLUMN IF NOT EXISTS reject_reason TEXT;

TRUNCATE rej.rej_grades;

INSERT INTO rej.rej_grades
SELECT grade_id, student_id, course_code, section_code,
       academic_term, final_grade, units, posted_at,
       encoded_by, updated_at, reject_reason
FROM int.int_grades_validated
WHERE reject_reason IS NOT NULL;

COMMIT;

-- 6. Verify counts
SELECT
    (SELECT COUNT(*) FROM src.grades) AS source_rows,
    (SELECT COUNT(*) FROM stg.stg_grades) AS staging_rows,
    (SELECT COUNT(*) FROM int.int_grades) AS valid_rows,
    (SELECT COUNT(*) FROM rej.rej_grades) AS rejected_rows,
    (SELECT COUNT(*) FROM int.int_grades_ranked
     WHERE row_rank > 1) AS duplicates_removed;

-- 7. Reject summary
SELECT reject_reason, COUNT(*) AS affected_rows
FROM rej.rej_grades
GROUP BY reject_reason
ORDER BY affected_rows DESC;

-- 8. Cleaning rules evidence
SELECT 'Normalize student IDs' AS cleaning_rule,
       COUNT(*) AS affected_rows
FROM stg.stg_grades
WHERE student_id <> UPPER(TRIM(student_id))

UNION ALL

SELECT 'Normalize academic terms', COUNT(*)
FROM stg.stg_grades
WHERE academic_term NOT IN ('2025-1', '2025-2')

UNION ALL

SELECT 'Convert posting date format', COUNT(*)
FROM stg.stg_grades
WHERE posted_at LIKE '%/%'

UNION ALL

SELECT 'Remove duplicate or superseded records', COUNT(*)
FROM int.int_grades_ranked
WHERE row_rank > 1;

