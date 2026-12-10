-- SESSION 1, task 4: Audit totals reconciliation
\set ON_ERROR_STOP on

SELECT
    load_date,
    source_rows,
    loaded_rows,
    rejected_rows,
    duplicate_rows,
    source_rows - (loaded_rows + rejected_rows + duplicate_rows) AS row_variance,
    (source_sale_pesos - source_refund_pesos)                    AS source_net_pesos,
    (fact_sale_pesos - fact_refund_pesos)                        AS fact_net_pesos,
    (rejected_sale_pesos - rejected_refund_pesos)                AS rejected_net_pesos,
    (dup_sale_pesos - dup_refund_pesos)                          AS dup_net_pesos,
    (source_sale_pesos - source_refund_pesos)
      - ((fact_sale_pesos - fact_refund_pesos)
         + (rejected_sale_pesos - rejected_refund_pesos)
         + (dup_sale_pesos - dup_refund_pesos))                  AS net_peso_variance
FROM audit.sales_load_audit
WHERE load_date = DATE '2026-05-01';