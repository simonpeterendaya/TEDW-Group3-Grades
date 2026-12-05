\set ON_ERROR_STOP on

-- Overall comparison
SELECT
    'Before CDC' AS load_status,
    COUNT(*) AS total_grades,
    SUM(is_failed) AS failed_grades,
    SUM(is_incomplete) AS incomplete_grades
FROM audit.grade_before_cdc

UNION ALL

SELECT
    'After CDC',
    COUNT(*),
    SUM(is_failed),
    SUM(is_incomplete)
FROM mart.fct_grade;

-- Example of an incomplete grade being completed
SELECT
    b.grade_id,
    COALESCE(b.grade_value::TEXT, 'INC') AS grade_before,
    COALESCE(a.grade_value::TEXT, 'INC') AS grade_after,
    b.updated_at AS timestamp_before,
    a.updated_at AS timestamp_after
FROM audit.grade_before_cdc b
JOIN mart.fct_grade a
    ON b.grade_id = a.grade_id
WHERE b.grade_id = 'G200006';

-- Compare incomplete grades by offering college
WITH before_counts AS (
    SELECT
        c.college_key,
        SUM(f.is_incomplete) AS incomplete_before
    FROM audit.grade_before_cdc f
    JOIN shared.dim_course c
        ON f.course_key = c.course_key
    GROUP BY c.college_key
),

after_counts AS (
    SELECT
        c.college_key,
        SUM(f.is_incomplete) AS incomplete_after
    FROM mart.fct_grade f
    JOIN shared.dim_course c
        ON f.course_key = c.course_key
    GROUP BY c.college_key
)

SELECT
    c.college_code,
    COALESCE(b.incomplete_before, 0) AS before_cdc,
    COALESCE(a.incomplete_after, 0) AS after_cdc
FROM shared.dim_college c
LEFT JOIN before_counts b
    ON c.college_key = b.college_key
LEFT JOIN after_counts a
    ON c.college_key = a.college_key
ORDER BY c.college_code;

