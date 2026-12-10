-- SESSION 1, task 2: Cleaning rules for sales + reject routing
\set ON_ERROR_STOP on

CREATE OR REPLACE FUNCTION int.try_parse_sold_at(p_val text)
RETURNS timestamp
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
    v_txt text := TRIM(COALESCE(p_val, ''));
BEGIN
    IF v_txt = '' THEN
        RETURN NULL;
    ELSIF v_txt ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}$' THEN
        RETURN v_txt::timestamp;
    ELSIF v_txt ~ '^[0-9]{2}-[A-Za-z]{3}-[0-9]{4} [0-9]{2}:[0-9]{2}:[0-9]{2}$' THEN
        RETURN TO_TIMESTAMP(v_txt, 'DD-Mon-YYYY HH24:MI:SS');
    ELSIF v_txt ~ '^[0-9]{2}/[0-9]{2}/[0-9]{4} [0-9]{2}:[0-9]{2}:[0-9]{2}$' THEN
        RETURN TO_TIMESTAMP(v_txt, 'MM/DD/YYYY HH24:MI:SS');
    ELSE
        RETURN NULL;
    END IF;
EXCEPTION WHEN OTHERS THEN
    RETURN NULL;
END;
$$;

CREATE TABLE IF NOT EXISTS rej.sales_rejected (
    reject_id           bigserial PRIMARY KEY,
    load_date           date NOT NULL,
    receipt_no          text,
    line_no             text,
    sold_at             text,
    branch_code         text,
    product_code        text,
    customer_id         text,
    txn_type            text,
    quantity            text,
    unit_price          text,
    discount            text,
    line_total          text,
    payment_method      text,
    updated_at          text,
    reject_reason       text NOT NULL,
    rejected_at         timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS audit.sales_fix_counts (
    load_date           date NOT NULL,
    rule_code           text NOT NULL,
    rule_description    text NOT NULL,
    action_taken        text NOT NULL,
    rows_touched        bigint NOT NULL,
    recorded_at         timestamptz NOT NULL DEFAULT now()
);

DROP TABLE IF EXISTS int.int_sales_deduped CASCADE;

WITH staged_calc AS (
    SELECT
        s.*,
        TRIM(s.receipt_no) AS r_no_clean,
        TRIM(s.line_no)    AS l_no_clean,
        UPPER(TRIM(COALESCE(s.branch_code, '')))    AS b_code_clean,
        UPPER(TRIM(COALESCE(s.product_code, '')))   AS p_code_clean,
        NULLIF(UPPER(TRIM(COALESCE(s.customer_id, ''))), '') AS c_id_clean,
        UPPER(TRIM(COALESCE(s.txn_type, '')))       AS txn_clean,
        UPPER(TRIM(COALESCE(s.payment_method, ''))) AS pay_clean,
        int.try_parse_sold_at(s.sold_at)            AS sold_at_ts,
        CASE
            WHEN TRIM(COALESCE(s.quantity, '')) ~ '^-?[0-9]+$' THEN TRIM(s.quantity)::integer
            ELSE NULL
        END AS qty_int,
        CASE
            WHEN REGEXP_REPLACE(REGEXP_REPLACE(TRIM(COALESCE(s.unit_price, '')), '^PHP\s*', '', 'i'), ',', '', 'g') ~ '^-?[0-9]+(\.[0-9]+)?$'
                THEN REGEXP_REPLACE(REGEXP_REPLACE(TRIM(COALESCE(s.unit_price, '')), '^PHP\s*', '', 'i'), ',', '', 'g')::numeric(10,2)
            ELSE NULL
        END AS unit_price_num,
        CASE
            WHEN TRIM(COALESCE(s.discount, '')) = '' THEN 0.00::numeric(10,2)
            WHEN REGEXP_REPLACE(REGEXP_REPLACE(TRIM(s.discount), '^PHP\s*', '', 'i'), ',', '', 'g') ~ '^-?[0-9]+(\.[0-9]+)?$'
                THEN REGEXP_REPLACE(REGEXP_REPLACE(TRIM(s.discount), '^PHP\s*', '', 'i'), ',', '', 'g')::numeric(10,2)
            ELSE NULL
        END AS discount_num,
        CASE
            WHEN REGEXP_REPLACE(REGEXP_REPLACE(TRIM(COALESCE(s.line_total, '')), '^PHP\s*', '', 'i'), ',', '', 'g') ~ '^-?[0-9]+(\.[0-9]+)?$'
                THEN REGEXP_REPLACE(REGEXP_REPLACE(TRIM(COALESCE(s.line_total, '')), '^PHP\s*', '', 'i'), ',', '', 'g')::numeric(12,2)
            ELSE NULL
        END AS line_total_num,
        int.try_parse_sold_at(s.updated_at)         AS updated_at_ts
    FROM stg.stg_sales s
),
deduped AS (
    SELECT
        *,
        COUNT(*) OVER (PARTITION BY r_no_clean, l_no_clean) AS dup_group_size,
        ROW_NUMBER() OVER (
            PARTITION BY r_no_clean, l_no_clean
            ORDER BY updated_at_ts DESC NULLS LAST, loaded_at DESC
        ) AS rn
    FROM staged_calc
    WHERE r_no_clean <> '' AND l_no_clean ~ '^[0-9]+$'
)
SELECT * INTO int.int_sales_deduped FROM deduped;

-- Record cleaning rule counts for Evidence 1.2
DELETE FROM audit.sales_fix_counts WHERE load_date = DATE '2026-05-01';
INSERT INTO audit.sales_fix_counts (load_date, rule_code, rule_description, action_taken, rows_touched)
SELECT DATE '2026-05-01', 'R1_CODE_CASE_SPACE', 'Trim spaces and uppercase branch_code, product_code, txn_type, payment_method, customer_id', 'FIX',
       COUNT(*) FILTER (WHERE branch_code IS DISTINCT FROM b_code_clean
                           OR product_code IS DISTINCT FROM p_code_clean
                           OR txn_type IS DISTINCT FROM txn_clean
                           OR payment_method IS DISTINCT FROM pay_clean
                           OR COALESCE(TRIM(customer_id), '') IS DISTINCT FROM COALESCE(c_id_clean, ''))
FROM int.int_sales_deduped
UNION ALL
SELECT DATE '2026-05-01', 'R2_DATE_FORMAT', 'Parse ISO, DD-Mon-YYYY, and MM/DD/YYYY sold_at strings into timestamp', 'FIX',
       COUNT(*) FILTER (WHERE sold_at_ts IS NOT NULL AND TRIM(sold_at) !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}$')
FROM int.int_sales_deduped
UNION ALL
SELECT DATE '2026-05-01', 'R3_CURRENCY_COMMA', 'Strip PHP prefix and thousands commas from unit_price', 'FIX',
       COUNT(*) FILTER (WHERE unit_price_num IS NOT NULL AND TRIM(unit_price) !~ '^[0-9]+(\.[0-9]+)?$')
FROM int.int_sales_deduped
UNION ALL
SELECT DATE '2026-05-01', 'R4_BLANK_DISCOUNT', 'Default empty discount string to 0.00', 'FIX',
       COUNT(*) FILTER (WHERE TRIM(COALESCE(discount, '')) = '')
FROM int.int_sales_deduped
UNION ALL
SELECT DATE '2026-05-01', 'R5_DEDUP_LINES', 'Deduplicate (receipt_no, line_no) keeping newest updated_at', 'FIX',
       COUNT(*) FILTER (WHERE rn > 1)
FROM int.int_sales_deduped;

-- Route invalid latest rows to rej.sales_rejected
DELETE FROM rej.sales_rejected WHERE load_date = DATE '2026-05-01';
INSERT INTO rej.sales_rejected (
    load_date, receipt_no, line_no, sold_at, branch_code, product_code,
    customer_id, txn_type, quantity, unit_price, discount, line_total,
    payment_method, updated_at, reject_reason
)
SELECT
    DATE '2026-05-01',
    d.receipt_no, d.line_no, d.sold_at, d.branch_code, d.product_code,
    d.customer_id, d.txn_type, d.quantity, d.unit_price, d.discount, d.line_total,
    d.payment_method, d.updated_at,
    CASE
        WHEN d.sold_at_ts IS NULL THEN 'Unparseable or invalid sold_at timestamp'
        WHEN d.b_code_clean NOT IN (SELECT branch_code FROM int.int_branches_clean) THEN 'Unknown branch_code: ' || d.b_code_clean
        WHEN d.p_code_clean NOT IN (SELECT product_code FROM int.int_products_clean) THEN 'Unknown product_code: ' || d.p_code_clean
        WHEN d.txn_clean NOT IN ('SALE', 'REFUND') THEN 'Invalid txn_type: ' || d.txn_clean
        WHEN d.qty_int IS NULL OR d.qty_int <= 0 THEN 'Quantity must be a positive integer (> 0)'
        WHEN d.unit_price_num IS NULL OR d.unit_price_num < 0 THEN 'Invalid or negative unit_price'
        WHEN d.discount_num IS NULL OR d.discount_num < 0 THEN 'Invalid or negative discount'
        WHEN d.line_total_num IS NULL OR ABS((d.qty_int::numeric * d.unit_price_num - d.discount_num) - d.line_total_num) > 0.01
            THEN 'line_total does not equal quantity * unit_price - discount'
        ELSE 'Other validation error'
    END AS reject_reason
FROM int.int_sales_deduped d
WHERE d.rn = 1
  AND (
      d.sold_at_ts IS NULL
      OR d.b_code_clean NOT IN (SELECT branch_code FROM int.int_branches_clean)
      OR d.p_code_clean NOT IN (SELECT product_code FROM int.int_products_clean)
      OR d.txn_clean NOT IN ('SALE', 'REFUND')
      OR d.qty_int IS NULL OR d.qty_int <= 0
      OR d.unit_price_num IS NULL OR d.unit_price_num < 0
      OR d.discount_num IS NULL OR d.discount_num < 0
      OR d.line_total_num IS NULL OR ABS((d.qty_int::numeric * d.unit_price_num - d.discount_num) - d.line_total_num) > 0.01
  );

-- Clean valid sales view for dimension & fact loading
CREATE OR REPLACE VIEW int.int_sales_clean AS
SELECT
    d.r_no_clean      AS receipt_no,
    d.l_no_clean::int AS line_no,
    d.sold_at_ts      AS sold_at,
    d.b_code_clean    AS branch_code,
    d.p_code_clean    AS product_code,
    d.c_id_clean      AS customer_id,
    d.txn_clean       AS txn_type,
    d.qty_int         AS quantity,
    d.unit_price_num  AS unit_price,
    d.discount_num    AS discount_amount,
    d.line_total_num  AS line_amount,
    NULLIF(d.pay_clean, '') AS payment_method,
    d.updated_at_ts   AS source_updated_at
FROM int.int_sales_deduped d
WHERE d.rn = 1
  AND d.sold_at_ts IS NOT NULL
  AND d.b_code_clean IN (SELECT branch_code FROM int.int_branches_clean)
  AND d.p_code_clean IN (SELECT product_code FROM int.int_products_clean)
  AND d.txn_clean IN ('SALE', 'REFUND')
  AND d.qty_int IS NOT NULL AND d.qty_int > 0
  AND d.unit_price_num IS NOT NULL AND d.unit_price_num >= 0
  AND d.discount_num IS NOT NULL AND d.discount_num >= 0
  AND d.line_total_num IS NOT NULL
  AND ABS((d.qty_int::numeric * d.unit_price_num - d.discount_num) - d.line_total_num) <= 0.01;