\set ON_ERROR_STOP on

BEGIN;

CREATE TABLE IF NOT EXISTS audit.grade_watermark (
    pipeline TEXT PRIMARY KEY,
    last_updated_at TIMESTAMP NOT NULL
);

INSERT INTO audit.grade_watermark
VALUES ('grades', '-infinity')
ON CONFLICT (pipeline) DO NOTHING;

CREATE TABLE IF NOT EXISTS audit.grade_load_log (
    run_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    run_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
    load_date DATE NOT NULL,
    watermark_before TIMESTAMP,
    watermark_after TIMESTAMP,
    source_rows BIGINT,
    staging_rows BIGINT,
    valid_rows BIGINT,
    fact_rows BIGINT,
    rejected_rows BIGINT,
    duplicates_removed BIGINT,
    inserted_rows BIGINT,
    updated_rows BIGINT,
    removed_rows BIGINT,
    CHECK (
        source_rows = staging_rows
        AND source_rows = fact_rows + rejected_rows + duplicates_removed
        AND valid_rows = fact_rows
    )
);

SELECT last_updated_at
FROM audit.grade_watermark
WHERE pipeline = 'grades'
FOR UPDATE;

-- Record the watermark before and after this load.
CREATE TEMP TABLE grade_load_context
ON COMMIT DROP AS
SELECT
    :'load_date'::DATE AS load_date,
    last_updated_at AS watermark_before,
    GREATEST(
        last_updated_at,
        (
            SELECT MAX(
                CASE
                    WHEN pg_input_is_valid(
                        updated_at, 'timestamp without time zone'
                    )
                    THEN updated_at::TIMESTAMP
                END
            )
            FROM stg.stg_grades
        )
    ) AS watermark_after
FROM audit.grade_watermark
WHERE pipeline = 'grades';

-- Select only new or changed valid records.
CREATE TEMP TABLE grade_batch
ON COMMIT DROP AS
SELECT
    v.*,
    (f.grade_id IS NULL) AS is_new
FROM int.int_grades v
CROSS JOIN grade_load_context c
LEFT JOIN mart.fct_grade f
    ON v.grade_id = f.grade_id
WHERE v.updated_at > c.watermark_before
  AND (
      f.grade_id IS NULL
      OR v.updated_at > f.updated_at
  );

-- Identify previously loaded records that have become invalid.
CREATE TEMP TABLE grade_removed
ON COMMIT DROP AS
SELECT f.grade_id
FROM mart.fct_grade f
JOIN int.int_grades_validated v
    ON f.grade_id = TRIM(v.grade_id)
CROSS JOIN grade_load_context c
WHERE v.reject_reason IS NOT NULL
  AND v.updated_ts > c.watermark_before;

DELETE FROM mart.fct_grade f
USING grade_removed r
WHERE f.grade_id = r.grade_id;

-- Insert new grades and update existing grades.
INSERT INTO mart.fct_grade AS f (
    grade_id,
    student_key,
    course_key,
    section_key,
    term_key,
    date_key,
    grade_value,
    units,
    posted_at,
    updated_at
)
SELECT
    grade_id,
    student_key,
    course_key,
    section_key,
    term_key,
    date_key,
    grade_value,
    units,
    posted_at,
    updated_at
FROM grade_batch

ON CONFLICT (grade_id)
DO UPDATE SET
    student_key = EXCLUDED.student_key,
    course_key = EXCLUDED.course_key,
    section_key = EXCLUDED.section_key,
    term_key = EXCLUDED.term_key,
    date_key = EXCLUDED.date_key,
    grade_value = EXCLUDED.grade_value,
    units = EXCLUDED.units,
    posted_at = EXCLUDED.posted_at,
    updated_at = EXCLUDED.updated_at
WHERE EXCLUDED.updated_at > f.updated_at;

-- Record the audit totals.
INSERT INTO audit.grade_load_log (
    load_date,
    watermark_before,
    watermark_after,
    source_rows,
    staging_rows,
    valid_rows,
    fact_rows,
    rejected_rows,
    duplicates_removed,
    inserted_rows,
    updated_rows,
    removed_rows
)
SELECT
    c.load_date,
    c.watermark_before,
    c.watermark_after,
    (SELECT COUNT(*) FROM src.grades),
    (SELECT COUNT(*) FROM stg.stg_grades),
    (SELECT COUNT(*) FROM int.int_grades),
    (SELECT COUNT(*) FROM mart.fct_grade),
    (SELECT COUNT(*) FROM rej.rej_grades),
    (SELECT COUNT(*) FROM int.int_grades_ranked
     WHERE row_rank > 1),
    (SELECT COUNT(*) FROM grade_batch WHERE is_new),
    (SELECT COUNT(*) FROM grade_batch WHERE NOT is_new),
    (SELECT COUNT(*) FROM grade_removed)
FROM grade_load_context c;

-- Save the new watermark.
UPDATE audit.grade_watermark
SET last_updated_at = (
    SELECT watermark_after
    FROM grade_load_context
)
WHERE pipeline = 'grades';

COMMIT;

-- Display audit evidence.
SELECT
    run_id,
    source_rows,
    staging_rows,
    fact_rows,
    rejected_rows,
    duplicates_removed,
    source_rows =
        fact_rows + rejected_rows + duplicates_removed
        AS audit_passed
FROM audit.grade_load_log
ORDER BY run_id DESC
LIMIT 1;

SELECT
    run_id,
    load_date,
    watermark_before,
    watermark_after,
    inserted_rows,
    updated_rows,
    removed_rows
FROM audit.grade_load_log
ORDER BY run_id DESC
LIMIT 1;

SELECT * FROM audit.grade_watermark;

