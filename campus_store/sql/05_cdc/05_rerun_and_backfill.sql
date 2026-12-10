-- SESSION 2, task 4: Rerun and single-day backfill (2026-03-17)
\set ON_ERROR_STOP on

-- ============================================================
-- PART A: FULL RERUN VERIFICATION (Evidence 2.6)
-- ============================================================
SELECT 'BEFORE_RERUN' AS stage,
       COUNT(*) AS fct_rows,
       SUM(CASE WHEN txn_type = 'SALE' THEN line_amount ELSE -line_amount END) AS net_sales,
       (SELECT COUNT(*) FROM mart.fct_sales f JOIN audit.sales_deleted_keys dk
          ON dk.receipt_no = f.receipt_no AND dk.line_no = f.line_no) AS resurrected_deletes
FROM mart.fct_sales;

-- Full idempotent reload from src.sales (excluding tombstoned deleted keys)
WITH parsed AS (
    SELECT
        TRIM(s.receipt_no) AS receipt_no,
        TRIM(s.line_no)    AS line_no_txt,
        UPPER(TRIM(COALESCE(s.branch_code, '')))    AS branch_code,
        UPPER(TRIM(COALESCE(s.product_code, '')))   AS product_code,
        NULLIF(UPPER(TRIM(COALESCE(s.customer_id, ''))), '') AS customer_id,
        UPPER(TRIM(COALESCE(s.txn_type, '')))       AS txn_type,
        NULLIF(UPPER(TRIM(COALESCE(s.payment_method, ''))), '') AS payment_method,
        NULLIF(UPPER(TRIM(COALESCE(s.order_channel, ''))), '')  AS order_channel,
        int.try_parse_sold_at(s.sold_at)            AS sold_at,
        CASE WHEN TRIM(COALESCE(s.quantity, '')) ~ '^-?[0-9]+$' THEN TRIM(s.quantity)::int ELSE NULL END AS quantity,
        CASE WHEN REGEXP_REPLACE(REGEXP_REPLACE(TRIM(COALESCE(s.unit_price, '')), '^PHP\s*', '', 'i'), ',', '', 'g') ~ '^-?[0-9]+(\.[0-9]+)?$'
             THEN REGEXP_REPLACE(REGEXP_REPLACE(TRIM(COALESCE(s.unit_price, '')), '^PHP\s*', '', 'i'), ',', '', 'g')::numeric(10,2) ELSE NULL END AS unit_price,
        CASE WHEN TRIM(COALESCE(s.discount, '')) = '' THEN 0.00::numeric(10,2)
             WHEN REGEXP_REPLACE(REGEXP_REPLACE(TRIM(s.discount), '^PHP\s*', '', 'i'), ',', '', 'g') ~ '^-?[0-9]+(\.[0-9]+)?$'
             THEN REGEXP_REPLACE(REGEXP_REPLACE(TRIM(s.discount), '^PHP\s*', '', 'i'), ',', '', 'g')::numeric(10,2) ELSE NULL END AS discount_amount,
        CASE WHEN REGEXP_REPLACE(REGEXP_REPLACE(TRIM(COALESCE(s.line_total, '')), '^PHP\s*', '', 'i'), ',', '', 'g') ~ '^-?[0-9]+(\.[0-9]+)?$'
             THEN REGEXP_REPLACE(REGEXP_REPLACE(TRIM(COALESCE(s.line_total, '')), '^PHP\s*', '', 'i'), ',', '', 'g')::numeric(12,2) ELSE NULL END AS line_amount,
        int.try_parse_sold_at(s.updated_at)         AS source_updated_at
    FROM src.sales s
),
deduped AS (
    SELECT *,
           ROW_NUMBER() OVER (PARTITION BY receipt_no, line_no_txt ORDER BY source_updated_at DESC NULLS LAST) AS rn
    FROM parsed
    WHERE receipt_no <> '' AND line_no_txt ~ '^[0-9]+$'
)
INSERT INTO mart.fct_sales (
    receipt_no, line_no, date_key, term_key, branch_key, product_key, customer_key,
    txn_type, payment_method, quantity, unit_price, discount_amount, line_amount,
    sold_at, source_updated_at, order_channel
)
SELECT
    d.receipt_no, d.line_no_txt::int, dd.date_key, dd.term_key, db.branch_key, dp.product_key,
    COALESCE(dc.customer_key, -1),
    d.txn_type, d.payment_method, d.quantity, d.unit_price, d.discount_amount, d.line_amount,
    d.sold_at, d.source_updated_at, d.order_channel
FROM deduped d
JOIN shared.dim_date dd ON dd.full_date = d.sold_at::date
JOIN mart.dim_branch db ON db.branch_code = d.branch_code
JOIN mart.dim_product dp
  ON dp.product_code = d.product_code
 AND d.sold_at >= dp.valid_from
 AND d.sold_at <  dp.valid_to
