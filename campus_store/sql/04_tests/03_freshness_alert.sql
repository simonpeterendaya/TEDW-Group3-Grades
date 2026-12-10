-- SESSION 1, task 6: Freshness alert (load_date = 2026-05-01)
\set ON_ERROR_STOP on

SELECT
    db.branch_code,
    db.branch_name,
    MAX(fs.sold_at::date)                        AS newest_sale_date,
    DATE '2026-05-01'                            AS load_date,
    (DATE '2026-05-01' - MAX(fs.sold_at::date))  AS days_behind,
    CASE
        WHEN MAX(fs.sold_at::date) IS NULL OR (DATE '2026-05-01' - MAX(fs.sold_at::date)) > 2
            THEN 'STALE'
        ELSE 'FRESH'
    END AS feed_status
FROM mart.dim_branch db
LEFT JOIN mart.fct_sales fs
  ON fs.branch_key = db.branch_key
GROUP BY db.branch_code, db.branch_name
ORDER BY days_behind DESC NULLS FIRST;

DO $$
DECLARE
    v_stale_summary text;
BEGIN
    SELECT STRING_AGG(
        branch_code || ' (newest=' || COALESCE(newest_sale_date::text, 'NONE') || ', ' || COALESCE(days_behind::text, 'N/A') || ' days behind)',
        '; '
    )
    INTO v_stale_summary
    FROM (
        SELECT
            db.branch_code,
            MAX(fs.sold_at::date) AS newest_sale_date,
            (DATE '2026-05-01' - MAX(fs.sold_at::date)) AS days_behind
        FROM mart.dim_branch db
        LEFT JOIN mart.fct_sales fs
          ON fs.branch_key = db.branch_key
        GROUP BY db.branch_code
    ) b
    WHERE newest_sale_date IS NULL OR days_behind > 2;

    IF v_stale_summary IS NOT NULL THEN
        RAISE WARNING 'STALE BRANCH FEED ALERT as of 2026-05-01: %', v_stale_summary;
    ELSE
        RAISE NOTICE 'All branches are fresh within 2 days of 2026-05-01.';
    END IF;
END $$;