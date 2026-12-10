-- SESSION 2, task 2: SCD Type 2 on product price
\set ON_ERROR_STOP on

-- Restage src.products without dropping dependent views
TRUNCATE TABLE stg.stg_products;
INSERT INTO stg.stg_products
SELECT *, 'S2_MAY15_PRICE'::text AS batch_id, now() AS loaded_at
FROM src.products;

-- 1. Type 1 overwrite for name/category changes when unit_price is unchanged
UPDATE mart.dim_product dp
SET product_name = p.product_name,
    category     = p.category
FROM int.int_products_clean p
WHERE dp.product_code = p.product_code
  AND dp.is_current = true
  AND dp.unit_price = p.unit_price
  AND (dp.product_name IS DISTINCT FROM p.product_name OR dp.category IS DISTINCT FROM p.category);

-- 2. Type 2: close current row where unit_price changed
UPDATE mart.dim_product dp
SET valid_to   = p.updated_at,
    is_current = false
FROM int.int_products_clean p
WHERE dp.product_code = p.product_code
  AND dp.is_current = true
  AND dp.unit_price <> p.unit_price
  AND p.updated_at > dp.valid_from;

-- 3. Type 2: insert new price version for changed products
INSERT INTO mart.dim_product (
    product_code, product_name, category, unit_price, valid_from, valid_to, is_current
)
SELECT
    p.product_code,
    p.product_name,
    p.category,
    p.unit_price,
    p.updated_at AS valid_from,
    TIMESTAMP '9999-12-31 23:59:59' AS valid_to,
    true AS is_current
FROM int.int_products_clean p
WHERE EXISTS (
    SELECT 1 FROM mart.dim_product dp
    WHERE dp.product_code = p.product_code AND dp.is_current = false
)
  AND NOT EXISTS (
    SELECT 1 FROM mart.dim_product dp
    WHERE dp.product_code = p.product_code AND dp.is_current = true
);

-- 4. Insert brand-new products added in file 04
INSERT INTO mart.dim_product (
    product_code, product_name, category, unit_price, valid_from, valid_to, is_current
)
SELECT
    p.product_code,
    p.product_name,
    p.category,
    p.unit_price,
    TIMESTAMP '1900-01-01 00:00:00' AS valid_from,
    TIMESTAMP '9999-12-31 23:59:59' AS valid_to,
    true AS is_current
FROM int.int_products_clean p
WHERE NOT EXISTS (
    SELECT 1 FROM mart.dim_product dp
    WHERE dp.product_code = p.product_code
);

-- Show all versioned products (Evidence 2.3)
SELECT product_key, product_code, product_name, unit_price, valid_from, valid_to, is_current
FROM mart.dim_product
WHERE product_code IN (
    SELECT product_code FROM mart.dim_product GROUP BY product_code HAVING COUNT(*) > 1
)
ORDER BY product_code, valid_from;