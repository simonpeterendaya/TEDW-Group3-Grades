-- SESSION 2, task 3: Late data and schema evolution (order_channel)
\set ON_ERROR_STOP on

-- ADR: order_channel is a transaction-level degenerate attribute, so it lives on mart.fct_sales.
-- Pre-upgrade rows remain NULL (do not guess historical values).
ALTER TABLE stg.stg_sales    ADD COLUMN IF NOT EXISTS order_channel text;
ALTER TABLE mart.fct_sales   ADD COLUMN IF NOT EXISTS order_channel text;

DO $$
DECLARE
    v_wm_before text;
    v_wm_after  text;
    v_load_date date;
    v_picked_up bigint;
BEGIN
    SELECT watermark_updated_at INTO v_wm_before
    FROM audit.sales_watermark
    WHERE pipeline_name = 'campus_store_sales';

    CREATE TEMP TABLE tmp_s5_raw ON COMMIT DROP AS
    SELECT
        receipt_no, line_no, sold_at, branch_code, product_code, customer_id,
        txn_type, quantity, unit_price, discount, line_total, payment_method,
        updated_at, order_channel
    FROM src.sales
    WHERE TRIM(COALESCE(updated_at, '')) > v_wm_before;

    SELECT COUNT(*) INTO v_picked_up FROM tmp_s5_raw;
    IF v_picked_up = 0 THEN
        RAISE NOTICE 'No new rows after watermark %', v_wm_before;
        RETURN;
    END IF;

    INSERT INTO stg.stg_sales (
        receipt_no, line_no, sold_at, branch_code, product_code, customer_id,
        txn_type, quantity, unit_price, discount, line_total, payment_method,
        updated_at, order_channel, batch_id, loaded_at
    )
    SELECT
        receipt_no, line_no, sold_at, branch_code, product_code, customer_id,
        txn_type, quantity, unit_price, discount, line_total, payment_method,
        updated_at, order_channel, 'S2_MAY19_UPGRADE', now()
    FROM tmp_s5_raw;

    CREATE TEMP TABLE tmp_s5_clean ON COMMIT DROP AS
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
            NULLIF(UPPER(TRIM(COALESCE(s.order_channel, ''))), '') AS channel_clean,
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
        FROM tmp_s5_raw s
    )
    SELECT *,
           ROW_NUMBER() OVER (PARTITION BY r_no_clean, l_no_clean ORDER BY updated_at_ts DESC NULLS LAST) AS rn
    FROM parsed
    WHERE r_no_clean <> '' AND l_no_clean ~ '^[0-9]+$';

    SELECT (MAX(sold_at_ts)::date + 1) INTO v_load_date FROM tmp_s5_clean WHERE sold_at_ts IS NOT NULL;
    v_load_date := COALESCE(v_load_date, DATE '2026-05-20');

    INSERT INTO mart.fct_sales (
        receipt_no, line_no, date_key, term_key, branch_key, product_key, customer_key,
        txn_type, payment_method, quantity, unit_price, discount_amount, line_amount,
        sold_at, source_updated_at, order_channel
    )
    SELECT
        d.r_no_clean,
        d.l_no_clean::int,
        dd.date_key,
        dd.term_key,
        db.branch_key,
        dp.product_key,
        COALESCE(dc.customer_key, -1),
        d.txn_clean,
        NULLIF(d.pay_clean, ''),
        d.qty_int,
        d.unit_price_num,
        d.discount_num,
        d.line_total_num,
        d.sold_at_ts,
        d.updated_at_ts,
        d.channel_clean
    FROM tmp_s5_clean d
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
      AND ABS((d.qty_int::numeric * d.unit_price_num - d.discount_num) - d.line_total_num) <= 0.01
      AND NOT EXISTS (
          SELECT 1 FROM audit.sales_deleted_keys dk
          WHERE dk.receipt_no = d.r_no_clean AND dk.line_no = d.l_no_clean::int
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
        order_channel     = EXCLUDED.order_channel,
        loaded_at         = now();

    SELECT MAX(TRIM(updated_at)) INTO v_wm_after FROM tmp_s5_raw;
    UPDATE audit.sales_watermark
    SET watermark_updated_at = v_wm_after, load_date = v_load_date, updated_at = now()
    WHERE pipeline_name = 'campus_store_sales';

    RAISE NOTICE 'May 19 upgrade + late sales loaded: picked_up=%, watermark % -> %', v_picked_up, v_wm_before, v_wm_after;
END $$;

-- Evidence 2.5: order_channel in staging and mart (old rows stay NULL and valid)
SELECT COALESCE(order_channel, '(PRE-UPGRADE NULL)') AS order_channel, COUNT(*) AS stg_rows
FROM stg.stg_sales
GROUP BY 1 ORDER BY 2 DESC;

SELECT COALESCE(order_channel, '(PRE-UPGRADE NULL)') AS order_channel, COUNT(*) AS fct_rows
FROM mart.fct_sales
GROUP BY 1 ORDER BY 2 DESC;

-- Evidence 2.4: Late sales (sold before May 15 price change, updated May 18-19) carry old dim_product price
SELECT
    fs.receipt_no, fs.line_no, fs.sold_at, fs.source_updated_at,
    dp.product_code, dp.product_key, dp.unit_price AS dim_unit_price,
    fs.unit_price AS sale_unit_price, dp.valid_from, dp.valid_to, dp.is_current
FROM mart.fct_sales fs
JOIN mart.dim_product dp ON dp.product_key = fs.product_key
WHERE fs.sold_at < TIMESTAMP '2026-05-15 06:00:00'
  AND fs.source_updated_at >= TIMESTAMP '2026-05-18 00:00:00'
ORDER BY fs.sold_at, fs.receipt_no;