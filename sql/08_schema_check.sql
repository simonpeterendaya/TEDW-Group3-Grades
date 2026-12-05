WITH source_columns AS (
    SELECT column_name, data_type, ordinal_position
    FROM information_schema.columns
    WHERE table_schema = 'src'
      AND table_name = 'grades'
),

expected_columns AS (
    SELECT column_name, data_type, ordinal_position
    FROM information_schema.columns
    WHERE table_schema = 'stg'
      AND table_name = 'stg_grades'
)

SELECT
    COALESCE(s.column_name, e.column_name) AS column_name,
    s.data_type AS source_type,
    e.data_type AS expected_type,

    CASE
        WHEN e.column_name IS NULL THEN 'NEW SOURCE COLUMN'
        WHEN s.column_name IS NULL THEN 'MISSING SOURCE COLUMN'
        WHEN s.data_type <> e.data_type THEN 'TYPE CHANGED'
        ELSE 'MATCH'
    END AS schema_status

FROM source_columns s

FULL JOIN expected_columns e
    ON s.column_name = e.column_name

ORDER BY COALESCE(s.ordinal_position, e.ordinal_position);

