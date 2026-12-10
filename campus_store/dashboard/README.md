# Reporting — governed net sales

Lead: Query Analyst.

The verified reporting implementation uses SQL and `mart.v_net_sales`. Net sales is the sum of sale line amounts minus refund line amounts, excluding rows that were rejected or removed from the fact table.

```sql
SELECT SUM(net_sales) AS net_sales FROM mart.v_net_sales;

SELECT b.branch_code, SUM(v.net_sales) AS net_sales
FROM mart.v_net_sales v
JOIN mart.dim_branch b ON b.branch_key = v.branch_key
GROUP BY b.branch_code
ORDER BY b.branch_code;
```

Verified owner total: PHP 1,541,594.50. The by-branch and by-term totals agree. The six business questions are implemented in `sql/06_analytics/business_questions.sql`.

A separate dashboard export or screenshot has not been produced in the supplied evidence. If required, create charts using `mart.v_net_sales` and verify their totals against the query above. Do not expose the unrestricted materialized summary to branch managers.
