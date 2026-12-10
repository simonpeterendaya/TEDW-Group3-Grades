-- SESSION 2, task 1b: CDC with a change log (I, U, D ordered by lsn)
\set ON_ERROR_STOP on

CREATE TABLE IF NOT EXISTS audit.sales_changelog_watermark (
    pipeline_name   text PRIMARY KEY,
    last_lsn        bigint NOT NULL DEFAULT 0,
    updated_at      timestamptz NOT NULL DEFAULT now()
);

INSERT INTO audit.sales_changelog_watermark (pipeline_name, last_lsn)
VALUES ('campus_store_changelog', 0)
ON CONFLICT (pipeline_name) DO NOTHING;

CREATE TABLE IF NOT EXISTS audit.sales_deleted_keys (
    receipt_no      text NOT NULL,
    line_no         integer NOT NULL,
    deleted_lsn     bigint NOT NULL,
    deleted_at      timestamp NOT NULL,
    PRIMARY KEY (receipt_no, line_no)
);

-- Stage raw change log snapshot
DROP TABLE IF EXISTS stg.stg_sales_change_log;
CREATE TABLE stg.stg_sales_change_log AS
SELECT *, 'S2_CHANGELOG'::text AS batch_id, now() AS loaded_at
FROM src.sales_change_log;

DO $$
DECLARE
    v_last_lsn      bigint;
    v_new_last_lsn  bigint;
    v_events_read   bigint;
    v_cnt_i         bigint;
    v_cnt_u         bigint;
    v_cnt_d         bigint;
    rec             record;
    v_sold_at       timestamp;
    v_committed_at  timestamp;
    v_qty           integer;
    v_uprice        numeric(10,2);
    v_disc          numeric(10,2);
    v_total         numeric(12,2);
    v_date_key      integer;
    v_term_key      integer;
    v_branch_key    integer;
    v_product_key   integer;
    v_customer_key  integer;
