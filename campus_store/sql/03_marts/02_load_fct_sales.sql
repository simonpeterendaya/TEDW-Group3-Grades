-- SESSION 1, task 3 & task 4: Fact load + audit totals reconciliation
\set ON_ERROR_STOP on

INSERT INTO mart.fct_sales (
    receipt_no, line_no, date_key, term_key, branch_key, product_key, customer_key,
    txn_type, payment_method, quantity, unit_price, discount_amount, line_amount,
    sold_at, source_updated_at
)
SELECT
    s.receipt_no,
    s.line_no,
    dd.date_key,
    dd.term_key,
    db.branch_key,
    dp.product_key,
    COALESCE(dc.customer_key, -1) AS customer_key,
    s.txn_type,
    s.payment_method,
    s.quantity,
    s.unit_price,
    s.discount_amount,
    s.line_amount,
    s.sold_at,
    s.source_updated_at
FROM int.int_sales_clean s
JOIN shared.dim_date dd
  ON dd.full_date = s.sold_at::date
JOIN mart.dim_branch db
  ON db.branch_code = s.branch_code
JOIN mart.dim_product dp
  ON dp.product_code = s.product_code
 AND s.sold_at >= dp.valid_from
 AND s.sold_at <  dp.valid_to
LEFT JOIN mart.dim_customer dc
  ON dc.customer_id = s.customer_id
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
    loaded_at         = now();

-- Record audit row and peso totals for load_date = 2026-05-01
DELETE FROM audit.sales_load_audit WHERE load_date = DATE '2026-05-01';

WITH src_parsed AS (
    SELECT
        UPPER(TRIM(COALESCE(txn_type, ''))) AS txn_clean,
        CASE
            WHEN REGEXP_REPLACE(REGEXP_REPLACE(TRIM(COALESCE(line_total, '')), '^PHP\s*', '', 'i'), ',', '', 'g') ~ '^-?[0-9]+(\.[0-9]+)?$'
                THEN REGEXP_REPLACE(REGEXP_REPLACE(TRIM(COALESCE(line_total, '')), '^PHP\s*', '', 'i'), ',', '', 'g')::numeric(12,2)
            ELSE 0.00::numeric(12,2)
        END AS amt_num
    FROM stg.stg_sales
),
rej_parsed AS (
    SELECT
        UPPER(TRIM(COALESCE(txn_type, ''))) AS txn_clean,
        CASE
            WHEN REGEXP_REPLACE(REGEXP_REPLACE(TRIM(COALESCE(line_total, '')), '^PHP\s*', '', 'i'), ',', '', 'g') ~ '^-?[0-9]+(\.[0-9]+)?$'
                THEN REGEXP_REPLACE(REGEXP_REPLACE(TRIM(COALESCE(line_total, '')), '^PHP\s*', '', 'i'), ',', '', 'g')::numeric(12,2)
            ELSE 0.00::numeric(12,2)
        END AS amt_num
    FROM rej.sales_rejected
    WHERE load_date = DATE '2026-05-01'
),
dup_rows AS (
    SELECT
        txn_clean,
        COALESCE(line_total_num, 0.00::numeric(12,2)) AS amt_num
    FROM int.int_sales_deduped
    WHERE rn > 1
)
INSERT INTO audit.sales_load_audit (
    load_date, source_rows, loaded_rows, rejected_rows, duplicate_rows,
    source_sale_pesos, source_refund_pesos,
    fact_sale_pesos, fact_refund_pesos,
    rejected_sale_pesos, rejected_refund_pesos,
    dup_sale_pesos, dup_refund_pesos
)
SELECT
    DATE '2026-05-01',
    (SELECT COUNT(*) FROM stg.stg_sales),
    (SELECT COUNT(*) FROM mart.fct_sales),
    (SELECT COUNT(*) FROM rej.sales_rejected WHERE load_date = DATE '2026-05-01'),
    (SELECT COUNT(*) FROM dup_rows),
    COALESCE((SELECT SUM(amt_num) FROM src_parsed WHERE txn_clean = 'SALE'), 0),
    COALESCE((SELECT SUM(amt_num) FROM src_parsed WHERE txn_clean = 'REFUND'), 0),
    COALESCE((SELECT SUM(line_amount) FROM mart.fct_sales WHERE txn_type = 'SALE'), 0),
    COALESCE((SELECT SUM(line_amount) FROM mart.fct_sales WHERE txn_type = 'REFUND'), 0),
    COALESCE((SELECT SUM(amt_num) FROM rej_parsed WHERE txn_clean = 'SALE'), 0),
    COALESCE((SELECT SUM(amt_num) FROM rej_parsed WHERE txn_clean = 'REFUND'), 0),
    COALESCE((SELECT SUM(amt_num) FROM dup_rows WHERE txn_clean = 'SALE'), 0),
    COALESCE((SELECT SUM(amt_num) FROM dup_rows WHERE txn_clean = 'REFUND'), 0);