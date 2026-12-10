-- SESSION 2, task 6: Analytical SQL (Q1 to Q6)                 Lead: Query Analyst
\set ON_ERROR_STOP on

-- ============================================================
-- Q1: Net sales per branch type, branch, and term (ROLLUP + subtotal check)
-- ============================================================
SELECT
    CASE WHEN GROUPING(db.branch_type) = 1 THEN 'ALL BRANCH TYPES' ELSE db.branch_type END AS branch_type,
    CASE WHEN GROUPING(db.branch_name) = 1 THEN 'ALL BRANCHES'     ELSE db.branch_name END AS branch_name,
    CASE WHEN GROUPING(dt.term_code)   = 1 THEN 'ALL TERMS'        ELSE dt.term_code   END AS term_code,
    SUM(v.net_sales) AS net_sales
FROM mart.v_net_sales v
JOIN mart.dim_branch db ON db.branch_key = v.branch_key
JOIN shared.dim_term dt ON dt.term_key   = v.term_key
GROUP BY ROLLUP (db.branch_type, db.branch_name, dt.term_code)
ORDER BY GROUPING(db.branch_type), db.branch_type,
         GROUPING(db.branch_name), db.branch_name,
         GROUPING(dt.term_code),   dt.term_code;

-- Q1 Subtotal-to-Grand-Total Check
WITH q1 AS (
    SELECT
        GROUPING(db.branch_type, db.branch_name, dt.term_code) AS gid,
        SUM(v.net_sales) AS net_sales
    FROM mart.v_net_sales v
    JOIN mart.dim_branch db ON db.branch_key = v.branch_key
    JOIN shared.dim_term dt ON dt.term_key   = v.term_key
    GROUP BY ROLLUP (db.branch_type, db.branch_name, dt.term_code)
)
SELECT
    SUM(net_sales) FILTER (WHERE gid = 0) AS detail_sum,
    SUM(net_sales) FILTER (WHERE gid = 1) AS branch_subtotal_sum,
    SUM(net_sales) FILTER (WHERE gid = 3) AS branch_type_subtotal_sum,
    SUM(net_sales) FILTER (WHERE gid = 7) AS grand_total,
    (SUM(net_sales) FILTER (WHERE gid = 0) = SUM(net_sales) FILTER (WHERE gid = 7)
     AND SUM(net_sales) FILTER (WHERE gid = 1) = SUM(net_sales) FILTER (WHERE gid = 7)
     AND SUM(net_sales) FILTER (WHERE gid = 3) = SUM(net_sales) FILTER (WHERE gid = 7)) AS all_levels_match
FROM q1;

-- ============================================================
-- Q2: Net sales across product category and customer type (CUBE + GROUPING + check)
-- ============================================================
SELECT
    CASE WHEN GROUPING(dp.category)      = 1 THEN 'ALL CATEGORIES'     ELSE dp.category      END AS category,
    CASE WHEN GROUPING(dc.customer_type) = 1 THEN 'ALL CUSTOMER TYPES' ELSE dc.customer_type END AS customer_type,
    GROUPING(dp.category, dc.customer_type) AS grouping_id,
    SUM(v.net_sales) AS net_sales
FROM mart.v_net_sales v
JOIN mart.dim_product  dp ON dp.product_key  = v.product_key
JOIN mart.dim_customer dc ON dc.customer_key = v.customer_key
GROUP BY CUBE (dp.category, dc.customer_type)
ORDER BY GROUPING(dp.category), dp.category,
         GROUPING(dc.customer_type), dc.customer_type;

-- Q2 Subtotal-to-Grand-Total Check
WITH q2 AS (
    SELECT
        GROUPING(dp.category, dc.customer_type) AS gid,
        SUM(v.net_sales) AS net_sales
    FROM mart.v_net_sales v
    JOIN mart.dim_product  dp ON dp.product_key  = v.product_key
    JOIN mart.dim_customer dc ON dc.customer_key = v.customer_key
    GROUP BY CUBE (dp.category, dc.customer_type)
)
SELECT
    SUM(net_sales) FILTER (WHERE gid = 0) AS detail_sum,
    SUM(net_sales) FILTER (WHERE gid = 1) AS category_subtotal_sum,
    SUM(net_sales) FILTER (WHERE gid = 2) AS customer_type_subtotal_sum,
    SUM(net_sales) FILTER (WHERE gid = 3) AS grand_total,
    (SUM(net_sales) FILTER (WHERE gid = 0) = SUM(net_sales) FILTER (WHERE gid = 3)
     AND SUM(net_sales) FILTER (WHERE gid = 1) = SUM(net_sales) FILTER (WHERE gid = 3)
     AND SUM(net_sales) FILTER (WHERE gid = 2) = SUM(net_sales) FILTER (WHERE gid = 3)) AS all_levels_match