LEFT JOIN mart.dim_customer dc ON dc.customer_id = d.customer_id
WHERE d.rn = 1
  AND d.sold_at IS NOT NULL
  AND d.txn_type IN ('SALE', 'REFUND')
  AND d.quantity > 0
  AND d.unit_price >= 0
  AND d.discount_amount >= 0
  AND ABS((d.quantity::numeric * d.unit_price - d.discount_amount) - d.line_amount) <= 0.01
  AND NOT EXISTS (
      SELECT 1 FROM audit.sales_deleted_keys dk
      WHERE dk.receipt_no = d.receipt_no AND dk.line_no = d.line_no_txt::int
  )
ON CONFLICT (receipt_no, line_no) DO UPDATE
SET date_key          = EXCLUDED.date_key,
    term_key          = EXCLUDED.term_key,
    branch_key        = EXCLUDED.branch_key,
    product_key       = EXCLUDED.product_key,
    customer_key      = EXCLUDED.customer_key,
    txn_type          = EXCLUDED.txn_type,
    payment_method    = EXCLUDED.payment_method,
    quantity          = EXCLUDED.quantity,
    unit_price        = EXCLUDED.unit_price,
    discount_amount   = EXCLUDED.discount_amount,
    line_amount       = EXCLUDED.line_amount,
    sold_at           = EXCLUDED.sold_at,
    source_updated_at = EXCLUDED.source_updated_at,
    order_channel     = COALESCE(EXCLUDED.order_channel, mart.fct_sales.order_channel),
    loaded_at         = now()
WHERE EXCLUDED.source_updated_at >= mart.fct_sales.source_updated_at;

SELECT 'AFTER_RERUN' AS stage,
       COUNT(*) AS fct_rows,
       SUM(CASE WHEN txn_type = 'SALE' THEN line_amount ELSE -line_amount END) AS net_sales,
       (SELECT COUNT(*) FROM mart.fct_sales f JOIN audit.sales_deleted_keys dk
          ON dk.receipt_no = f.receipt_no AND dk.line_no = f.line_no) AS resurrected_deletes
FROM mart.fct_sales;

-- ============================================================
-- PART B: BACKFILL 2026-03-17 (Evidence 2.7)
-- ============================================================
SELECT 'BEFORE_BACKFILL' AS stage,
       COUNT(*) FILTER (WHERE date_key = 20260317) AS mar17_rows,
       SUM(CASE WHEN txn_type = 'SALE' THEN line_amount ELSE -line_amount END) FILTER (WHERE date_key = 20260317) AS mar17_net_sales,
       COUNT(*) FILTER (WHERE date_key <> 20260317) AS other_days_rows,
       SUM(CASE WHEN txn_type = 'SALE' THEN line_amount ELSE -line_amount END) FILTER (WHERE date_key <> 20260317) AS other_days_net_sales
FROM mart.fct_sales;

