# TEDW office pack: Grades and academic standing

CSELEC1C Data Warehousing · Course Project: Thomasian Enterprise Data Warehouse · assigned to **Project Group 3**

Everything your group needs to build this office's data mart is in this folder. Make a new GitHub repository
for your group, copy this folder into it, and work there. The data is practice data made for this course.
It is not real student data.

## What you are given, and what you build

| Given | Where |
|---|---|
| The shared dimensions every mart uses, already loaded with data | `shared/01_shared_dimensions.sql` |
| Your office's raw source data (SQL for `psql`, and the same rows as CSV) | `source/01_grades_source.sql`, `source/csv/` |
| A change batch that arrives after your first load | `source/02_grades_changes.sql` |
| What each source column means and what counts as valid | `docs/00_source_data_dictionary.md` |
| The class standards every group follows | `docs/01_team_contract.md` |
| The bus matrix to fill in your row | `docs/02_bus_matrix.md` |
| What to put in your PDF, criterion by criterion | `docs/03_evidence_checklist.md` |
| How to start a dashboard tool (the dashboard is optional) | `docs/04_dashboard_quick_start.md` |
| Templates | `docs/05_lineage_template.md`, `docs/06_runbook_template.md`, `docs/07_peer_evaluation_form.md` |
| The words used in the project, in plain terms | `docs/08_glossary.md` |

There is **no pre-made mart**. Staging, cleaning, the fact and your own dimensions, the tests, the loads,
the queries, the governed metric, security and the runbook are your work. Reuse the patterns you built in the
Campus Store case study.

## Set up (10 minutes)

You need PostgreSQL 16 with `psql`. In a terminal, inside this folder (not inside `psql`):

```
createdb tedw
psql -d tedw -f shared/01_shared_dimensions.sql
psql -d tedw -f source/01_grades_source.sql
psql -d tedw
```

Each file prints row counts when it finishes. To start over at any time: `dropdb tedw`, then run the commands again.

**Rules for the source.** Schema `src` is the office's system. Read from it, never edit it by hand. Only the
numbered files change it. Run each of them **once**, in order.

**Rules for the shared dimensions.** Schema `shared` is the same for all six groups. Use its keys in your fact.
Do not change its keys or codes. If you think something in it is wrong, tell your teacher.

## What happens in the source, and when

| File | What happened | You use it for |
|---|---|---|
| `source/01_grades_source.sql` | The first extract. Load date to use: **2026-06-07** | First full load, cleaning, tests, audit totals |
| `source/02_grades_changes.sql` | Grades for 2025-2 that were posted late (new rows), `INC` grades that were completed, and approved grade changes (the same `grade_id`, new grade, newer `updated_at`). | Incremental (CDC) load. Write down your watermark **before** you run it |
| A third file, given in class on presentation day | The office's system is upgraded. You are not told what changes. | **Long Test 4**, taken by your group right after the presentations. It is not part of the project PDF |

## Your mart

**Fact table.** `fct_grade`, a **transaction** fact. Grain: **one row per final grade** (one student, one course, one term).

**Facts.** `grade_value`, `units`, `grade_points` (grade × units), `is_failed` (1 or 0), `is_incomplete` (1 or 0). A term GWA is the sum of grade points divided by the sum of units.

**Dimensions.** `dim_student`, `dim_course`, `dim_section`, `dim_term`, `dim_date` (the day the grade was posted). All are shared.

This is the starting point, not the finished design. The star schema, the SCD type of each attribute and
the reasons are your group's work (Data Architect).

## Business questions

Your mart must answer five questions. Start from these. You may replace up to two with your own.

| # | Question |
|---|---|
| Q1 | What is the failure rate (grade 5.00) per college, per course and per term, with a subtotal at each level and a grand total? |
| Q2 | What is each student's GWA per term, and who is on probation? For this project, probation means a term GWA above 2.50. |
| Q3 | Who are the top 5 students of each program in each term, by GWA? (1.00 is the best grade.) |
| Q4 | How did each student's GWA change from 2025-1 to 2025-2? |
| Q5 | How many `INC` grades are still open per college, before and after the change batch? |

At least one answer must use `ROLLUP` or `CUBE` with subtotals checked against the grand total, and at least
one must use a window function.

## Your deep-dive topic

**Late-arriving grades and grade changes.** Load file 02 with a watermark on `updated_at`. Show the watermark before and after, the rows picked up split into inserted and updated, one `INC` row before and after, and each student's GWA changing only where a grade changed. Then run the whole load again and show that every total is the same.

The deep dive is graded inside the rubric criterion it belongs to. `docs/03_evidence_checklist.md` says where.

## Row-level security for this mart

One policy is enough: a college dean role that sees only the grades of courses offered by that college. Test it by connecting as that role.

## How you know your numbers are right

You are not given the expected totals. Your proof is your own audit query: source rows = loaded rows
+ rejected rows + duplicates removed, and every difference is explained. Run it after every load.
Your teacher has the expected counts for each step and will compare.

## Files in `source/csv/`

- `grades.csv`
- `grades_changes.csv`

The CSV files hold the same rows as the SQL files. Use them if your group loads with dbt or Python.
An empty value in a CSV arrives as `NULL` in the database.

---

# Group 4 Implementation

## Team and Roles

| Member | Role |
|---|---|
| Gethan Kaleb J. Mangona | Data Architect |
| Rak Andre P. Atienza | ETL Engineer |
| Jared Ezekiel L. Dandan | Data Steward |
| Simon Peter M. Endaya | Performance Tuner |
| Juan Miguel Quilantang | Query Analyst |

## Requirements

- PostgreSQL 16 with command-line tools
- Git
- Windows PowerShell

## Rebuild on a Fresh Database

Clone the repository:

```powershell
git clone https://github.com/simonpeterendaya/TEDW-Group4-Grades.git
cd TEDW-Group4-Grades
```

Ensure the PostgreSQL 16 bin folder is available in PATH.

Execute:

```powershell
powershell -ExecutionPolicy Bypass -File .\rebuild.ps1
```

For PostgreSQL running on port 5433:

```powershell
powershell -ExecutionPolicy Bypass -File .\rebuild.ps1 -PgPort 5433
```

The script executes the initial load, CDC, tests, rerun,
analytical queries, optimization, security and integration.

It requires a new database and does not overwrite an existing one.

## Expected Final Results

| Metric | Result |
|---|---:|
| Source rows | 4197 |
| Fact rows | 4141 |
| Rejected rows | 26 |
| Duplicates removed | 30 |
| Failed grades | 183 |
| Incomplete grades | 34 |
| Failure rate | 4.46% |
| Quality tests passed | 6 of 6 |
| Rerun record differences | 0 |

## Security Test

After rebuilding, set the dean role password:

```powershell
psql -U postgres -d tedw -c "\password tedw_dean_ccs"
```

Run sql/13_security_test.sql as postgres and tedw_dean_ccs.
Use the correct PostgreSQL port when connecting.

## Documentation

- docs/09_architecture_model.md
- docs/10_lineage.md
- docs/11_runbook.md

