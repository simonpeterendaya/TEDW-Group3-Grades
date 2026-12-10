-- SESSION 1, task 1: Staging
\set ON_ERROR_STOP on

CREATE TABLE IF NOT EXISTS audit.sales_watermark (
    pipeline_name       text PRIMARY KEY,
    watermark_updated_at text NOT NULL,
    load_date           date NOT NULL,
    updated_at          timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS audit.sales_load_audit (
    load_run_id         bigserial PRIMARY KEY,
    load_date           date NOT NULL,
    source_rows         bigint NOT NULL,
    loaded_rows         bigint NOT NULL,
    rejected_rows       bigint NOT NULL,
    duplicate_rows      bigint NOT NULL,
    source_sale_pesos   numeric(14,2) NOT NULL,
    source_refund_pesos numeric(14,2) NOT NULL,
    fact_sale_pesos     numeric(14,2) NOT NULL,
    fact_refund_pesos   numeric(14,2) NOT NULL,
    rejected_sale_pesos numeric(14,2) NOT NULL,
    rejected_refund_pesos numeric(14,2) NOT NULL,
    dup_sale_pesos      numeric(14,2) NOT NULL,
    dup_refund_pesos    numeric(14,2) NOT NULL,
    logged_at           timestamptz NOT NULL DEFAULT now()
);

-- Stage all 8 source tables unchanged (text columns + batch metadata)
DROP TABLE IF EXISTS stg.stg_branches;
CREATE TABLE stg.stg_branches AS
SELECT *, 'S1_INIT'::text AS batch_id, now() AS loaded_at FROM src.branches;

DROP TABLE IF EXISTS stg.stg_products;
CREATE TABLE stg.stg_products AS
SELECT *, 'S1_INIT'::text AS batch_id, now() AS loaded_at FROM src.products;

DROP TABLE IF EXISTS stg.stg_customers;
CREATE TABLE stg.stg_customers AS
SELECT *, 'S1_INIT'::text AS batch_id, now() AS loaded_at FROM src.customers;

DROP TABLE IF EXISTS stg.stg_academic_calendar;
CREATE TABLE stg.stg_academic_calendar AS
SELECT *, 'S1_INIT'::text AS batch_id, now() AS loaded_at FROM src.academic_calendar;

DROP TABLE IF EXISTS stg.stg_sales;
CREATE TABLE stg.stg_sales AS
SELECT *, 'S1_INIT'::text AS batch_id, now() AS loaded_at FROM src.sales;

DROP TABLE IF EXISTS stg.stg_enroll_students;
CREATE TABLE stg.stg_enroll_students AS
SELECT *, 'S1_INIT'::text AS batch_id, now() AS loaded_at FROM src.enroll_students;

DROP TABLE IF EXISTS stg.stg_enroll_courses;
CREATE TABLE stg.stg_enroll_courses AS
SELECT *, 'S1_INIT'::text AS batch_id, now() AS loaded_at FROM src.enroll_courses;

DROP TABLE IF EXISTS stg.stg_enroll_enrollments;
CREATE TABLE stg.stg_enroll_enrollments AS
SELECT *, 'S1_INIT'::text AS batch_id, now() AS loaded_at FROM src.enroll_enrollments;

-- Save starting watermark (largest src.sales.updated_at staged)
INSERT INTO audit.sales_watermark (pipeline_name, watermark_updated_at, load_date, updated_at)
SELECT
    'campus_store_sales',
    MAX(TRIM(updated_at)),
    DATE '2026-05-01',
    now()
FROM stg.stg_sales
WHERE TRIM(COALESCE(updated_at, '')) <> ''
ON CONFLICT (pipeline_name) DO UPDATE
SET watermark_updated_at = EXCLUDED.watermark_updated_at,
    load_date = EXCLUDED.load_date,
    updated_at = now();