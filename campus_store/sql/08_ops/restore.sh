#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
DUMP_FILE=${1:?Usage: bash sql/08_ops/restore.sh /path/to/fct_sales.dump}
# Accept an explicit archive, then create a new disposable clone. Never drop
# anything in the original database. Run immediately after backing it up.
[[ -s "$DUMP_FILE" ]] || { echo 'Backup missing or empty' >&2; exit 1; }
TOC=$(pg_restore -l "$DUMP_FILE")
grep -q 'TABLE DATA mart fct_sales ' <<< "$TOC" || { echo 'Fact table data absent from archive' >&2; exit 1; }
pg_restore -f - "$DUMP_FILE" > /dev/null
RECOVERY_DB="campus_store_recovery_$(date +%Y%m%d_%H%M%S)_$$"
[[ "$RECOVERY_DB" =~ ^campus_store_recovery_[0-9_]+$ ]] || exit 1
createdb -T campus_store "$RECOVERY_DB"
q() { psql -X -v ON_ERROR_STOP=1 -d "$RECOVERY_DB" "$@"; }
TOTALS='SELECT count(*), sum(net_sales) FROM mart.v_net_sales;'
BEFORE=$(q -At -c "$TOTALS")
printf 'Recovery database: %s\nBefore (rows|net sales): %s\n' "$RECOVERY_DB" "$BEFORE"
[[ $(q -At -c 'SELECT current_database();') == "$RECOVERY_DB" ]] || exit 1
q -c 'DROP TABLE mart.fct_sales CASCADE;' -c "SELECT to_regclass('mart.fct_sales') AS remaining_fact_table;"
SECONDS=0
time pg_restore --exit-on-error -d "$RECOVERY_DB" "$DUMP_FILE"
q -f sql/03_marts/04_metric_net_sales.sql -f sql/06_analytics/business_questions.sql -f sql/07_security/01_row_level_security.sql
printf 'Restore and dependent rebuild elapsed seconds (whole seconds): %s\n' "$SECONDS"
AFTER=$(q -At -c "$TOTALS")
printf 'After (rows|net sales): %s\n' "$AFTER"
[[ "$BEFORE" == "$AFTER" ]] || { echo 'Recovery totals differ; investigate archive/baseline.' >&2; exit 1; }
q -c 'SELECT count(*) AS summary_rows FROM mart.mv_daily_branch_sales;' -c "SELECT relrowsecurity FROM pg_class WHERE oid='mart.fct_sales'::regclass;"
printf 'RECOVERY VERIFIED. Clone retained: %s\n' "$RECOVERY_DB"
psql -X -v ON_ERROR_STOP=1 -d campus_store -c "$TOTALS"
