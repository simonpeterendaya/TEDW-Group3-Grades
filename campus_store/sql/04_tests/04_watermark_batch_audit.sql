-- Isolated replay only: run after Session 1 in a fresh campus_store_qa_* DB.
\set ON_ERROR_STOP on
SET client_min_messages = notice;
DO $$ BEGIN
    IF current_database() !~ '^campus_store_qa_[0-9_]+$' THEN
        RAISE EXCEPTION 'This replay is restricted to a fresh campus_store_qa_* database';
    END IF;
    IF (SELECT count(*) FROM mart.fct_sales) <> 8780 OR
       (SELECT watermark_updated_at FROM audit.sales_watermark WHERE pipeline_name='campus_store_sales') IS DISTINCT FROM '2026-04-30 16:58:03' THEN
        RAISE EXCEPTION 'Expected original Session 1 baseline, not an already incremented database';
    END IF;
END;
$$;
CREATE TEMP TABLE qa_before AS SELECT receipt_no, line_no, txn_type, line_amount FROM mart.fct_sales;
SELECT current_database(), count(*) AS before_rows,
       sum(CASE WHEN txn_type='SALE' THEN line_amount ELSE -line_amount END) AS before_net
FROM qa_before;
\ir ../../source/02_source_changes_to_may07.sql
SET client_min_messages = notice;
\ir ../05_cdc/01_watermark_load.sql
-- Reconcile the actual incoming raw records with the before and after facts.
CREATE TEMP TABLE qa_batch AS
WITH parsed AS (
    SELECT s.*, trim(receipt_no) AS receipt_clean, trim(line_no) AS line_clean,
           upper(trim(txn_type)) AS txn_clean,
           int.try_parse_sold_at(updated_at) AS update_ts,
           regexp_replace(regexp_replace(trim(coalesce(line_total,'')), '^PHP\s*', '', 'i'), ',', '', 'g') AS amount_text
    FROM src.sales s
    WHERE trim(coalesce(updated_at,'')) > '2026-04-30 16:58:03'
      AND trim(coalesce(updated_at,'')) <= '2026-05-07 17:55:31'
), ranked AS (
    SELECT *, row_number() OVER (PARTITION BY receipt_clean,line_clean ORDER BY update_ts DESC NULLS LAST) AS rn,
           CASE WHEN amount_text ~ '^-?[0-9]+(\.[0-9]+)?$' THEN amount_text::numeric ELSE NULL END AS raw_amount
    FROM parsed
), matched AS (
    SELECT p.*, b.receipt_no IS NOT NULL AS had_before,
           CASE WHEN b.txn_type='SALE' THEN b.line_amount WHEN b.txn_type='REFUND' THEN -b.line_amount END AS old_net,
           CASE WHEN f.txn_type='SALE' THEN f.line_amount WHEN f.txn_type='REFUND' THEN -f.line_amount END AS new_net,
           f.source_updated_at AS applied_timestamp,
           EXISTS (SELECT 1 FROM rej.sales_rejected r WHERE r.load_date=DATE '2026-05-08'
                 AND trim(r.receipt_no)=p.receipt_clean AND trim(r.line_no)=p.line_clean
                 AND trim(r.updated_at)=trim(p.updated_at)) AS in_rejects
    FROM ranked p
    LEFT JOIN qa_before b ON b.receipt_no=p.receipt_clean AND b.line_no=CASE WHEN p.line_clean ~ '^[0-9]+$' THEN p.line_clean::int END
    LEFT JOIN mart.fct_sales f ON f.receipt_no=p.receipt_clean AND f.line_no=CASE WHEN p.line_clean ~ '^[0-9]+$' THEN p.line_clean::int END
)
SELECT *, CASE WHEN rn>1 THEN 'DUPLICATE'
               WHEN in_rejects THEN 'REJECTED'
               WHEN applied_timestamp=update_ts AND had_before THEN 'UPDATED'
               WHEN applied_timestamp=update_ts AND NOT had_before THEN 'INSERTED'
               ELSE 'UNEXPLAINED' END AS disposition,
       CASE WHEN txn_clean='SALE' THEN raw_amount WHEN txn_clean='REFUND' THEN -raw_amount ELSE 0 END AS raw_net
FROM matched;
SELECT disposition, count(*) AS rows, sum(raw_net) AS raw_net_pesos,
       sum(old_net) FILTER (WHERE disposition='UPDATED') AS replaced_old_net,
       sum(new_net) FILTER (WHERE disposition IN ('INSERTED','UPDATED')) AS applied_new_net,
       count(*) FILTER (WHERE raw_amount IS NULL OR txn_clean IS NULL OR txn_clean NOT IN ('SALE','REFUND')) AS unpriced_or_invalid_txn_rows
FROM qa_batch GROUP BY disposition ORDER BY disposition;
SELECT receipt_clean, line_clean, disposition, txn_clean, raw_net
FROM qa_batch WHERE disposition IN ('DUPLICATE','REJECTED','UNEXPLAINED') ORDER BY receipt_clean, disposition;
WITH a AS (
    SELECT count(*) AS picked_up,
           count(*) FILTER (WHERE disposition='INSERTED') AS inserted,
           count(*) FILTER (WHERE disposition='UPDATED') AS updated,
           count(*) FILTER (WHERE disposition='REJECTED') AS rejected,
           count(*) FILTER (WHERE disposition='DUPLICATE') AS duplicates,
           count(*) FILTER (WHERE disposition='UNEXPLAINED') AS unexplained,
           coalesce(sum(raw_net),0) AS source_batch_net,
           coalesce(sum(raw_net) FILTER (WHERE disposition='REJECTED'),0) AS rejected_net,
           coalesce(sum(raw_net) FILTER (WHERE disposition='DUPLICATE'),0) AS duplicate_net,
           coalesce(sum(old_net) FILTER (WHERE disposition='UPDATED'),0) AS replaced_net,
           coalesce(sum(new_net) FILTER (WHERE disposition IN ('INSERTED','UPDATED')),0) AS applied_net,
           count(*) FILTER (WHERE raw_amount IS NULL OR txn_clean IS NULL OR txn_clean NOT IN ('SALE','REFUND')) AS invalid_amount_or_type
    FROM qa_batch
), b AS (SELECT count(*) AS before_rows, sum(CASE WHEN txn_type='SALE' THEN line_amount ELSE -line_amount END) AS before_net FROM qa_before),
f AS (SELECT count(*) AS after_rows, sum(CASE WHEN txn_type='SALE' THEN line_amount ELSE -line_amount END) AS after_net FROM mart.fct_sales)
SELECT picked_up, inserted, updated, rejected, duplicates, unexplained,
       picked_up-inserted-updated-rejected-duplicates AS batch_row_variance,
       before_rows, after_rows, after_rows-before_rows-inserted AS fact_row_variance,
       source_batch_net, rejected_net, duplicate_net, applied_net, replaced_net,
       before_net, after_net, before_net+applied_net-replaced_net AS expected_after_net,
       source_batch_net-rejected_net-duplicate_net-applied_net AS batch_peso_variance,
       after_net-(before_net+applied_net-replaced_net) AS fact_peso_variance,
       invalid_amount_or_type
FROM a CROSS JOIN b CROSS JOIN f;
