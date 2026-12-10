-- SESSION 2, task 1a: CDC with a watermark
\set ON_ERROR_STOP on

SELECT 'BEFORE' AS stage, pipeline_name, watermark_updated_at, load_date
FROM audit.sales_watermark
WHERE pipeline_name = 'campus_store_sales';

SELECT 'BEFORE' AS stage, receipt_no, line_no, quantity, discount_amount, line_amount, source_updated_at
FROM mart.fct_sales
WHERE receipt_no = 'CNT-TYK-20260427-0006' AND line_no = 1;

DO $$
DECLARE
    v_wm_before       text;
    v_wm_after        text;
    v_load_date       date;
    v_rows_picked_up  bigint;
    v_rows_inserted   bigint;
    v_rows_updated    bigint;
    v_rows_rejected   bigint;
BEGIN
    SELECT watermark_updated_at
    INTO v_wm_before
    FROM audit.sales_watermark
    WHERE pipeline_name = 'campus_store_sales';

    CREATE TEMP TABLE tmp_wm_raw ON COMMIT DROP AS
    SELECT
        receipt_no, line_no, sold_at, branch_code, product_code, customer_id,
        txn_type, quantity, unit_price, discount, line_total, payment_method, updated_at
    FROM src.sales
    WHERE TRIM(COALESCE(updated_at, '')) > v_wm_before;

    SELECT COUNT(*) INTO v_rows_picked_up FROM tmp_wm_raw;

    IF v_rows_picked_up = 0 THEN
        RAISE NOTICE 'Watermark load: 0 new rows after %', v_wm_before;
        RETURN;
    END IF;

    INSERT INTO stg.stg_sales (
        receipt_no, line_no, sold_at, branch_code, product_code, customer_id,
        txn_type, quantity, unit_price, discount, line_total, payment_method,
        updated_at, batch_id, loaded_at
    )
    SELECT
        receipt_no, line_no, sold_at, branch_code, product_code, customer_id,
        txn_type, quantity, unit_price, discount, line_total, payment_method,
        updated_at, 'S2_WM_' || TO_CHAR(now(), 'YYYYMMDDHH24MISS'), now()
    FROM tmp_wm_raw;

    CREATE TEMP TABLE tmp_wm_clean ON COMMIT DROP AS
    WITH parsed AS (
        SELECT
            s.*,
            TRIM(s.receipt_no) AS r_no_clean,
            TRIM(s.line_no)    AS l_no_clean,
            UPPER(TRIM(COALESCE(s.branch_code, '')))    AS b_code_clean,
            UPPER(TRIM(COALESCE(s.product_code, '')))   AS p_code_clean,
            NULLIF(UPPER(TRIM(COALESCE(s.customer_id, ''))), '') AS c_id_clean,
            UPPER(TRIM(COALESCE(s.txn_type, '')))       AS txn_clean,
            UPPER(TRIM(COALESCE(s.payment_method, ''))) AS pay_clean,
            int.try_parse_sold_at(s.sold_at)            AS sold_at_ts,
            CASE WHEN TRIM(COALESCE(s.quantity, '')) ~ '^-?[0-9]+$' THEN TRIM(s.quantity)::int ELSE NULL END AS qty_int,
            CASE WHEN REGEXP_REPLACE(REGEXP_REPLACE(TRIM(COALESCE(s.unit_price, '')), '^PHP\s*', '', 'i'), ',', '', 'g') ~ '^-?[0-9]+(\.[0-9]+)?$'
                 THEN REGEXP_REPLACE(REGEXP_REPLACE(TRIM(COALESCE(s.unit_price, '')), '^PHP\s*', '', 'i'), ',', '', 'g')::numeric(10,2) ELSE NULL END AS unit_price_num,
            CASE WHEN TRIM(COALESCE(s.discount, '')) = '' THEN 0.00::numeric(10,2)
                 WHEN REGEXP_REPLACE(REGEXP_REPLACE(TRIM(s.discount), '^PHP\s*', '', 'i'), ',', '', 'g') ~ '^-?[0-9]+(\.[0-9]+)?$'
                 THEN REGEXP_REPLACE(REGEXP_REPLACE(TRIM(s.discount), '^PHP\s*', '', 'i'), ',', '', 'g')::numeric(10,2) ELSE NULL END AS discount_num,
            CASE WHEN REGEXP_REPLACE(REGEXP_REPLACE(TRIM(COALESCE(s.line_total, '')), '^PHP\s*', '', 'i'), ',', '', 'g') ~ '^-?[0-9]+(\.[0-9]+)?$'
                 THEN REGEXP_REPLACE(REGEXP_REPLACE(TRIM(COALESCE(s.line_total, '')), '^PHP\s*', '', 'i'), ',', '', 'g')::numeric(12,2) ELSE NULL END AS line_total_num,
            int.try_parse_sold_at(s.updated_at)         AS updated_at_ts
        FROM tmp_wm_raw s
    )
    SELECT *,
           ROW_NUMBER() OVER (PARTITION BY r_no_clean, l_no_clean ORDER BY updated_at_ts DESC NULLS LAST) AS rn
    FROM parsed
    WHERE r_no_clean <> '' AND l_no_clean ~ '^[0-9]+$';

    SELECT (MAX(sold_at_ts)::date + 1) INTO v_load_date FROM tmp_wm_clean WHERE sold_at_ts IS NOT NULL;
    v_load_date := COALESCE(v_load_date, CURRENT_DATE);

    INSERT INTO rej.sales_rejected (
        load_date, receipt_no, line_no, sold_at, branch_code, product_code,
        customer_id, txn_type, quantity, unit_price, discount, line_total,
        payment_method, updated_at, reject_reason
    )
    SELECT
        v_load_date,
        d.receipt_no, d.line_no, d.sold_at, d.branch_code, d.product_code,
        d.customer_id, d.txn_type, d.quantity, d.unit_price, d.discount, d.line_total,
        d.payment_method, d.updated_at,
        CASE
            WHEN d.sold_at_ts IS NULL THEN 'Unparseable or invalid sold_at timestamp'
            WHEN d.b_code_clean NOT IN (SELECT branch_code FROM mart.dim_branch) THEN 'Unknown branch_code: ' || d.b_code_clean
            WHEN d.p_code_clean NOT IN (SELECT product_code FROM mart.dim_product) THEN 'Unknown product_code: ' || d.p_code_clean
            WHEN d.txn_clean NOT IN ('SALE', 'REFUND') THEN 'Invalid txn_type: ' || d.txn_clean
            WHEN d.qty_int IS NULL OR d.qty_int <= 0 THEN 'Quantity must be a positive integer (> 0)'
            WHEN d.unit_price_num IS NULL OR d.unit_price_num < 0 THEN 'Invalid or negative unit_price'
            WHEN d.discount_num IS NULL OR d.discount_num < 0 THEN 'Invalid or negative discount'
            WHEN d.line_total_num IS NULL OR ABS((d.qty_int::numeric * d.unit_price_num - d.discount_num) - d.line_total_num) > 0.01
                THEN 'line_total does not equal quantity * unit_price - discount'
            ELSE 'Other validation error'
        END
    FROM tmp_wm_clean d
    WHERE d.rn = 1
      AND (
          d.sold_at_ts IS NULL
          OR d.b_code_clean NOT IN (SELECT branch_code FROM mart.dim_branch)
          OR d.p_code_clean NOT IN (SELECT product_code FROM mart.dim_product)
          OR d.txn_clean NOT IN ('SALE', 'REFUND')
          OR d.qty_int IS NULL OR d.qty_int <= 0
          OR d.unit_price_num IS NULL OR d.unit_price_num < 0
          OR d.discount_num IS NULL OR d.discount_num < 0
          OR d.line_total_num IS NULL OR ABS((d.qty_int::numeric * d.unit_price_num - d.discount_num) - d.line_total_num) > 0.01
      );
    GET DIAGNOSTICS v_rows_rejected = ROW_COUNT;

    CREATE TEMP TABLE tmp_wm_valid ON COMMIT DROP AS
    SELECT
        d.r_no_clean AS receipt_no,
        d.l_no_clean::int AS line_no,
        dd.date_key,
        dd.term_key,
        db.branch_key,
        dp.product_key,
        COALESCE(dc.customer_key, -1) AS customer_key,
        d.txn_clean AS txn_type,
        NULLIF(d.pay_clean, '') AS payment_method,
        d.qty_int AS quantity,
        d.unit_price_num AS unit_price,
        d.discount_num AS discount_amount,
        d.line_total_num AS line_amount,
        d.sold_at_ts AS sold_at,
        d.updated_at_ts AS source_updated_at
    FROM tmp_wm_clean d
    JOIN shared.dim_date dd ON dd.full_date = d.sold_at_ts::date
    JOIN mart.dim_branch db ON db.branch_code = d.b_code_clean
    JOIN mart.dim_product dp
      ON dp.product_code = d.p_code_clean
     AND d.sold_at_ts >= dp.valid_from
     AND d.sold_at_ts <  dp.valid_to
    LEFT JOIN mart.dim_customer dc ON dc.customer_id = d.c_id_clean
    WHERE d.rn = 1
      AND d.sold_at_ts IS NOT NULL
      AND d.txn_clean IN ('SALE', 'REFUND')
      AND d.qty_int > 0
      AND d.unit_price_num >= 0
      AND d.discount_num >= 0
      AND ABS((d.qty_int::numeric * d.unit_price_num - d.discount_num) - d.line_total_num) <= 0.01;

    SELECT COUNT(*) INTO v_rows_updated
    FROM tmp_wm_valid v
    JOIN mart.fct_sales f ON f.receipt_no = v.receipt_no AND f.line_no = v.line_no;

    SELECT COUNT(*) INTO v_rows_inserted
    FROM tmp_wm_valid v
    LEFT JOIN mart.fct_sales f ON f.receipt_no = v.receipt_no AND f.line_no = v.line_no
    WHERE f.sales_key IS NULL;

    INSERT INTO mart.fct_sales (
        receipt_no, line_no, date_key, term_key, branch_key, product_key, customer_key,
        txn_type, payment_method, quantity, unit_price, discount_amount, line_amount,
        sold_at, source_updated_at
    )
    SELECT
        receipt_no, line_no, date_key, term_key, branch_key, product_key, customer_key,
        txn_type, payment_method, quantity, unit_price, discount_amount, line_amount,
        sold_at, source_updated_at
    FROM tmp_wm_valid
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

    SELECT MAX(TRIM(updated_at)) INTO v_wm_after FROM tmp_wm_raw;

    UPDATE audit.sales_watermark
    SET watermark_updated_at = v_wm_after,
        load_date            = v_load_date,
        updated_at           = now()
    WHERE pipeline_name = 'campus_store_sales';

    RAISE NOTICE 'Watermark CDC complete: before=%, after=%, picked_up=%, inserted=%, updated=%, rejected=%',
        v_wm_before, v_wm_after, v_rows_picked_up, v_rows_inserted, v_rows_updated, v_rows_rejected;
END;
$$;

SELECT 'AFTER' AS stage, pipeline_name, watermark_updated_at, load_date
FROM audit.sales_watermark
WHERE pipeline_name = 'campus_store_sales';

SELECT 'AFTER' AS stage, receipt_no, line_no, quantity, discount_amount, line_amount, source_updated_at
FROM mart.fct_sales
WHERE receipt_no = 'CNT-TYK-20260427-0006' AND line_no = 1;

SELECT
    COUNT(*) AS fct_rows,
    SUM(CASE WHEN txn_type = 'SALE' THEN line_amount ELSE 0 END)   AS fact_sale_pesos,
    SUM(CASE WHEN txn_type = 'REFUND' THEN line_amount ELSE 0 END) AS fact_refund_pesos,
    SUM(CASE WHEN txn_type = 'SALE' THEN line_amount ELSE -line_amount END) AS fact_net_sales
FROM mart.fct_sales;