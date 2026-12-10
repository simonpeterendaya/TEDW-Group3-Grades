-- Read-only evidence for the actual role memberships and privileges.
\set ON_ERROR_STOP on
SELECT r.rolname AS member, g.rolname AS granted_role, m.admin_option
FROM pg_auth_members m JOIN pg_roles r ON r.oid=m.member JOIN pg_roles g ON g.oid=m.roleid
WHERE r.rolname IN ('mgr_bks_main','mgr_cnt_tyk') AND g.rolname='campus_branch_manager'
ORDER BY r.rolname;
SELECT grantee, table_schema, table_name, privilege_type
FROM information_schema.role_table_grants
WHERE grantee='campus_branch_manager' AND table_schema IN ('mart','shared','audit')
ORDER BY table_schema, table_name, privilege_type;
SELECT r.rolname, has_table_privilege(r.rolname,'mart.fct_sales','SELECT') AS fact_select,
       has_table_privilege(r.rolname,'mart.fct_sales','INSERT') AS fact_insert,
       has_table_privilege(r.rolname,'mart.fct_sales','UPDATE') AS fact_update,
       has_table_privilege(r.rolname,'mart.fct_sales','DELETE') AS fact_delete,
       has_table_privilege(r.rolname,'mart.mv_daily_branch_sales','SELECT') AS unrestricted_summary_select,
       r.rolsuper, r.rolbypassrls
FROM pg_roles r WHERE r.rolname IN ('mgr_bks_main','mgr_cnt_tyk') ORDER BY r.rolname;
SELECT policyname, roles, cmd, qual FROM pg_policies WHERE schemaname='mart' AND tablename='fct_sales';
SELECT relname, relrowsecurity, reloptions FROM pg_class WHERE oid IN ('mart.fct_sales'::regclass,'mart.v_net_sales'::regclass);
