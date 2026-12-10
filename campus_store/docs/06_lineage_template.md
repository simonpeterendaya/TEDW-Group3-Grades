# Lineage: Campus Store warehouse

Group 3 | PostgreSQL 16 | receipt-line grain

```mermaid
flowchart TD
    A["Source SQL 01-06 / CSV extracts"] -->|numbered source SQL| B["src.sales, products, branches, customers, academic and enrollment extracts"]
    B -->|01_stage_source.sql| C["stg.stg_sales and other stg_ tables"]
    C -->|01_clean_sales.sql| D["int.int_sales_deduped / int.int_sales_clean"]
    C -->|02_clean_dimensions.sql / 03_clean_enrollment.sql| E["Cleaned dimensions and enrollment views"]
    D -->|invalid rows| R["rej.sales_rejected"]
    E -->|01_load_dimensions.sql / 03_shared_dimensions.sql| F["mart.dim_branch, dim_product, dim_customer / shared.dim_date, dim_term, dim_college, dim_program, dim_student"]
    D -->|02_load_fct_sales.sql| G["mart.fct_sales"]
    F -->|surrogate keys and historical price lookup| G
    B -->|05_cdc scripts 01-05| C
    C -->|incremental upsert, deletes, history, backfill| G
    C -->|03_scd2_product_price.sql| F
    C -->|CDC validation| R
    D -->|cleaning counts| H["audit: fix counts, load audit, watermarks, deleted keys, DQ results"]
    G -->|04_tests scripts and CDC tracking| H
    G -->|04_metric_net_sales.sql| I["mart.v_net_sales"]
    G -->|business_questions.sql| J["mart.mv_daily_branch_sales"]
    I -->|governed metric| K["Q1-Q6 / SQL reporting"]
    J -->|preaggregated daily sales| K
    L["01_row_level_security.sql: role-to-branch mapping"] -->|SELECT policy| G
    H -->|test and reconciliation outputs| M["Evidence / monitoring"]
```

## Column-level trace

`src.sales.line_total` (raw text) → `stg.stg_sales.line_total` (unchanged) →
`int.int_sales_deduped.line_total_num` (parsed numeric) →
`int.int_sales_clean.line_amount` (validated) →
`mart.fct_sales.line_amount` (receipt-line amount) →
`mart.v_net_sales.net_sales` (positive SALE, negative REFUND) →
`SUM(net_sales)` in the reporting query.

## Transformation and controls

| Stage | Script | Transformation |
|---|---|---|
| Source and staging | `source/01...06` and `sql/01_staging/01_stage_source.sql` | Load source extracts; copy raw initial data with batch metadata. |
| Clean and reject | `sql/02_intermediate/01_clean_sales.sql` | Parse dates and amounts, standardize codes, rank duplicates, retain rejected rows and reasons. |
| Dimensions | `02_clean_dimensions.sql`, `03_clean_enrollment.sql`, `01_load_dimensions.sql`, `03_shared_dimensions.sql` | Build standardized and shared dimensions; map business IDs to surrogate keys. |
| Fact | `sql/03_marts/02_load_fct_sales.sql` | Load valid receipt lines, matching product versions by sale time. |
| Changes | `sql/05_cdc/01...05` | Watermark and LSN CDC, SCD2, late rows, new column, rerun and targeted backfill. |
| Audit | `sql/04_tests/01...03` and load scripts | Reconcile totals, record test results and flag stale feeds. |
| Reporting | `04_metric_net_sales.sql`, `business_questions.sql` | Governed net sales, analytical queries and daily branch summary. |
| Security | `sql/07_security/01_row_level_security.sql` | Branch-manager RLS on fact rows; invoker-security metric view. |

The verified reporting endpoint is SQL output; no dashboard screenshot is claimed here.
