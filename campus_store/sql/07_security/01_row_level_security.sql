-- SESSION 3, task 1: Row-level security                        Lead: Data Steward
\set ON_ERROR_STOP on

-- 1. Mapping table: links any branch manager role to their assigned branch_code
CREATE TABLE IF NOT EXISTS audit.branch_manager_access (
    role_name   text PRIMARY KEY,
    branch_code text NOT NULL REFERENCES mart.dim_branch (branch_code)
);

-- 2. Create group role and managers without embedded passwords. Set local passwords interactively with psql \password; existing passwords are not changed.
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'campus_branch_manager') THEN
        CREATE ROLE campus_branch_manager NOLOGIN NOBYPASSRLS;
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'mgr_bks_main') THEN
        CREATE ROLE mgr_bks_main LOGIN NOBYPASSRLS;
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'mgr_cnt_tyk') THEN
        CREATE ROLE mgr_cnt_tyk LOGIN NOBYPASSRLS;
    END IF;
END;
$$;

GRANT campus_branch_manager TO mgr_bks_main;
GRANT campus_branch_manager TO mgr_cnt_tyk;

-- Assign each manager to their branch
INSERT INTO audit.branch_manager_access (role_name, branch_code)
VALUES
    ('mgr_bks_main', 'BKS-MAIN'),
    ('mgr_cnt_tyk',  'CNT-TYK')
ON CONFLICT (role_name) DO UPDATE
SET branch_code = EXCLUDED.branch_code;

-- 3. Least-privilege read grants on mart, shared, and mapping table
GRANT USAGE ON SCHEMA mart, shared, audit TO campus_branch_manager;

GRANT SELECT ON
    mart.fct_sales,
    mart.v_net_sales,
    mart.dim_branch,
    mart.dim_product,
    mart.dim_customer
TO campus_branch_manager;

GRANT SELECT ON
    shared.dim_date,
    shared.dim_term,
    shared.dim_college,
    shared.dim_program,
    shared.dim_student
TO campus_branch_manager;

GRANT SELECT ON audit.branch_manager_access TO campus_branch_manager;

-- 4. Enable RLS and attach ONE dynamic policy that works for any branch
ALTER TABLE mart.fct_sales ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS branch_manager_isolation ON mart.fct_sales;
CREATE POLICY branch_manager_isolation ON mart.fct_sales
    FOR SELECT
    TO campus_branch_manager
    USING (
        branch_key IN (
            SELECT db.branch_key
            FROM mart.dim_branch db
            JOIN audit.branch_manager_access bma
              ON bma.branch_code = db.branch_code
            WHERE bma.role_name = current_user
        )
    );

-- ============================================================
-- 5. VERIFICATION (Evidence 3.1): Owner vs Branch Managers
-- ============================================================
RESET ROLE;
SELECT current_user AS running_as, db.branch_code, COUNT(*) AS rows_visible, SUM(v.net_sales) AS net_sales
FROM mart.v_net_sales v
JOIN mart.dim_branch db ON db.branch_key = v.branch_key
GROUP BY db.branch_code
ORDER BY db.branch_code;

SET ROLE mgr_bks_main;
SELECT current_user AS running_as, db.branch_code, COUNT(*) AS rows_visible, SUM(v.net_sales) AS net_sales
FROM mart.v_net_sales v
JOIN mart.dim_branch db ON db.branch_key = v.branch_key
GROUP BY db.branch_code
ORDER BY db.branch_code;

SET ROLE mgr_cnt_tyk;
SELECT current_user AS running_as, db.branch_code, COUNT(*) AS rows_visible, SUM(v.net_sales) AS net_sales
FROM mart.v_net_sales v
JOIN mart.dim_branch db ON db.branch_key = v.branch_key
GROUP BY db.branch_code
ORDER BY db.branch_code;

RESET ROLE;
