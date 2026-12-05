\set ON_ERROR_STOP on

CREATE TABLE IF NOT EXISTS audit.grade_test_results (
    run_id BIGINT REFERENCES audit.grade_load_log(run_id),
    test_type TEXT,
    test_name TEXT,
    observed_value TEXT,
    passed BOOLEAN NOT NULL,
    PRIMARY KEY (run_id, test_name)
);

WITH latest_run AS (
    SELECT *
    FROM audit.grade_load_log
    ORDER BY run_id DESC
    LIMIT 1
),

checks AS (

    -- Completeness: all foreign keys exist.
    SELECT
        'Completeness' AS test_type,
        'Missing dimension references' AS test_name,
        COUNT(*)::TEXT AS observed_value,
        COUNT(*) = 0 AS passed
    FROM mart.fct_grade f
    LEFT JOIN shared.dim_student s
        ON f.student_key = s.student_key
    LEFT JOIN shared.dim_course c
        ON f.course_key = c.course_key
    LEFT JOIN shared.dim_section se
        ON f.section_key = se.section_key
    LEFT JOIN shared.dim_term t
        ON f.term_key = t.term_key
    LEFT JOIN shared.dim_date d
        ON f.date_key = d.date_key
    WHERE s.student_key IS NULL
       OR c.course_key IS NULL
       OR se.section_key IS NULL
       OR t.term_key IS NULL
       OR d.date_key IS NULL

    UNION ALL

    -- Validity: correct grading scale and units.
    SELECT
        'Validity',
        'Invalid grades or units',
        COUNT(*)::TEXT,
        COUNT(*) = 0
    FROM mart.fct_grade
    WHERE grade_value NOT IN (
        1.00, 1.25, 1.50, 1.75, 2.00,
        2.25, 2.50, 2.75, 3.00, 5.00
    )
    OR units <= 0

    UNION ALL

    -- Uniqueness: one fact per grade ID.
    SELECT
        'Uniqueness',
        'Duplicate grade IDs',
        (COUNT(*) - COUNT(DISTINCT grade_id))::TEXT,
        COUNT(*) = COUNT(DISTINCT grade_id)
    FROM mart.fct_grade

    UNION ALL

    -- Uniqueness: one final grade per student, course and term.
    SELECT
        'Uniqueness',
        'Duplicate student-course-term',
        COUNT(*)::TEXT,
        COUNT(*) = 0
    FROM (
        SELECT s.student_id, f.course_key, f.term_key
        FROM mart.fct_grade f
        JOIN shared.dim_student s
            ON f.student_key = s.student_key
        GROUP BY s.student_id, f.course_key, f.term_key
        HAVING COUNT(*) > 1
    ) AS duplicate_grain

    UNION ALL

    -- Freshness: latest posting must be within 14 days.
    SELECT
        'Freshness',
        'Latest grade within 14 days',
        COALESCE(MAX(posted_at)::DATE::TEXT, 'Missing'),
        COALESCE(
            MAX(posted_at)::DATE BETWEEN
                (SELECT load_date FROM latest_run) - 14
                AND (SELECT load_date FROM latest_run),
            FALSE
        )
    FROM mart.fct_grade

    UNION ALL

    -- Audit reconciliation.
    SELECT
        'Reconciliation',
        'Source rows fully accounted for',
        source_rows::TEXT,
        source_rows =
            fact_rows + rejected_rows + duplicates_removed
    FROM latest_run

)

INSERT INTO audit.grade_test_results
SELECT
    latest_run.run_id,
    checks.test_type,
    checks.test_name,
    checks.observed_value,
    checks.passed
FROM latest_run
CROSS JOIN checks

ON CONFLICT (run_id, test_name)
DO UPDATE SET
    observed_value = EXCLUDED.observed_value,
    passed = EXCLUDED.passed;

SELECT
    test_type,
    test_name,
    observed_value,
    CASE WHEN passed THEN 'PASS' ELSE 'FAIL' END AS result
FROM audit.grade_test_results
WHERE run_id = (SELECT MAX(run_id) FROM audit.grade_load_log)
ORDER BY test_type, test_name;

SELECT
    COUNT(*) AS total_tests,
    COUNT(*) FILTER (WHERE passed) AS passed_tests,
    COUNT(*) FILTER (WHERE NOT passed) AS failed_tests
FROM audit.grade_test_results
WHERE run_id = (SELECT MAX(run_id) FROM audit.grade_load_log);

