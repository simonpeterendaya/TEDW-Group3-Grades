\set ON_ERROR_STOP on

-- GOVERNED METRIC: FAILURE RATE
-- Failure rate = failed grades / numeric grades * 100.
-- INC grades are excluded from the denominator.

CREATE OR REPLACE VIEW mart.v_failure_rate
WITH (security_invoker = true) AS

SELECT
    COALESCE(co.college_code, 'ALL') AS college,
    COALESCE(c.course_code, 'ALL') AS course,
    COALESCE(t.term_code, 'ALL') AS term,

    GROUPING(
        co.college_code,
        c.course_code,
        t.term_code
    ) AS grouping_level,

    CASE GROUPING(
        co.college_code,
        c.course_code,
        t.term_code
    )
        WHEN 0 THEN 'Detail'
        WHEN 1 THEN 'Course subtotal'
        WHEN 3 THEN 'College subtotal'
        WHEN 7 THEN 'Grand total'
    END AS result_level,

    COUNT(*) AS total_grades,
    COUNT(f.grade_value) AS graded_records,
    SUM(f.is_failed) AS failed_grades,
    SUM(f.is_incomplete) AS incomplete_grades,

    ROUND(
        100.0 * SUM(f.is_failed) /
        NULLIF(COUNT(f.grade_value), 0),
        2
    ) AS failure_rate_percent

FROM mart.fct_grade f

JOIN shared.dim_course c
    ON f.course_key = c.course_key

JOIN shared.dim_college co
    ON c.college_key = co.college_key

JOIN shared.dim_term t
    ON f.term_key = t.term_key

GROUP BY ROLLUP (
    co.college_code,
    c.course_code,
    t.term_code
);


-- Q1: Failure rate per college, course and term.

SELECT *
FROM mart.v_failure_rate
ORDER BY grouping_level, college, course, term
LIMIT 15;

SELECT *
FROM mart.v_failure_rate
WHERE grouping_level IN (3, 7)
ORDER BY grouping_level, college;


-- Verify that all ROLLUP levels agree with the grand total.

WITH level_totals AS (
    SELECT
        grouping_level,
        result_level,
        SUM(total_grades) AS total_grades,
        SUM(graded_records) AS graded_records,
        SUM(failed_grades) AS failed_grades
    FROM mart.v_failure_rate
    GROUP BY grouping_level, result_level
),

grand_total AS (
    SELECT total_grades, graded_records, failed_grades
    FROM mart.v_failure_rate
    WHERE grouping_level = 7
)

SELECT
    l.result_level,
    l.total_grades,
    l.graded_records,
    l.failed_grades,
    (
        l.total_grades = g.total_grades
        AND l.graded_records = g.graded_records
        AND l.failed_grades = g.failed_grades
    ) AS totals_match
FROM level_totals l
CROSS JOIN grand_total g
ORDER BY l.grouping_level;


-- Two queries using the same governed metric view.

SELECT
    failed_grades,
    graded_records,
    failure_rate_percent
FROM mart.v_failure_rate
WHERE grouping_level = 7;

SELECT
    SUM(failed_grades) AS failed_grades,
    SUM(graded_records) AS graded_records,
    ROUND(
        100.0 * SUM(failed_grades) /
        NULLIF(SUM(graded_records), 0),
        2
    ) AS failure_rate_percent
FROM mart.v_failure_rate
WHERE grouping_level = 0;


-- STUDENT TERM GWA
-- INC grades are excluded from GWA calculations.

CREATE OR REPLACE VIEW mart.v_student_term_gwa
WITH (security_invoker = true) AS

WITH gwa_totals AS (
    SELECT
        s.student_id,
        f.term_key,
        SUM(f.grade_points) /
            NULLIF(
                SUM(f.units) FILTER (
                    WHERE f.grade_value IS NOT NULL
                ), 0
            ) AS gwa
    FROM mart.fct_grade f
    JOIN shared.dim_student s
        ON f.student_key = s.student_key
    GROUP BY s.student_id, f.term_key
),

