# Runbook — Campus Store warehouse (Group 3)

**Database:** `campus_store` (PostgreSQL 16) | **Repo:** [Group 3](https://github.com/simonpeterendaya/TEDW-Group3-Grades)
**Owners:** Gethan—architecture; Rak—ETL; Jared—quality/security; Simon—performance/recovery; Juan Miguel—analytics.

**1. First load.** From `campus_store/`, follow the exact Session 1 commands in [README](../README.md). Use a fresh DB only. Initial load elapsed time was not separately recorded. Verify 8,780 fact rows, 20 rejects, 15 duplicates; row and peso variance zero.

**2. Incremental load.** Run the matching numbered source file once, then the corresponding `sql/05_cdc/` transformation as in README (including SCD2 before May 16 sales). Track `audit.sales_watermark` and `audit.sales_changelog_watermark`; check before/after totals and reject counts. Example for the May 7 batch:

```sh
psql -d campus_store -v ON_ERROR_STOP=1 -f source/02_source_changes_to_may07.sql -f sql/05_cdc/01_watermark_load.sql
```

**3. Rerun/backfill.** After source file 06 is loaded once, use the scripted full rerun and March 17 backfill:

```sh
psql -d campus_store -v ON_ERROR_STOP=1 -f sql/05_cdc/05_rerun_and_backfill.sql
```

Receipt-line keys prevent duplicates; deleted keys stay excluded. Check 41 March 17 rows, unchanged other days, and equal totals on repeat. Refresh the summary after changes.

**4. Backup.** Proposed cadence: after each successful batch and before risky changes. Keep the archive off the repo.

```sh
pg_dump -d campus_store -Fc -t mart.fct_sales -f "$HOME/fct_sales.dump"
pg_restore -l "$HOME/fct_sales.dump"
```

**5. Restore.** Only in an isolated recovery DB with the required dimensions, schemas and roles already present, and target fact table absent. Follow [recovery instructions](../sql/08_ops/backup_and_restore.md).

```sh
pg_restore -d campus_store_recovery --exit-on-error "$HOME/fct_sales.dump"
psql -d campus_store_recovery -v ON_ERROR_STOP=1 -f sql/03_marts/04_metric_net_sales.sql -f sql/06_analytics/business_questions.sql -f sql/07_security/01_row_level_security.sql
```

Measured: backup 0.253 s; restore 0.256 s; recovery including dependent objects 0.555 s. Verify 9,359 rows, PHP 1,541,594.50, 886 summary rows and working RLS.

**6. Failure or stale feed.** Jared checks `audit.dq_test_results`, `audit.sales_load_audit` and `rej.sales_rejected`; Rak fixes pipeline issues using approved source corrections. Stop on SQL errors or unexplained reconciliation differences; flag stale feeds, notify the team and mark reporting as potentially incomplete. BKS-QPAV was seven days stale at the initial snapshot; the warning is expected. Simon handles recovery; Juan Miguel verifies reporting before release.
