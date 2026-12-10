-- SESSION 1, task 2: Cleaning rules for products, branches, customers
\set ON_ERROR_STOP on

CREATE OR REPLACE VIEW int.int_branches_clean AS
SELECT
    UPPER(TRIM(branch_code)) AS branch_code,
    TRIM(branch_name)        AS branch_name,
    UPPER(TRIM(branch_type)) AS branch_type,
    TRIM(building)           AS building,
    CASE
        WHEN TRIM(opened_on) ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' THEN TRIM(opened_on)::date
        ELSE NULL
    END                      AS opened_on
FROM stg.stg_branches
WHERE TRIM(COALESCE(branch_code, '')) <> '';

CREATE OR REPLACE VIEW int.int_products_clean AS
WITH parsed AS (
    SELECT
        UPPER(TRIM(product_code)) AS product_code,
        TRIM(product_name)        AS product_name,
        CASE
            WHEN TRIM(COALESCE(category, '')) = '' THEN 'Uncategorized'
            ELSE TRIM(category)
        END                       AS category,
        REGEXP_REPLACE(
            REGEXP_REPLACE(TRIM(COALESCE(unit_price, '')), '^PHP\s*', '', 'i'),
            ',', '', 'g'
        )::numeric(10,2)          AS unit_price,
        UPPER(TRIM(is_active))    AS is_active,
        TRIM(updated_at)::timestamp AS updated_at,
        loaded_at
    FROM stg.stg_products
    WHERE TRIM(COALESCE(product_code, '')) <> ''
),
ranked AS (
    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY product_code
            ORDER BY updated_at DESC, loaded_at DESC, product_name
        ) AS rn
    FROM parsed
)
SELECT
    product_code,
    product_name,
    category,
    unit_price,
    is_active,
    updated_at
FROM ranked
WHERE rn = 1;

CREATE OR REPLACE VIEW int.int_customers_clean AS
WITH normalized AS (
    SELECT
        UPPER(TRIM(customer_id))   AS customer_id,
        UPPER(TRIM(customer_type)) AS customer_type,
        UPPER(TRIM(id_number))     AS id_number,
        TRIM(full_name)            AS full_name,
        CASE
            WHEN TRIM(registered_on) ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' THEN TRIM(registered_on)::date
            ELSE NULL
        END                        AS registered_on,
        loaded_at
    FROM stg.stg_customers
    WHERE TRIM(COALESCE(customer_id, '')) <> ''
),
ranked AS (
    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY customer_id
            ORDER BY registered_on DESC NULLS LAST, loaded_at DESC, full_name
        ) AS rn
    FROM normalized
)
SELECT
    customer_id,
    customer_type,
    CASE WHEN customer_type = 'STUDENT' THEN id_number ELSE NULL END AS student_id,
    CASE WHEN customer_type = 'STAFF'   THEN id_number ELSE NULL END AS staff_no,
    full_name,
    registered_on
FROM ranked
WHERE rn = 1;