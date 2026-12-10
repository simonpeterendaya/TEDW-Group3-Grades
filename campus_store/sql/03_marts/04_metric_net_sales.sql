-- SESSION 2, task 7: One governed metric (net_sales)           Lead: Query Analyst
\set ON_ERROR_STOP on

CREATE OR REPLACE VIEW mart.v_net_sales
WITH (security_invoker = true) AS
SELECT
    fs.sales_key,
    fs.receipt_no,
    fs.line_no,
    fs.date_key,
    fs.term_key,
    fs.branch_key,
    fs.product_key,
    fs.customer_key,
    fs.txn_type,
    fs.payment_method,
    fs.order_channel,
    fs.quantity,
    CASE
        WHEN fs.txn_type = 'SALE'   THEN  fs.quantity
        WHEN fs.txn_type = 'REFUND' THEN -fs.quantity
        ELSE 0
    END AS net_units,
    fs.unit_price,
    fs.discount_amount,
    fs.line_amount,
    CASE
        WHEN fs.txn_type = 'SALE'   THEN  fs.line_amount
        WHEN fs.txn_type = 'REFUND' THEN -fs.line_amount
        ELSE 0::numeric(12,2)
    END AS net_sales,
    fs.sold_at,
    fs.source_updated_at
FROM mart.fct_sales fs;

-- Verification (Evidence 2.10): two independent queries reading mart.v_net_sales agree on the grand total
SELECT 'BY_BRANCH_SUM' AS check_name, SUM(branch_net_sales) AS grand_total_net_sales
FROM (
    SELECT branch_key, SUM(net_sales) AS branch_net_sales
    FROM mart.v_net_sales
    GROUP BY branch_key
) t
UNION ALL
SELECT 'BY_TERM_SUM', SUM(term_net_sales)
FROM (
    SELECT term_key, SUM(net_sales) AS term_net_sales
    FROM mart.v_net_sales
    GROUP BY term_key
) t;