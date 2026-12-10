# Backup and recovery drill — Group 3

Lead: Performance Tuner (Simon Peter M. Endaya), with ETL Engineer.

## Verified Windows drill — December 11, 2026

The original `campus_store` database remained intact. The drill was executed in `campus_store_recovery_20261211_032432`.

| Measurement | Observed |
|---|---:|
| Before fact rows | 9359 |
| Before net sales (PHP) | 1541594.50 |
| Archive size (bytes) | 201995 |
| pg_dump elapsed seconds | 0.2532257 |
| pg_restore elapsed seconds | 0.2555848 |
| Restore plus dependent-object rebuild seconds | 0.5548135 |
| After fact rows | 9359 |
| After net sales (PHP) | 1541594.50 |
| Recreated summary rows | 886 |

The measured recovery time starts after the simulated drop and ends after dependent objects are rebuilt; it excludes subsequent independent verification and is not a whole-system disaster recovery time.

## Reproduce safely

Use an administrator, a fresh clone name and a backup path outside the repository. Run each command from `campus_store/`; stop if any command fails.

```sh
createdb -T campus_store campus_store_recovery
psql -d campus_store_recovery -c "SELECT current_database();" -c "SELECT COUNT(*) FROM mart.fct_sales;" -c "SELECT SUM(net_sales) FROM mart.v_net_sales;"
pg_dump -d campus_store_recovery -Fc -t mart.fct_sales -f "$HOME/fct_sales.dump"
pg_restore -l "$HOME/fct_sales.dump"
```

Confirm the clone name, backup success and TABLE DATA archive entry before the next command. Never run the simulated drop against the original.

```sh
psql -d campus_store_recovery -v ON_ERROR_STOP=1 -c "DROP TABLE mart.fct_sales CASCADE;" -c "SELECT to_regclass('mart.fct_sales');"
pg_restore -d campus_store_recovery --exit-on-error "$HOME/fct_sales.dump"
psql -d campus_store_recovery -v ON_ERROR_STOP=1 -f sql/03_marts/04_metric_net_sales.sql -f sql/06_analytics/business_questions.sql -f sql/07_security/01_row_level_security.sql
psql -d campus_store_recovery -v ON_ERROR_STOP=1 -c "SELECT COUNT(*) FROM mart.fct_sales;" -c "SELECT SUM(net_sales) FROM mart.v_net_sales;" -c "SELECT COUNT(*) FROM mart.mv_daily_branch_sales;" -c "SELECT relrowsecurity FROM pg_class WHERE oid='mart.fct_sales'::regclass;"
```

The CASCADE dropped the governed net sales view and daily branch materialized view. Restore brought back the table, sequence, keys, policy and ACL. The SQL scripts rebuilt views and reapplied role grants/RLS. Both manager restrictions were verified after restore.

The table-only archive requires existing dimensions, schemas and roles. For whole-database disaster recovery use a separate complete database backup and a plan for cluster roles. The original Bash scripts remain available; the recorded Windows drill used native PostgreSQL commands.
