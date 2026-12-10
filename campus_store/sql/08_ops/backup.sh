#!/usr/bin/env bash
set -euo pipefail
# Run as the database owner. The archive is deliberately outside Git.
DB=${1:-campus_store}
DUMP_FILE=${2:-"$HOME/fct_sales.dump"}
if [[ -e "$DUMP_FILE" ]]; then echo 'Archive already exists; choose a new path.' >&2; exit 1; fi
psql -X -v ON_ERROR_STOP=1 -d "$DB" -c 'SELECT current_database(), count(*) AS fact_rows, sum(net_sales) AS net_sales FROM mart.v_net_sales;'
time pg_dump -d "$DB" -Fc -t mart.fct_sales -f "$DUMP_FILE"
pg_restore -l "$DUMP_FILE"
ls -l "$DUMP_FILE"
