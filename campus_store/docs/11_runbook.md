# TEDW Grades Data Mart - Runbook

| Situation | Action | Responsible role |
|---|---|---|
| First load on a fresh laptop | Run rebuild.ps1 using PostgreSQL 16 and a new database. | ETL Engineer |
| New change file arrives | Run the source change file once, refresh staging, run 03_load.sql with the correct load date, and execute 04_quality_tests.sql. | ETL Engineer |
| Quality test fails | Inspect audit.grade_test_results and rej.rej_grades. Investigate the cause before publishing the analytical results. | Data Steward |
| Load stops halfway | Check the error, resolve its cause, then rerun staging, loading and quality tests. Do not reapply the source change batch. | ETL Engineer |
| Repeat a successful load | Run 02_staging_cleaning.sql, 03_load.sql and 04_quality_tests.sql. Confirm no unexpected inserts or updates. | ETL Engineer |
| Take a backup | pg_dump -U postgres -d tedw -Fc -f backups/tedw_full.backup | Performance Tuner |
| Restore after table loss | Restore the backup using pg_restore and verify totals using 15_recovery_totals.sql. | Performance Tuner |
| Source column added or renamed | Run 08_schema_check.sql. Investigate new, missing or changed columns before updating staging and cleaning rules. | Data Architect |

## Recovery Verification

Expected results after restoring the completed change batch:

- Fact records: 4,141
- Failed grades: 183
- Incomplete grades: 34
- Total grade points: 27,676.25

Never perform a destructive recovery drill against the original
TEDW database. Use a separate recovery database.

## Security

The tedw_dean_ccs role may only see grades for courses offered
by CCS. Database passwords must not be committed to GitHub.

The failure-rate view respects the permissions of the connecting
role through its security_invoker setting.

## Ownership

The Data Architect coordinates design issues.
The ETL Engineer handles loading and recovery of failed loads.
The Data Steward handles data quality and security.
The Performance Tuner handles backup, restoration and indexing.
The Query Analyst verifies the governed metrics.
