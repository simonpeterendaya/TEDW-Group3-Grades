\set ON_ERROR_STOP on

CREATE TABLE IF NOT EXISTS audit.grade_before_cdc AS
SELECT * FROM mart.fct_grade;

SELECT * FROM audit.grade_watermark;

SELECT
    COUNT(*) AS total_grades,
    SUM(is_failed) AS failed_grades,
    SUM(is_incomplete) AS incomplete_grades
FROM audit.grade_before_cdc;

SELECT
    grade_id,
    grade_value,
    is_incomplete,
    updated_at
FROM audit.grade_before_cdc
WHERE grade_id = 'G200006';

