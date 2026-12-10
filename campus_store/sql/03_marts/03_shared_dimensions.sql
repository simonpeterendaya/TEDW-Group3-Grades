-- SESSION 1, task 5: Shared tables (dim_college, dim_program, dim_student, dim_term)
\set ON_ERROR_STOP on

INSERT INTO shared.dim_college (college_code, college_name)
VALUES
    ('CCS', 'College of Computer Studies'),
    ('CoE', 'College of Engineering'),
    ('CBA', 'College of Business Administration'),
    ('CAL', 'College of Arts and Letters'),
    ('CoS', 'College of Science')
ON CONFLICT (college_code) DO UPDATE
SET college_name = EXCLUDED.college_name;

INSERT INTO shared.dim_program (program_code, college_key)
SELECT DISTINCT ON (s.program_code)
    s.program_code,
    c.college_key
FROM int.int_enroll_students_clean s
JOIN shared.dim_college c
  ON c.college_code = s.college_code
WHERE s.program_code IS NOT NULL
  AND s.college_code IS NOT NULL
ORDER BY s.program_code, c.college_key
ON CONFLICT (program_code) DO UPDATE
SET college_key = EXCLUDED.college_key;

INSERT INTO shared.dim_student (
    student_id, full_name, program_key, year_level, valid_from, valid_to, is_current
)
SELECT DISTINCT ON (s.student_id)
    s.student_id,
    s.full_name,
    p.program_key,
    s.year_level,
    DATE '1900-01-01' AS valid_from,
    DATE '9999-12-31' AS valid_to,
    true              AS is_current
FROM int.int_enroll_students_clean s
LEFT JOIN shared.dim_program p
  ON p.program_code = s.program_code
ORDER BY s.student_id, s.year_level DESC NULLS LAST, s.full_name
ON CONFLICT (student_id, valid_from) DO UPDATE
SET full_name   = EXCLUDED.full_name,
    program_key = EXCLUDED.program_key,
    year_level  = EXCLUDED.year_level,
    valid_to    = EXCLUDED.valid_to,
    is_current  = EXCLUDED.is_current;