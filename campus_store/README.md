# Group 3 — UST Campus Store Warehouse

CSELEC1C Data Warehousing | Final Case Study | PostgreSQL 16 / plain SQL

This warehouse uses a Kimball star schema at one receipt line per fact row. The source data is synthetic course practice data.

## Team and roles

| Member | Role |
|---|---|
| Gethan Kaleb J. Mangona | Data Architect |
| Rak Andre P. Atienza | ETL Engineer |
| Jared Ezekiel L. Dandan | Data Steward |
| Simon Peter M. Endaya | Performance Tuner |
| Juan Miguel Quilantang | Query Analyst |

## Reproduce on a fresh database

Install PostgreSQL 16 (server and command-line tools) and Git. Start the server. In a terminal:

```text
git clone https://github.com/simonpeterendaya/TEDW-Group3-Grades.git
cd TEDW-Group3-Grades/campus_store
```

For Windows PowerShell, adjust the port and install path to match your server:

```powershell
$env:Path = "C:\Program Files\PostgreSQL\16\bin;$env:Path"
$env:PGHOST = "localhost"
$env:PGPORT = "5433"
$env:PGUSER = "postgres"
psql --version
psql -d postgres -c "SHOW server_version;"
```

Use a PostgreSQL administrator for database creation and role setup. Enter passwords at prompts; do not commit credentials. On macOS/Linux use the corresponding shell environment variables.

Run the following commands from `campus_store/`. Use a NEW database only. If `createdb` fails (including if the database already exists), stop. Do not replay numbered source files on a populated warehouse. Each psql command stops at the first SQL error; stop and investigate any nonzero exit code before the next command.

### Session 1 — initial load

```sh
createdb campus_store
psql -X -d campus_store -v ON_ERROR_STOP=1 -P pager=off -f source/01_campus_store_source.sql -f sql/00_setup/01_schemas.sql -f sql/00_setup/02_star_schema.sql
psql -X -d campus_store -v ON_ERROR_STOP=1 -P pager=off -f sql/01_staging/01_stage_source.sql -f sql/02_intermediate/02_clean_dimensions.sql -f sql/02_intermediate/01_clean_sales.sql -f sql/02_intermediate/03_clean_enrollment.sql -f sql/03_marts/01_load_dimensions.sql -f sql/03_marts/03_shared_dimensions.sql -f sql/03_marts/02_load_fct_sales.sql
psql -X -d campus_store -v ON_ERROR_STOP=1 -P pager=off -f sql/04_tests/02_audit_totals.sql -f sql/04_tests/01_data_quality_tests.sql -f sql/04_tests/03_freshness_alert.sql
```

Expected: 8,815 source rows = 8,780 fact rows + 20 rejects + 15 duplicates. Zero row and peso variance; fact net sales PHP 1,467,081.20. Four DQ checks pass; the freshness test intentionally flags BKS-QPAV (7 days behind as of 2026-05-01). The Session 1 tests use the initial snapshot date, so capture them before later batches.

### Session 2 — changes and analytics

Run in order, once per source file. The repeated change-log transformation is intentional.

```sh
psql -X -d campus_store -v ON_ERROR_STOP=1 -P pager=off -f source/02_source_changes_to_may07.sql -c "SET client_min_messages = notice;" -f sql/05_cdc/01_watermark_load.sql
psql -X -d campus_store -v ON_ERROR_STOP=1 -P pager=off -f source/03_change_log_may08_to_14.sql -c "SET client_min_messages = notice;" -f sql/05_cdc/02_change_log_load.sql -f sql/05_cdc/02_change_log_load.sql
psql -X -d campus_store -v ON_ERROR_STOP=1 -P pager=off -f source/04_price_change_may15.sql -c "SET client_min_messages = notice;" -f sql/05_cdc/03_scd2_product_price.sql -f sql/05_cdc/01_watermark_load.sql
psql -X -d campus_store -v ON_ERROR_STOP=1 -P pager=off -f source/05_late_sales_and_new_column_may19.sql -c "SET client_min_messages = notice;" -f sql/05_cdc/04_late_data_and_new_column.sql
psql -X -d campus_store -v ON_ERROR_STOP=1 -P pager=off -f source/06_reextract_2026-03-17.sql -c "SET client_min_messages = notice;" -f sql/05_cdc/05_rerun_and_backfill.sql
psql -X -d campus_store -v ON_ERROR_STOP=1 -P pager=off -f sql/03_marts/04_metric_net_sales.sql -f sql/06_analytics/business_questions.sql
```

