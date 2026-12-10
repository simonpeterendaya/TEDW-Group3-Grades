# ADR-001: Architecture of the Campus Store mart

**Status:** Accepted (given). **Date:** November 2026. **Decided by:** the course, for all groups.

## Context

The store's point-of-sale (POS) system keeps only current data and exports it with problems:
mixed date formats, repeated rows, codes typed in different ways. The manager needs trusted sales
numbers by branch, product, term and buyer type, and a history of prices. The team is 4 to 5 students,
on laptops, with free tools, for three lab sessions. The same patterns will be reused in the Course Project,
where six marts must join through shared dimensions.

## Decision

1. **Kimball dimensional mart.** One star schema for one business process (retail sales), at the grain of one receipt line.
2. **ELT inside PostgreSQL 16.** Load the source as it is, then clean and transform with SQL in the database. dbt is allowed; the layers stay the same.
3. **Three layers.** `stg` (source copy, unchanged) → `int` (cleaned, typed, conformed) → `mart` (dimensions and facts). Rejected rows go to `rej`. Load logs, watermarks and test results go to `audit`.
4. **Conformed dimensions in their own schema.** `shared.dim_date`, `dim_term`, `dim_student`, `dim_program`, `dim_college` are built once and reused by every mart.
5. **Type 2 history for product price.** The source overwrites prices; the warehouse keeps each price period.
6. **Loads can be run again safely.** A fact row is identified by `receipt_no` + `line_no`. Loading the same data twice must give the same result.
7. **Bad rows are rejected, not dropped and not guessed.** Every rejected row is kept with a reason.
8. **Security in the database.** Row-level security is done in PostgreSQL, so it holds under any dashboard tool.

## Options that were not chosen

| Option | Why not here |
|---|---|
| Inmon: a normalized enterprise warehouse first, marts later | Too much modeling before any answer; three sessions is not enough |
| Data Vault (hubs, links, satellites) | Good for many changing sources and audit needs; too many tables for one small source |
| One big table | Fast to build, but no shared dimensions for the project and no clean place for price history |
| ETL outside the database | Extra tools to install; SQL in PostgreSQL is what the class already knows |

## What this decision costs

- Queries need joins. That is accepted; the tables are small.
- Type 2 makes the product lookup depend on the sale time. Late sales must be checked.
- Shared dimensions need agreed standards (see `02_grain_and_star_schema.md`).

## Group 3 implementation decisions

### ADR-002 — Plain SQL
Use PostgreSQL 16 and psql with plain SQL scripts in the numbered layers. This keeps the course project reproducible without extra ETL tools.

### ADR-003 — Change-log deletes
Apply I/U/D events in LSN order, deduplicate repeated event deliveries, and persist the last LSN in `audit.sales_changelog_watermark`. Delete the matching receipt line from `mart.fct_sales` and retain its key in `audit.sales_deleted_keys` so a full rerun cannot resurrect it. Replaying the change log produced no new events.

### ADR-004 — POS schema upgrade
Keep `order_channel` in `src.sales`, `stg.stg_sales` and `mart.fct_sales` (and expose it in `mart.v_net_sales`). It describes the receipt line, so a separate dimension is unnecessary for this small categorical field. Old records retain NULL rather than an invented channel; the receipt-line grain is unchanged.

### ADR-005 — Conflicting records and cleaning
For receipt lines, normalize the natural key and keep the latest parsed `updated_at` using the cleaning rank; reject invalid rows with reasons. For students, normalize IDs and college spellings; the shared student load selects one record per student ID ordered by year level descending (NULL last), then full name. Blank or unrecognized college spellings remain NULL in the cleaning view. The course extract is normalized in `int.int_enroll_courses_clean`; it is not loaded as a separate course dimension by this mart. Conflicting course attributes and completely tied receipt or student records need explicit steward review rather than an invented business rule.

### ADR-006 — Additional objects and schema changes
The implemented extensions include raw staging copies with load metadata, intermediate cleaning views and the deduplicated sales table, reject records, load/quality audit tables, watermark and deletion tracking, `order_channel`, the governed net sales view, the daily branch materialized view, and branch-manager access mapping and RLS. The materialized view preaggregates branch/day sales to accelerate analytics; refresh it after fact changes. Restrict use of the aggregate to authorized users, since a materialized view does not automatically inherit the fact table's RLS.

### ADR-007 — Recovery
Use a PostgreSQL custom-format fact-table backup and demonstrate recovery in an isolated clone. Restore the table and its constraints, recreate the dependent metric and summary views, reapply security, and compare before/after totals. This drill is table-level recovery, not a full disaster recovery test.
