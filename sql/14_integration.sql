SELECT
    co.college_code,
    p.program_code,
    COUNT(*) AS grade_records,
    SUM(f.is_failed) AS failed_grades
FROM mart.fct_grade f
JOIN shared.dim_student s
    ON f.student_key = s.student_key
JOIN shared.dim_program p
    ON s.program_key = p.program_key
JOIN shared.dim_college co
    ON p.college_key = co.college_key
GROUP BY co.college_code, p.program_code
ORDER BY co.college_code, p.program_code;

SELECT
    COUNT(*) AS matched_fact_records
FROM mart.fct_grade f
JOIN shared.dim_student s
    ON f.student_key = s.student_key
JOIN shared.dim_program p
    ON s.program_key = p.program_key
JOIN shared.dim_college co
    ON p.college_key = co.college_key;

