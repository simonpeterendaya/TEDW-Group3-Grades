#!/usr/bin/env bash
set -euo pipefail

DUMP_FILE="sql/08_ops/fct_sales_backup.dump"

echo "=== 1. BEFORE BACKUP TOTALS ==="
psql -d campus_store -c "
SELECT COUNT(*) AS fct_rows, SUM(net_sales) AS net_sales
FROM mart.v_net_sales;
"

echo "=== 2. RUNNING pg_dump (custom format) ==="
time pg_dump -d campus_store -Fc -t mart.fct_sales -f "$DUMP_FILE"

echo "=== 3. BACKUP FILE SIZE ==="
ls -lh "$DUMP_FILE"
