CREATE TABLE IF NOT EXISTS mart.fct_grade (
    grade_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    grade_id TEXT NOT NULL UNIQUE,

    student_key INTEGER NOT NULL
        REFERENCES shared.dim_student(student_key),

    course_key INTEGER NOT NULL
        REFERENCES shared.dim_course(course_key),

    section_key INTEGER NOT NULL
        REFERENCES shared.dim_section(section_key),

    term_key INTEGER NOT NULL
        REFERENCES shared.dim_term(term_key),

    date_key INTEGER NOT NULL
        REFERENCES shared.dim_date(date_key),

    grade_value NUMERIC(3,2)
        CHECK (
            grade_value IN (
                1.00, 1.25, 1.50, 1.75, 2.00,
                2.25, 2.50, 2.75, 3.00, 5.00
            )
        ),

    units SMALLINT NOT NULL CHECK (units > 0),

    grade_points NUMERIC(8,2)
        GENERATED ALWAYS AS (grade_value * units) STORED,

    is_failed SMALLINT
        GENERATED ALWAYS AS (
            CASE WHEN grade_value = 5.00 THEN 1 ELSE 0 END
        ) STORED,

    is_incomplete SMALLINT
        GENERATED ALWAYS AS (
            CASE WHEN grade_value IS NULL THEN 1 ELSE 0 END
        ) STORED,

    posted_at TIMESTAMP NOT NULL,
    updated_at TIMESTAMP NOT NULL
);
