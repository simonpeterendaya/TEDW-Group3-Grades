-- SESSION 1, task 3: Load the dimensions FIRST
\set ON_ERROR_STOP on

-- 1. shared.dim_term (-1 = no term, plus academic_calendar terms)
INSERT INTO shared.dim_term (term_key, term_code, academic_year, term_name, start_date, end_date)
VALUES (-1, 'NO-TERM', 'N/A', 'No Academic Term', NULL, NULL)
ON CONFLICT (term_key) DO NOTHING;

INSERT INTO shared.dim_term (term_key, term_code, academic_year, term_name, start_date, end_date)
SELECT
    (SPLIT_PART(TRIM(term_code), '-', 1)::int * 10 + SPLIT_PART(TRIM(term_code), '-', 2)::int) AS term_key,
    TRIM(term_code)    AS term_code,
    TRIM(academic_year) AS academic_year,
    TRIM(term_name)     AS term_name,
    NULLIF(TRIM(start_date), '')::date AS start_date,
    NULLIF(TRIM(end_date), '')::date   AS end_date
FROM stg.stg_academic_calendar
ON CONFLICT (term_code) DO UPDATE
SET academic_year = EXCLUDED.academic_year,
    term_name     = EXCLUDED.term_name,
    start_date    = EXCLUDED.start_date,
    end_date      = EXCLUDED.end_date;

-- 2. shared.dim_date (2025-08-01 to 2026-07-31)
WITH cal_bounds AS (
    SELECT
        TRIM(term_code) AS term_code,
        NULLIF(TRIM(start_date), '')::date AS start_date,
        NULLIF(TRIM(end_date), '')::date   AS end_date,
        NULLIF(TRIM(prelim_exam_start), '')::date AS prelim_start,
        NULLIF(TRIM(prelim_exam_end), '')::date   AS prelim_end,
        NULLIF(TRIM(final_exam_start), '')::date  AS final_start,
        NULLIF(TRIM(final_exam_end), '')::date    AS final_end
    FROM stg.stg_academic_calendar
),
days AS (
    SELECT gs::date AS full_date
    FROM generate_series(DATE '2025-08-01', DATE '2026-07-31', INTERVAL '1 day') AS gs
)
INSERT INTO shared.dim_date (
    date_key, full_date, day_name, day_of_week, week_of_year,
    month_no, month_name, year_month, quarter_no, year_no,
    is_weekend, is_exam_week, term_key
)
SELECT
    TO_CHAR(d.full_date, 'YYYYMMDD')::int AS date_key,
    d.full_date,
    TRIM(TO_CHAR(d.full_date, 'Day'))     AS day_name,
    EXTRACT(ISODOW FROM d.full_date)::smallint AS day_of_week,
    EXTRACT(WEEK FROM d.full_date)::smallint   AS week_of_year,
    EXTRACT(MONTH FROM d.full_date)::smallint  AS month_no,
    TRIM(TO_CHAR(d.full_date, 'Month'))   AS month_name,
    TO_CHAR(d.full_date, 'YYYY-MM')       AS year_month,
    EXTRACT(QUARTER FROM d.full_date)::smallint AS quarter_no,
    EXTRACT(YEAR FROM d.full_date)::smallint    AS year_no,
    (EXTRACT(ISODOW FROM d.full_date) IN (6, 7)) AS is_weekend,
    BOOL_OR(
        (cb.prelim_start IS NOT NULL AND cb.prelim_end IS NOT NULL AND d.full_date BETWEEN cb.prelim_start AND cb.prelim_end)
        OR
        (cb.final_start  IS NOT NULL AND cb.final_end  IS NOT NULL AND d.full_date BETWEEN cb.final_start  AND cb.final_end)
    ) IS TRUE AS is_exam_week,
    COALESCE(MAX(dt.term_key), -1) AS term_key
FROM days d
LEFT JOIN cal_bounds cb
  ON cb.start_date IS NOT NULL AND cb.end_date IS NOT NULL
 AND d.full_date BETWEEN cb.start_date AND cb.end_date
LEFT JOIN shared.dim_term dt
  ON dt.term_code = cb.term_code
GROUP BY d.full_date
ON CONFLICT (date_key) DO UPDATE
SET full_date    = EXCLUDED.full_date,
    day_name     = EXCLUDED.day_name,
    day_of_week  = EXCLUDED.day_of_week,
    week_of_year = EXCLUDED.week_of_year,
    month_no     = EXCLUDED.month_no,
    month_name   = EXCLUDED.month_name,
    year_month   = EXCLUDED.year_month,
    quarter_no   = EXCLUDED.quarter_no,
    year_no      = EXCLUDED.year_no,
    is_weekend   = EXCLUDED.is_weekend,
    is_exam_week = EXCLUDED.is_exam_week,
    term_key     = EXCLUDED.term_key;

-- 3. mart.dim_branch
INSERT INTO mart.dim_branch (branch_code, branch_name, branch_type, building)
SELECT branch_code, branch_name, branch_type, building
FROM int.int_branches_clean
ON CONFLICT (branch_code) DO UPDATE
SET branch_name = EXCLUDED.branch_name,
    branch_type = EXCLUDED.branch_type,
    building    = EXCLUDED.building;

-- 4. mart.dim_product (initial Type 2 open-ended row per product)
INSERT INTO mart.dim_product (
    product_code, product_name, category, unit_price, valid_from, valid_to, is_current
)
SELECT
    product_code,
    product_name,
    category,
    unit_price,
    TIMESTAMP '1900-01-01 00:00:00' AS valid_from,
    TIMESTAMP '9999-12-31 23:59:59' AS valid_to,
    true                            AS is_current
FROM int.int_products_clean
ON CONFLICT (product_code, valid_from) DO UPDATE
SET product_name = EXCLUDED.product_name,
    category     = EXCLUDED.category,
    unit_price   = EXCLUDED.unit_price,
    is_current   = EXCLUDED.is_current;

-- 5. mart.dim_customer (-1 = unknown buyer, plus known customers)
INSERT INTO mart.dim_customer (customer_key, customer_id, customer_type, student_id, staff_no)
VALUES (-1, 'UNKNOWN', 'UNKNOWN', NULL, NULL)
ON CONFLICT (customer_key) DO NOTHING;

INSERT INTO mart.dim_customer (customer_id, customer_type, student_id, staff_no)
SELECT
    customer_id,
    customer_type,
    student_id,
    staff_no
FROM int.int_customers_clean
WHERE customer_id <> 'UNKNOWN'
ON CONFLICT (customer_id) DO UPDATE
SET customer_type = EXCLUDED.customer_type,
    student_id    = EXCLUDED.student_id,
    staff_no      = EXCLUDED.staff_no;