FROM q2;

-- ============================================================
-- Q3: Top 5 products of each branch in each term by net sales
-- ============================================================
WITH ranked_products AS (
    SELECT
        db.branch_code,
        dt.term_code,
        dp.product_code,
        MAX(dp.product_name) AS product_name,
        SUM(v.net_sales)     AS net_sales,
        ROW_NUMBER() OVER (
            PARTITION BY db.branch_code, dt.term_code
            ORDER BY SUM(v.net_sales) DESC, dp.product_code
        ) AS sales_rank
    FROM mart.v_net_sales v
    JOIN mart.dim_branch  db ON db.branch_key  = v.branch_key
    JOIN shared.dim_term  dt ON dt.term_key    = v.term_key
    JOIN mart.dim_product dp ON dp.product_key = v.product_key
    GROUP BY db.branch_code, dt.term_code, dp.product_code
)
SELECT branch_code, term_code, sales_rank, product_code, product_name, net_sales
FROM ranked_products
WHERE sales_rank <= 5
ORDER BY branch_code, term_code, sales_rank;

-- ============================================================
-- Q4a: Monthly net sales, MoM change, and running total within term per branch
-- ============================================================
WITH monthly_branch AS (
    SELECT
        db.branch_code,
        dt.term_code,
        dd.year_month,
        SUM(v.net_sales) AS monthly_net_sales
    FROM mart.v_net_sales v
    JOIN mart.dim_branch db ON db.branch_key = v.branch_key
    JOIN shared.dim_term dt ON dt.term_key   = v.term_key
    JOIN shared.dim_date dd ON dd.date_key   = v.date_key
    GROUP BY db.branch_code, dt.term_code, dd.year_month
)
SELECT
    branch_code,
    term_code,
    year_month,
    monthly_net_sales,
    monthly_net_sales - LAG(monthly_net_sales) OVER (PARTITION BY branch_code ORDER BY year_month) AS mom_change,
    SUM(monthly_net_sales) OVER (
        PARTITION BY branch_code, term_code
        ORDER BY year_month
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS term_running_total
FROM monthly_branch
ORDER BY branch_code, year_month;

-- ============================================================
-- Q4b: Canteen 7-calendar-day moving average of recorded daily net sales.
-- Fill dates without recorded transactions with zero within each branch's
-- observed sales period. Missing feeds are not proof of zero actual sales.
-- First six dates use a partial window; show ten latest dates per canteen.
-- ============================================================
WITH canteen_daily AS (
    SELECT db.branch_code, dd.full_date, SUM(v.net_sales) AS daily_net_sales
    FROM mart.v_net_sales v
    JOIN mart.dim_branch db ON db.branch_key = v.branch_key
    JOIN shared.dim_date dd ON dd.date_key = v.date_key
    WHERE db.branch_type = 'CANTEEN'
    GROUP BY db.branch_code, dd.full_date
), bounds AS (
    SELECT branch_code, MIN(full_date) AS first_date, MAX(full_date) AS last_date
    FROM canteen_daily GROUP BY branch_code
), calendar_daily AS (
    SELECT b.branch_code, d.full_date,
           COALESCE(s.daily_net_sales, 0) AS daily_net_sales,
           (s.full_date IS NOT NULL) AS has_recorded_sales
    FROM bounds b
    JOIN shared.dim_date d ON d.full_date BETWEEN b.first_date AND b.last_date
    LEFT JOIN canteen_daily s ON s.branch_code = b.branch_code AND s.full_date = d.full_date
), averages AS (
    SELECT branch_code, full_date, daily_net_sales, has_recorded_sales,
           ROUND(AVG(daily_net_sales) OVER w, 2) AS moving_avg_7d,
           COUNT(*) OVER w AS days_in_window,
           ROW_NUMBER() OVER (PARTITION BY branch_code ORDER BY full_date DESC) AS latest_rank
    FROM calendar_daily
    WINDOW w AS (PARTITION BY branch_code ORDER BY full_date ROWS BETWEEN 6 PRECEDING AND CURRENT ROW)
)
SELECT branch_code, full_date, daily_net_sales, has_recorded_sales, moving_avg_7d, days_in_window
FROM averages
WHERE latest_rank <= 10
ORDER BY branch_code, full_date DESC;
-- ============================================================
-- Q5a: Do canteen sales rise in exam weeks? (Exam vs non-exam avg daily net sales)
-- ============================================================
WITH canteen_day_totals AS (
    SELECT
        dd.full_date,
        dd.is_exam_week,
        SUM(v.net_sales) AS daily_canteen_net_sales
    FROM mart.v_net_sales v
    JOIN mart.dim_branch db ON db.branch_key = v.branch_key
    JOIN shared.dim_date dd ON dd.date_key   = v.date_key
    WHERE db.branch_type = 'CANTEEN'
    GROUP BY dd.full_date, dd.is_exam_week
)
SELECT
    CASE WHEN is_exam_week THEN 'Exam Weeks' ELSE 'Non-Exam Weeks' END AS period_type,
    COUNT(*) AS selling_days,
    ROUND(AVG(daily_canteen_net_sales), 2) AS avg_daily_net_sales,
    SUM(daily_canteen_net_sales)           AS total_net_sales
FROM canteen_day_totals
GROUP BY is_exam_week
ORDER BY is_exam_week DESC;

-- ============================================================
-- Q5b: Which colleges' students spend the most per buyer?
-- ============================================================
SELECT
    col.college_code,
    col.college_name,
    COUNT(DISTINCT dc.customer_key) AS student_buyers,
    SUM(v.net_sales)                AS total_net_sales,
    ROUND(SUM(v.net_sales) / NULLIF(COUNT(DISTINCT dc.customer_key), 0), 2) AS avg_spend_per_buyer
FROM mart.v_net_sales v
JOIN mart.dim_customer dc  ON dc.customer_key = v.customer_key
JOIN shared.dim_student ds ON ds.student_id   = dc.student_id AND ds.is_current
JOIN shared.dim_program pr ON pr.program_key  = ds.program_key
JOIN shared.dim_college col ON col.college_key = pr.college_key
GROUP BY col.college_code, col.college_name
ORDER BY avg_spend_per_buyer DESC;

-- ============================================================
-- Q6: Price change of May 15, 2026 — units sold & net sales at old vs new price
-- ============================================================
WITH changed_products AS (
    SELECT product_code
    FROM mart.dim_product
    GROUP BY product_code
    HAVING COUNT(*) > 1
)
SELECT
    dp.product_code,
    dp.product_name,
    CASE WHEN dp.is_current THEN 'NEW PRICE' ELSE 'OLD PRICE' END AS price_period,
    dp.unit_price,
    dp.valid_from,
    dp.valid_to,
    SUM(v.net_units) AS net_units_sold,
    SUM(v.net_sales) AS net_sales
FROM mart.v_net_sales v
JOIN mart.dim_product dp ON dp.product_key = v.product_key
JOIN changed_products cp ON cp.product_code = dp.product_code
GROUP BY dp.product_code, dp.product_name, dp.is_current, dp.unit_price, dp.valid_from, dp.valid_to
ORDER BY dp.product_code, dp.valid_from;

-- ============================================================
-- Performance Tuner (Evidence 2.12): EXPLAIN before & after summary table
-- ============================================================
DROP MATERIALIZED VIEW IF EXISTS mart.mv_daily_branch_sales;

-- BEFORE: querying mart.v_net_sales + joins
EXPLAIN (ANALYZE, BUFFERS)
SELECT db.branch_code, dd.full_date, SUM(v.net_sales) AS daily_net_sales
FROM mart.v_net_sales v
JOIN mart.dim_branch db ON db.branch_key = v.branch_key
JOIN shared.dim_date dd ON dd.date_key   = v.date_key
WHERE db.branch_type = 'CANTEEN'
GROUP BY db.branch_code, dd.full_date;

-- Create summary table (materialized view)
CREATE MATERIALIZED VIEW mart.mv_daily_branch_sales AS
SELECT db.branch_code, db.branch_type, dd.full_date, SUM(v.net_sales) AS daily_net_sales
FROM mart.v_net_sales v
JOIN mart.dim_branch db ON db.branch_key = v.branch_key
JOIN shared.dim_date dd ON dd.date_key   = v.date_key
GROUP BY db.branch_code, db.branch_type, dd.full_date;
ANALYZE mart.mv_daily_branch_sales;

-- AFTER: querying the summary table
EXPLAIN (ANALYZE, BUFFERS)
SELECT branch_code, full_date, daily_net_sales
FROM mart.mv_daily_branch_sales
WHERE branch_type = 'CANTEEN';
