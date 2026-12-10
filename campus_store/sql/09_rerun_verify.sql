SELECT
    'Before rerun' AS run_status,
    COUNT(*) AS fact_rows,
    SUM(is_failed) AS failed_grades,
    SUM(is_incomplete) AS incomplete_grades,
    SUM(grade_points) AS total_grade_points
FROM audit.grade_after_cdc

UNION ALL

SELECT
    'After rerun',
    COUNT(*),
    SUM(is_failed),
    SUM(is_incomplete),
    SUM(grade_points)
FROM mart.fct_grade;

SELECT
    'Missing or changed after rerun' AS verification,
    COUNT(*) AS differences
FROM (
    SELECT * FROM audit.grade_after_cdc
    EXCEPT ALL
    SELECT * FROM mart.fct_grade
) AS comparison

UNION ALL

SELECT
    'Added or changed after rerun',
    COUNT(*)
FROM (
    SELECT * FROM mart.fct_grade
    EXCEPT ALL
    SELECT * FROM audit.grade_after_cdc
) AS comparison;

SELECT
    run_id,
    source_rows,
    fact_rows,
    rejected_rows,
    duplicates_removed,
    inserted_rows,
    updated_rows,
    watermark_after
FROM audit.grade_load_log
ORDER BY run_id;