| Checkpoint | Fact rows | Net sales (PHP) |
|---|---:|---:|
| Initial load | 8780 | 1467081.20 |
| May 7 watermark | 8968 | 1494477.50 |
| Change log | 9175 | 1517328.50 |
| May 16 watermark | 9244 | 1528161.50 |
| Late data | 9345 | 1540838.50 |
| Backfill | 9359 | 1541594.50 |

Check the CDC notices, saved watermarks, deleted keys and totals at every stage. The first watermark picks up 195 rows (188 inserted, 5 updated, 1 rejected, 1 duplicate removed). Change log replay changes nothing. Backfill March 17 goes from 27 to 41 rows and is idempotent. ROLLUP/CUBE checks return true. The reporting metric is `SUM(net_sales)` from `mart.v_net_sales`.

### Session 3 — security and recovery

```sh
psql -X -d campus_store -v ON_ERROR_STOP=1 -P pager=off -f sql/07_security/01_row_level_security.sql
psql -X -d campus_store -c "\password mgr_bks_main"
psql -X -d campus_store -U mgr_bks_main -W -c "SELECT session_user, current_user;" -c "SELECT SUM(net_sales) FROM mart.v_net_sales;"
```

New manager roles have no embedded passwords. Configure each required local test login interactively using `psql -d campus_store -c "\password mgr_bks_main"` or `\password mgr_cnt_tyk`. Rotate any earlier default password; do not commit credentials. The manager should see BKS-MAIN only (1,915 rows, PHP 615,484.50). The administrator sees all four branches.

Recovery instructions and results: [backup and restore](sql/08_ops/backup_and_restore.md). Perform deliberate failure only in a separate cloned test database.

## Final verification (administrator)

```sh
psql -X -d campus_store -v ON_ERROR_STOP=1 -c "SELECT COUNT(*) FROM mart.fct_sales;" -c "SELECT SUM(net_sales) FROM mart.v_net_sales;" -c "SELECT COUNT(*) FROM audit.sales_deleted_keys d JOIN mart.fct_sales f ON f.receipt_no=d.receipt_no AND f.line_no=d.line_no;"
```

Expected: 9,359 rows; PHP 1,541,594.50; zero resurrected deletes.

## Documentation and evidence

- [Business questions](docs/01_business_questions.md)
- [Grain and star schema](docs/02_grain_and_star_schema.md)
- [Architecture decisions](docs/03_ADR-001_architecture.md)
- [Source dictionary](docs/04_source_data_dictionary.md)
- [Evidence checklist](docs/05_evidence_checklist.md)
- [Lineage](docs/06_lineage_template.md)
- [Runbook](docs/07_runbook_template.md)
- [Reporting](dashboard/README.md)

The three original session logs are retained. Additional Windows verification logs are submission evidence. The final submission is the repository link and `Group3_CampusStore.pdf`, with a live five-minute demo. Do not commit passwords or database dumps. Source changes must be applied through the numbered source scripts, not manual edits.

## Supplemental QA

Q4b uses seven calendar days of recorded canteen net sales, filling missing transaction dates with zero within each branch's observed period; this does not establish that a missing feed had zero actual sales. The initial freshness alert remains relevant. The result displays ten recent calendar dates per canteen.

`sql/04_tests/04_watermark_batch_audit.sql` is an isolated replay of source file 02, not a routine production test. Use a newly created database named `campus_store_qa_<timestamp>`, load only Session 1 first, then execute the audit script once. It snapshots pre-CDC facts and reconciles raw batch rows and pesos with inserted, updated, rejected, duplicate and replaced amounts. Never run it against the completed warehouse. `sql/04_tests/05_security_grants.sql` is a read-only permissions check.