-- Reusable backfill helper (run twice below to prove idempotency)
CREATE OR REPLACE PROCEDURE int.load_backfill_20260317()
LANGUAGE sql
AS $$
    WITH parsed AS (
        SELECT
            TRIM(s.receipt_no) AS receipt_no,
            TRIM(s.line_no)    AS line_no_txt,
            UPPER(TRIM(COALESCE(s.branch_code, '')))    AS branch_code,
            UPPER(TRIM(COALESCE(s.product_code, '')))   AS product_code,
            NULLIF(UPPER(TRIM(COALESCE(s.customer_id, ''))), '') AS customer_id,
            UPPER(TRIM(COALESCE(s.txn_type, '')))       AS txn_type,
            NULLIF(UPPER(TRIM(COALESCE(s.payment_method, ''))), '') AS payment_method,
            int.try_parse_sold_at(s.sold_at)            AS sold_at,
            CASE WHEN TRIM(COALESCE(s.quantity, '')) ~ '^-?[0-9]+$' THEN TRIM(s.quantity)::int ELSE NULL END AS quantity,
            CASE WHEN REGEXP_REPLACE(REGEXP_REPLACE(TRIM(COALESCE(s.unit_price, '')), '^PHP\s*', '', 'i'), ',', '', 'g') ~ '^-?[0-9]+(\.[0-9]+)?$'
                 THEN REGEXP_REPLACE(REGEXP_REPLACE(TRIM(COALESCE(s.unit_price, '')), '^PHP\s*', '', 'i'), ',', '', 'g')::numeric(10,2) ELSE NULL END AS unit_price,
            CASE WHEN TRIM(COALESCE(s.discount, '')) = '' THEN 0.00::numeric(10,2)
                 WHEN REGEXP_REPLACE(REGEXP_REPLACE(TRIM(s.discount), '^PHP\s*', '', 'i'), ',', '', 'g') ~ '^-?[0-9]+(\.[0-9]+)?$'
                 THEN REGEXP_REPLACE(REGEXP_REPLACE(TRIM(s.discount), '^PHP\s*', '', 'i'), ',', '', 'g')::numeric(10,2) ELSE NULL END AS discount_amount,
            CASE WHEN REGEXP_REPLACE(REGEXP_REPLACE(TRIM(COALESCE(s.line_total, '')), '^PHP\s*', '', 'i'), ',', '', 'g') ~ '^-?[0-9]+(\.[0-9]+)?$'
                 THEN REGEXP_REPLACE(REGEXP_REPLACE(TRIM(COALESCE(s.line_total, '')), '^PHP\s*', '', 'i'), ',', '', 'g')::numeric(12,2) ELSE NULL END AS line_amount,
            int.try_parse_sold_at(s.updated_at)         AS source_updated_at
        FROM src.sales_reextract_20260317 s
    ),
    deduped AS (
        SELECT *,
               ROW_NUMBER() OVER (PARTITION BY receipt_no, line_no_txt ORDER BY source_updated_at DESC NULLS LAST) AS rn
        FROM parsed
        WHERE receipt_no <> '' AND line_no_txt ~ '^[0-9]+$'
    )
    INSERT INTO mart.fct_sales (
        receipt_no, line_no, date_key, term_key, branch_key, product_key, customer_key,
        txn_type, payment_method, quantity, unit_price, discount_amount, line_amount,
        sold_at, source_updated_at
    )
    SELECT
        d.receipt_no, d.line_no_txt::int, dd.date_key, dd.term_key, db.branch_key, dp.product_key,
        COALESCE(dc.customer_key, -1),
        d.txn_type, d.payment_method, d.quantity, d.unit_price, d.discount_amount, d.line_amount,
        d.sold_at, d.source_updated_at
    FROM deduped d
    JOIN shared.dim_date dd ON dd.full_date = d.sold_at::date
    JOIN mart.dim_branch db ON db.branch_code = d.branch_code
    JOIN mart.dim_product dp
      ON dp.product_code = d.product_code
     AND d.sold_at >= dp.valid_from
     AND d.sold_at <  dp.valid_to
    LEFT JOIN mart.dim_customer dc ON dc.customer_id = d.customer_id
    WHERE d.rn = 1
      AND d.sold_at::date = DATE '2026-03-17'
      AND d.txn_type IN ('SALE', 'REFUND')
      AND d.quantity > 0
      AND d.unit_price >= 0
      AND d.discount_amount >= 0
      AND ABS((d.quantity::numeric * d.unit_price - d.discount_amount) - d.line_amount) <= 0.01
      AND NOT EXISTS (
          SELECT 1 FROM audit.sales_deleted_keys dk
          WHERE dk.receipt_no = d.receipt_no AND dk.line_no = d.line_no_txt::int
      )
    ON CONFLICT (receipt_no, line_no) DO UPDATE
    SET date_key          = EXCLUDED.date_key,
        term_key          = EXCLUDED.term_key,
        branch_key        = EXCLUDED.branch_key,
        product_key       = EXCLUDED.product_key,
        customer_key      = EXCLUDED.customer_key,
        txn_type          = EXCLUDED.txn_type,
        payment_method    = EXCLUDED.payment_method,
        quantity          = EXCLUDED.quantity,
        unit_price        = EXCLUDED.unit_price,
        discount_amount   = EXCLUDED.discount_amount,
        line_amount       = EXCLUDED.line_amount,
        sold_at           = EXCLUDED.sold_at,
        source_updated_at = EXCLUDED.source_updated_at,
        loaded_at         = now()
    WHERE EXCLUDED.source_updated_at >= mart.fct_sales.source_updated_at;
$$;

-- Pass 1
CALL int.load_backfill_20260317();

SELECT 'AFTER_BACKFILL_PASS_1' AS stage,
       COUNT(*) FILTER (WHERE date_key = 20260317) AS mar17_rows,
       SUM(CASE WHEN txn_type = 'SALE' THEN line_amount ELSE -line_amount END) FILTER (WHERE date_key = 20260317) AS mar17_net_sales,
       COUNT(*) FILTER (WHERE date_key <> 20260317) AS other_days_rows,
       SUM(CASE WHEN txn_type = 'SALE' THEN line_amount ELSE -line_amount END) FILTER (WHERE date_key <> 20260317) AS other_days_net_sales
FROM mart.fct_sales;

-- Pass 2 (idempotency proof)
CALL int.load_backfill_20260317();

SELECT 'AFTER_BACKFILL_PASS_2' AS stage,
       COUNT(*) FILTER (WHERE date_key = 20260317) AS mar17_rows,
       SUM(CASE WHEN txn_type = 'SALE' THEN line_amount ELSE -line_amount END) FILTER (WHERE date_key = 20260317) AS mar17_net_sales,
       COUNT(*) FILTER (WHERE date_key <> 20260317) AS other_days_rows,
       SUM(CASE WHEN txn_type = 'SALE' THEN line_amount ELSE -line_amount END) FILTER (WHERE date_key <> 20260317) AS other_days_net_sales
FROM mart.fct_sales;