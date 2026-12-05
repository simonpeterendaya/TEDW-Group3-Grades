\set ON_ERROR_STOP on

-- Remove only our benchmark index if the script is rerun.
DROP INDEX IF EXISTS mart.idx_grade_student_term;

ANALYZE mart.fct_grade;
ANALYZE shared.dim_student;

\echo '===== BEFORE OPTIMIZATION ====='

EXPLAIN (ANALYZE, BUFFERS)

SELECT
    s.student_id,
    f.term_key,
    ROUND(
        SUM(f.grade_points) /
        NULLIF(
            SUM(f.units) FILTER (
                WHERE f.grade_value IS NOT NULL
            ), 0
        ), 4
    ) AS gwa
FROM mart.fct_grade f
JOIN shared.dim_student s
    ON f.student_key = s.student_key
WHERE s.student_id = 'S2022104'
  AND f.term_key = 20251
GROUP BY s.student_id, f.term_key;

\echo '===== CREATE PERFORMANCE INDEX ====='

CREATE INDEX idx_grade_student_term
ON mart.fct_grade (student_key, term_key);

ANALYZE mart.fct_grade;

\echo '===== AFTER OPTIMIZATION ====='

EXPLAIN (ANALYZE, BUFFERS)

SELECT
    s.student_id,
    f.term_key,
    ROUND(
        SUM(f.grade_points) /
        NULLIF(
            SUM(f.units) FILTER (
                WHERE f.grade_value IS NOT NULL
            ), 0
        ), 4
    ) AS gwa
FROM mart.fct_grade f
JOIN shared.dim_student s
    ON f.student_key = s.student_key
WHERE s.student_id = 'S2022104'
  AND f.term_key = 20251
GROUP BY s.student_id, f.term_key;

\echo '===== VERIFY QUERY RESULT ====='

SELECT student_id, term_code, ROUND(gwa, 4) AS gwa
FROM mart.v_student_term_gwa
WHERE student_id = 'S2022104'
  AND term_code = '2025-1';

\echo '===== FACT TABLE SIZE ====='

SELECT
    COUNT(*) AS fact_rows,
    pg_size_pretty(
        pg_total_relation_size('mart.fct_grade')
    ) AS total_table_size
FROM mart.fct_grade;

