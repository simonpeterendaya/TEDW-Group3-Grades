SELECT
    CURRENT_USER AS connected_role,
    COUNT(*) AS visible_grade_records
FROM mart.fct_grade;

SELECT
    co.college_code,
    COUNT(*) AS visible_grades
FROM mart.fct_grade f
JOIN shared.dim_course c
    ON f.course_key = c.course_key
JOIN shared.dim_college co
    ON c.college_key = co.college_key
GROUP BY co.college_code
ORDER BY co.college_code;

