-- SESSION 1, task 6: Data-quality tests (load_date = 2026-05-01)
\set ON_ERROR_STOP on

CREATE TABLE IF NOT EXISTS audit.dq_test_results (
    test_run_id     bigserial PRIMARY KEY,
    load_date       date NOT NULL,
    test_name       text NOT NULL,
    dimension_type  text NOT NULL CHECK (dimension_type IN ('COMPLETENESS', 'VALIDITY', 'UNIQUENESS', 'CONSISTENCY', 'FRESHNESS')),
    passed          boolean NOT NULL,
    failing_rows    bigint NOT NULL,
    details         text,
    checked_at      timestamptz NOT NULL DEFAULT now()
);

DELETE FROM audit.dq_test_results WHERE load_date = DATE '2026-05-01';

-- 1. COMPLETENESS
INSERT INTO audit.dq_test_results (load_date, test_name, dimension_type, passed, failing_rows, details)
SELECT
    DATE '2026-05-01',
    'fct_sales_required_fields_not_null',
    'COMPLETENESS',
    COUNT(*) = 0,
    COUNT(*),
    'Fact rows missing receipt_no, line_no, foreign keys, txn_type, quantity, or line_amount'
FROM mart.fct_sales
WHERE receipt_no IS NULL OR line_no IS NULL
   OR date_key IS NULL OR term_key IS NULL OR branch_key IS NULL OR product_key IS NULL OR customer_key IS NULL
   OR txn_type IS NULL OR quantity IS NULL OR line_amount IS NULL;

-- 2. VALIDITY
INSERT INTO audit.dq_test_results (load_date, test_name, dimension_type, passed, failing_rows, details)
SELECT
    DATE '2026-05-01',
    'fct_sales_valid_txn_and_quantity',
    'VALIDITY',
    COUNT(*) = 0,
    COUNT(*),
    'Fact rows with invalid txn_type or quantity <= 0'
FROM mart.fct_sales
WHERE txn_type NOT IN ('SALE', 'REFUND') OR quantity <= 0;

-- 3. UNIQUENESS
INSERT INTO audit.dq_test_results (load_date, test_name, dimension_type, passed, failing_rows, details)
SELECT
    DATE '2026-05-01',
    'fct_sales_unique_receipt_line',
    'UNIQUENESS',
    COALESCE(SUM(cnt - 1), 0) = 0,
    COALESCE(SUM(cnt - 1), 0),
    'Duplicate (receipt_no, line_no) pairs in mart.fct_sales'
FROM (
    SELECT receipt_no, line_no, COUNT(*) AS cnt
    FROM mart.fct_sales
    GROUP BY receipt_no, line_no
    HAVING COUNT(*) > 1
) dup;

-- 4. CONSISTENCY
INSERT INTO audit.dq_test_results (load_date, test_name, dimension_type, passed, failing_rows, details)
SELECT
    DATE '2026-05-01',
    'fct_sales_line_amount_math',
    'CONSISTENCY',
    COUNT(*) = 0,
    COUNT(*),
    'Fact rows where line_amount <> quantity * unit_price - discount_amount'
FROM mart.fct_sales
WHERE ABS((quantity::numeric * unit_price - discount_amount) - line_amount) > 0.01;

-- 5. FRESHNESS (as of 2026-05-01; > 2 days old = stale)
WITH branch_freshness AS (
    SELECT
        db.branch_code,
        MAX(fs.sold_at::date) AS newest_sale_date,
        (DATE '2026-05-01' - MAX(fs.sold_at::date)) AS days_stale
    FROM mart.dim_branch db
    LEFT JOIN mart.fct_sales fs
      ON fs.branch_key = db.branch_key
    GROUP BY db.branch_code
)
INSERT INTO audit.dq_test_results (load_date, test_name, dimension_type, passed, failing_rows, details)
SELECT
    DATE '2026-05-01',
    'branch_feed_freshness_within_2_days',
    'FRESHNESS',
    COUNT(*) FILTER (WHERE newest_sale_date IS NULL OR days_stale > 2) = 0,
    COUNT(*) FILTER (WHERE newest_sale_date IS NULL OR days_stale > 2),
    COALESCE(
        STRING_AGG(
            branch_code || ' (newest=' || COALESCE(newest_sale_date::text, 'NONE') || ', stale_by=' || COALESCE(days_stale::text, 'N/A') || 'd)',
            '; '
        ) FILTER (WHERE newest_sale_date IS NULL OR days_stale > 2),
        'All branches fresh within <= 2 days of 2026-05-01'
    )
FROM branch_freshness;

-- Output test summary (Evidence 1.7)
SELECT test_name, dimension_type, passed, failing_rows, details
FROM audit.dq_test_results
WHERE load_date = DATE '2026-05-01'
ORDER BY test_run_id;