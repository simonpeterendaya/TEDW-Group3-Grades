SELECT
    CURRENT_DATABASE() AS database_name,
    COUNT(*) AS total_grades,
    SUM(is_failed) AS failed_grades,
    SUM(is_incomplete) AS incomplete_grades,
    SUM(grade_points) AS total_grade_points
FROM mart.fct_grade;

SELECT
    COUNT(*) AS unexpected_fact_records
FROM (
    SELECT * FROM mart.fct_grade
    EXCEPT ALL
    SELECT * FROM audit.grade_after_cdc
) AS comparison;

