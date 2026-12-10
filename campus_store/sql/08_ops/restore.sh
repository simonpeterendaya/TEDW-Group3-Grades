#!/usr/bin/env bash
set -euo pipefail

DUMP_FILE="sql/08_ops/fct_sales_backup.dump"

echo "=== 1. SIMULATED FAILURE: DROP mart.fct_sales CASCADE ==="
psql -d campus_store -c "DROP TABLE mart.fct_sales CASCADE;"

echo "=== 2. RESTORING FROM BACKUP WITH pg_restore ==="
time pg_restore -d campus_store "$DUMP_FILE"

echo "=== 3. CHECK WHAT THE DROP REMOVED (views & materialized views) ==="
psql -d campus_store -c "
SELECT table_schema, table_name, table_type
FROM information_schema.tables
WHERE table_schema = 'mart'
ORDER BY table_type, table_name;
"
psql -d campus_store -c "\dm mart.*"

echo "=== 4. FIX POST-RESTORE: RECREATE VIEWS, SUMMARY TABLE, GRANTS & RLS ==="
psql -d campus_store -f sql/03_marts/04_metric_net_sales.sql
psql -d campus_store -c "
CREATE MATERIALIZED VIEW IF NOT EXISTS mart.mv_daily_branch_sales AS
SELECT db.branch_code, db.branch_type, dd.full_date, SUM(v.net_sales) AS daily_net_sales
FROM mart.v_net_sales v
JOIN mart.dim_branch db ON db.branch_key = v.branch_key
JOIN shared.dim_date dd ON dd.date_key   = v.date_key
GROUP BY db.branch_code, db.branch_type, dd.full_date;
ANALYZE mart.mv_daily_branch_sales;
"
psql -d campus_store -f sql/07_security/01_row_level_security.sql

echo "=== 5. AFTER RESTORE TOTALS (MUST MATCH BEFORE BACKUP) ==="
psql -d campus_store -c "
SELECT COUNT(*) AS fct_rows, SUM(net_sales) AS net_sales
FROM mart.v_net_sales;
"
