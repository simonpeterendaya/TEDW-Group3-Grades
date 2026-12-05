\set ON_ERROR_STOP on

CREATE OR REPLACE VIEW audit.v_gwa_cdc_comparison AS

WITH before_gwa AS (
    SELECT
        s.student_id,
        f.term_key,
        SUM(f.grade_points) /
            NULLIF(
                SUM(f.units) FILTER (
                    WHERE f.grade_value IS NOT NULL
                ), 0
            ) AS gwa_before
    FROM audit.grade_before_cdc f
    JOIN shared.dim_student s
        ON f.student_key = s.student_key
    GROUP BY s.student_id, f.term_key
),

after_gwa AS (
    SELECT
        s.student_id,
        f.term_key,
        SUM(f.grade_points) /
            NULLIF(
                SUM(f.units) FILTER (
                    WHERE f.grade_value IS NOT NULL
                ), 0
            ) AS gwa_after
    FROM mart.fct_grade f
    JOIN shared.dim_student s
        ON f.student_key = s.student_key
    GROUP BY s.student_id, f.term_key
),

changed_records AS (
    SELECT
        COALESCE(a.grade_id, b.grade_id) AS grade_id,
        b.student_key AS student_before,
        b.term_key AS term_before,
        a.student_key AS student_after,
        a.term_key AS term_after
    FROM audit.grade_before_cdc b
    FULL JOIN mart.fct_grade a
        ON b.grade_id = a.grade_id
    WHERE b.grade_id IS NULL
       OR a.grade_id IS NULL
       OR b.grade_value IS DISTINCT FROM a.grade_value
       OR b.units IS DISTINCT FROM a.units
       OR b.student_key IS DISTINCT FROM a.student_key
       OR b.term_key IS DISTINCT FROM a.term_key
),

affected_records AS (
    SELECT
        grade_id,
        student_before AS student_key,
        term_before AS term_key
    FROM changed_records
    WHERE student_before IS NOT NULL

    UNION

    SELECT
        grade_id,
        student_after,
        term_after
    FROM changed_records
    WHERE student_after IS NOT NULL
),

affected_students AS (
    SELECT
        s.student_id,
        r.term_key,
        COUNT(DISTINCT r.grade_id) AS changed_grade_records
    FROM affected_records r
    JOIN shared.dim_student s
        ON r.student_key = s.student_key
    GROUP BY s.student_id, r.term_key
)

SELECT
    COALESCE(b.student_id, a.student_id) AS student_id,
    COALESCE(b.term_key, a.term_key) AS term_key,
    b.gwa_before,
    a.gwa_after,
    COALESCE(c.changed_grade_records, 0) AS changed_grade_records,
    b.gwa_before IS DISTINCT FROM a.gwa_after AS gwa_changed
FROM before_gwa b
FULL JOIN after_gwa a
    ON b.student_id = a.student_id
    AND b.term_key = a.term_key
LEFT JOIN affected_students c
    ON c.student_id = COALESCE(b.student_id, a.student_id)
    AND c.term_key = COALESCE(b.term_key, a.term_key);

-- Summary of GWA changes
SELECT
    COUNT(*) AS student_term_records,
    COUNT(*) FILTER (
        WHERE changed_grade_records > 0
    ) AS affected_student_terms,
    COUNT(*) FILTER (
        WHERE gwa_changed
    ) AS gwa_changed,
    COUNT(*) FILTER (
        WHERE gwa_changed AND changed_grade_records = 0
    ) AS unexpected_changes
FROM audit.v_gwa_cdc_comparison;

-- Sample students whose GWA changed
SELECT
    student_id,
    term_key,
    ROUND(gwa_before, 4) AS gwa_before,
    ROUND(gwa_after, 4) AS gwa_after,
    ROUND(gwa_after - gwa_before, 4) AS difference,
    changed_grade_records
FROM audit.v_gwa_cdc_comparison
WHERE gwa_changed
ORDER BY student_id, term_key
LIMIT 10;

\copy (SELECT * FROM audit.v_gwa_cdc_comparison ORDER BY student_id, term_key) TO 'evidence/gwa_cdc_comparison.csv' WITH CSV HEADER