BEGIN
    SELECT last_lsn INTO v_last_lsn
    FROM audit.sales_changelog_watermark
    WHERE pipeline_name = 'campus_store_changelog';

    -- Deduplicate at-least-once deliveries on lsn, keeping only lsn > last_lsn
    CREATE TEMP TABLE tmp_cl_events ON COMMIT DROP AS
    SELECT DISTINCT ON (TRIM(lsn)::bigint)
        TRIM(lsn)::bigint AS lsn_num,
        TRIM(xid)         AS xid,
        UPPER(TRIM(op))   AS op,
        TRIM(committed_at) AS committed_at,
        TRIM(receipt_no)  AS receipt_no,
        TRIM(line_no)::int AS line_no,
        sold_at, branch_code, product_code, customer_id,
        txn_type, quantity, unit_price, discount, line_total, payment_method
    FROM stg.stg_sales_change_log
    WHERE TRIM(lsn)::bigint > v_last_lsn
    ORDER BY TRIM(lsn)::bigint;

    SELECT COUNT(*),
           COUNT(*) FILTER (WHERE op = 'I'),
           COUNT(*) FILTER (WHERE op = 'U'),
           COUNT(*) FILTER (WHERE op = 'D'),
           COALESCE(MAX(lsn_num), v_last_lsn)
    INTO v_events_read, v_cnt_i, v_cnt_u, v_cnt_d, v_new_last_lsn
    FROM tmp_cl_events;

    IF v_events_read = 0 THEN
        RAISE NOTICE 'Change log CDC: 0 new events after lsn=% (idempotent rerun: nothing changed)', v_last_lsn;
        RETURN;
    END IF;

    -- Apply events strictly in lsn order
    FOR rec IN SELECT * FROM tmp_cl_events ORDER BY lsn_num LOOP
        v_committed_at := int.try_parse_sold_at(rec.committed_at);

        IF rec.op = 'D' THEN
            DELETE FROM mart.fct_sales
            WHERE receipt_no = rec.receipt_no AND line_no = rec.line_no;

            INSERT INTO audit.sales_deleted_keys (receipt_no, line_no, deleted_lsn, deleted_at)
            VALUES (rec.receipt_no, rec.line_no, rec.lsn_num, COALESCE(v_committed_at, now()::timestamp))
            ON CONFLICT (receipt_no, line_no) DO UPDATE
            SET deleted_lsn = EXCLUDED.deleted_lsn,
                deleted_at  = EXCLUDED.deleted_at;

        ELSIF rec.op IN ('I', 'U') THEN
            v_sold_at := int.try_parse_sold_at(rec.sold_at);
            v_qty     := CASE WHEN TRIM(COALESCE(rec.quantity, '')) ~ '^-?[0-9]+$' THEN TRIM(rec.quantity)::int ELSE NULL END;
            v_uprice  := CASE WHEN REGEXP_REPLACE(REGEXP_REPLACE(TRIM(COALESCE(rec.unit_price, '')), '^PHP\s*', '', 'i'), ',', '', 'g') ~ '^-?[0-9]+(\.[0-9]+)?$'
                              THEN REGEXP_REPLACE(REGEXP_REPLACE(TRIM(COALESCE(rec.unit_price, '')), '^PHP\s*', '', 'i'), ',', '', 'g')::numeric(10,2) ELSE NULL END;
            v_disc    := CASE WHEN TRIM(COALESCE(rec.discount, '')) = '' THEN 0.00::numeric(10,2)
                              WHEN REGEXP_REPLACE(REGEXP_REPLACE(TRIM(rec.discount), '^PHP\s*', '', 'i'), ',', '', 'g') ~ '^-?[0-9]+(\.[0-9]+)?$'
                              THEN REGEXP_REPLACE(REGEXP_REPLACE(TRIM(rec.discount), '^PHP\s*', '', 'i'), ',', '', 'g')::numeric(10,2) ELSE NULL END;
            v_total   := CASE WHEN REGEXP_REPLACE(REGEXP_REPLACE(TRIM(COALESCE(rec.line_total, '')), '^PHP\s*', '', 'i'), ',', '', 'g') ~ '^-?[0-9]+(\.[0-9]+)?$'
                              THEN REGEXP_REPLACE(REGEXP_REPLACE(TRIM(COALESCE(rec.line_total, '')), '^PHP\s*', '', 'i'), ',', '', 'g')::numeric(12,2) ELSE NULL END;

            SELECT dd.date_key, dd.term_key INTO v_date_key, v_term_key
            FROM shared.dim_date dd WHERE dd.full_date = v_sold_at::date;

            SELECT db.branch_key INTO v_branch_key
            FROM mart.dim_branch db WHERE db.branch_code = UPPER(TRIM(COALESCE(rec.branch_code, '')));

            SELECT dp.product_key INTO v_product_key
            FROM mart.dim_product dp
            WHERE dp.product_code = UPPER(TRIM(COALESCE(rec.product_code, '')))
              AND v_sold_at >= dp.valid_from AND v_sold_at < dp.valid_to;

            SELECT COALESCE(MAX(dc.customer_key), -1) INTO v_customer_key
            FROM mart.dim_customer dc
            WHERE dc.customer_id = NULLIF(UPPER(TRIM(COALESCE(rec.customer_id, ''))), '');

            IF v_sold_at IS NULL OR v_date_key IS NULL OR v_branch_key IS NULL OR v_product_key IS NULL
               OR UPPER(TRIM(COALESCE(rec.txn_type, ''))) NOT IN ('SALE', 'REFUND')
               OR v_qty IS NULL OR v_qty <= 0 OR v_uprice IS NULL OR v_disc IS NULL OR v_total IS NULL
               OR ABS((v_qty::numeric * v_uprice - v_disc) - v_total) > 0.01 THEN

                INSERT INTO rej.sales_rejected (
                    load_date, receipt_no, line_no, sold_at, branch_code, product_code,
                    customer_id, txn_type, quantity, unit_price, discount, line_total,
                    payment_method, updated_at, reject_reason
                )
                VALUES (
                    DATE '2026-05-15', rec.receipt_no, rec.line_no::text, rec.sold_at, rec.branch_code, rec.product_code,
                    rec.customer_id, rec.txn_type, rec.quantity, rec.unit_price, rec.discount, rec.line_total,
                    rec.payment_method, rec.committed_at, 'Invalid change-log event lsn=' || rec.lsn_num
                );
            ELSE
                -- If re-inserted after a prior delete, clear tombstone
                DELETE FROM audit.sales_deleted_keys
                WHERE receipt_no = rec.receipt_no AND line_no = rec.line_no;

                INSERT INTO mart.fct_sales (
                    receipt_no, line_no, date_key, term_key, branch_key, product_key, customer_key,
                    txn_type, payment_method, quantity, unit_price, discount_amount, line_amount,
                    sold_at, source_updated_at
                )
                VALUES (
                    rec.receipt_no, rec.line_no, v_date_key, v_term_key, v_branch_key, v_product_key, v_customer_key,
                    UPPER(TRIM(rec.txn_type)), NULLIF(UPPER(TRIM(COALESCE(rec.payment_method, ''))), ''),
                    v_qty, v_uprice, v_disc, v_total, v_sold_at, COALESCE(v_committed_at, v_sold_at)
                )
                ON CONFLICT (receipt_no, line_no) DO UPDATE
                SET date_key          = EXCLUDED.date_key,
                    term_key          = EXCLUDED.term_key,
                    branch_key        = EXCLUDED.branch_key,
                    product_key       = EXCLUDED.product_key,
                    customer_key      = EXCLUDED.customer_key,
                    txn_type          = EXCLUDED.txn_type,
                    payment_method    = EXCLUDED.payment_method,
                    quantity          = EXCLUDED.quantity,
                    unit_price        = EXCLUDED.unit_price,
                    discount_amount   = EXCLUDED.discount_amount,
                    line_amount       = EXCLUDED.line_amount,
                    sold_at           = EXCLUDED.sold_at,
                    source_updated_at = EXCLUDED.source_updated_at,
                    loaded_at         = now();
            END IF;
        END IF;
    END LOOP;

    UPDATE audit.sales_changelog_watermark
    SET last_lsn = v_new_last_lsn, updated_at = now()
    WHERE pipeline_name = 'campus_store_changelog';

    RAISE NOTICE 'Change log CDC complete: last_lsn % -> %, unique_events=%, I=%, U=%, D=%',
        v_last_lsn, v_new_last_lsn, v_events_read, v_cnt_i, v_cnt_u, v_cnt_d;
END $$;

-- Evidence 2.2: last_lsn, deleted keys verified absent from fct_sales, and current fact count
SELECT * FROM audit.sales_changelog_watermark;

SELECT dk.receipt_no, dk.line_no, dk.deleted_lsn,
       (SELECT COUNT(*) FROM mart.fct_sales f WHERE f.receipt_no = dk.receipt_no AND f.line_no = dk.line_no) AS rows_in_fct_sales
FROM audit.sales_deleted_keys dk
ORDER BY dk.deleted_lsn
LIMIT 5;

SELECT COUNT(*) AS fct_rows,
       SUM(CASE WHEN txn_type = 'SALE' THEN line_amount ELSE -line_amount END) AS fact_net_sales
FROM mart.fct_sales;