latest_program AS (
    SELECT DISTINCT ON (s.student_id, f.term_key)
        s.student_id,
        f.term_key,
        s.program_key
    FROM mart.fct_grade f
    JOIN shared.dim_student s
        ON f.student_key = s.student_key
    ORDER BY
        s.student_id,
        f.term_key,
        f.posted_at DESC,
        f.updated_at DESC,
        f.grade_id DESC
)

SELECT
    g.student_id,
    t.term_code,
    p.program_code,
    g.gwa,

    CASE
        WHEN g.gwa IS NULL THEN 'No numeric grades'
        WHEN g.gwa > 2.50 THEN 'Probation'
        ELSE 'Good standing'
    END AS academic_standing

FROM gwa_totals g

JOIN latest_program lp
    ON g.student_id = lp.student_id
    AND g.term_key = lp.term_key

JOIN shared.dim_program p
    ON lp.program_key = p.program_key

JOIN shared.dim_term t
    ON g.term_key = t.term_key;


-- Q2: Student GWA and academic standing.

SELECT
    student_id,
    term_code,
    program_code,
    ROUND(gwa, 4) AS gwa,
    academic_standing
FROM mart.v_student_term_gwa
ORDER BY student_id, term_code
LIMIT 15;

SELECT
    term_code,
    academic_standing,
    COUNT(*) AS students
FROM mart.v_student_term_gwa
GROUP BY term_code, academic_standing
ORDER BY term_code, academic_standing;


-- Q3: Top 5 students per program and term.
-- ROW_NUMBER is our window function.

CREATE OR REPLACE VIEW mart.v_program_top5
WITH (security_invoker = true) AS

WITH ranked_students AS (
    SELECT
        student_id,
        program_code,
        term_code,
        gwa,

        ROW_NUMBER() OVER (
            PARTITION BY program_code, term_code
            ORDER BY gwa ASC, student_id ASC
        ) AS student_rank

    FROM mart.v_student_term_gwa
    WHERE gwa IS NOT NULL
)

SELECT
    student_id,
    program_code,
    term_code,
    ROUND(gwa, 4) AS gwa,
    student_rank
FROM ranked_students
WHERE student_rank <= 5;

SELECT *
FROM mart.v_program_top5
ORDER BY program_code, term_code, student_rank
LIMIT 20;


-- Q4: Change in GWA between the two terms.

CREATE OR REPLACE VIEW mart.v_gwa_term_change
WITH (security_invoker = true) AS

WITH term_grades AS (
    SELECT
        student_id,

        MAX(gwa) FILTER (
            WHERE term_code = '2025-1'
        ) AS gwa_first_term,

        MAX(gwa) FILTER (
            WHERE term_code = '2025-2'
        ) AS gwa_second_term

    FROM mart.v_student_term_gwa
    GROUP BY student_id
)

SELECT
    student_id,
    ROUND(gwa_first_term, 4) AS gwa_first_term,
    ROUND(gwa_second_term, 4) AS gwa_second_term,
    ROUND(gwa_second_term - gwa_first_term, 4) AS difference,

    CASE
        WHEN gwa_first_term IS NULL
          OR gwa_second_term IS NULL
            THEN 'Not comparable'
        WHEN gwa_second_term < gwa_first_term
            THEN 'Improved'
        WHEN gwa_second_term > gwa_first_term
            THEN 'Declined'
        ELSE 'No change'
    END AS performance_change

FROM term_grades;

SELECT *
FROM mart.v_gwa_term_change
ORDER BY student_id
LIMIT 15;

SELECT
    performance_change,
    COUNT(*) AS students
FROM mart.v_gwa_term_change
GROUP BY performance_change
ORDER BY performance_change;


-- Export complete analytical results.

\copy (SELECT * FROM mart.v_failure_rate ORDER BY grouping_level, college, course, term) TO 'evidence/q1_failure_rate.csv' WITH CSV HEADER

\copy (SELECT * FROM mart.v_student_term_gwa ORDER BY student_id, term_code) TO 'evidence/q2_student_gwa.csv' WITH CSV HEADER

\copy (SELECT * FROM mart.v_program_top5 ORDER BY program_code, term_code, student_rank) TO 'evidence/q3_top_students.csv' WITH CSV HEADER

\copy (SELECT * FROM mart.v_gwa_term_change ORDER BY student_id) TO 'evidence/q4_gwa_change.csv' WITH CSV HEADER

