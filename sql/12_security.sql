\set ON_ERROR_STOP on

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM pg_roles
        WHERE rolname = 'tedw_dean_ccs'
    ) THEN
        CREATE ROLE tedw_dean_ccs
        LOGIN
        NOSUPERUSER
        NOCREATEDB
        NOCREATEROLE
        NOINHERIT
        NOBYPASSRLS;
    END IF;
END
$$;

GRANT CONNECT ON DATABASE :"DBNAME" TO tedw_dean_ccs;

GRANT USAGE ON SCHEMA mart, shared
TO tedw_dean_ccs;

GRANT SELECT ON mart.fct_grade
TO tedw_dean_ccs;

GRANT SELECT ON
    shared.dim_course,
    shared.dim_college,
    shared.dim_term
TO tedw_dean_ccs;

GRANT SELECT ON mart.v_failure_rate
TO tedw_dean_ccs;

ALTER TABLE mart.fct_grade
ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS dean_ccs_only
ON mart.fct_grade;

CREATE POLICY dean_ccs_only
ON mart.fct_grade
FOR SELECT
TO tedw_dean_ccs

USING (
    EXISTS (
        SELECT 1
        FROM shared.dim_course c
        JOIN shared.dim_college co
            ON c.college_key = co.college_key
        WHERE c.course_key = fct_grade.course_key
          AND co.college_code = 'CCS'
    )
);

SELECT
    rolname,
    rolcanlogin,
    rolsuper,
    rolbypassrls
FROM pg_roles
WHERE rolname = 'tedw_dean_ccs';

SELECT
    policyname,
    roles,
    cmd
FROM pg_policies
WHERE schemaname = 'mart'
  AND tablename = 'fct_grade';


