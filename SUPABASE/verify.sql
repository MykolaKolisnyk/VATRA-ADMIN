-- Read-only checks. Safe before and after install.sql; does not expose any key or user UUID.
with tables as (
 select name,to_regclass('admin_private.'||name) as oid
 from (values ('admin_staff'),('admin_audit')) t(name)
), functions as (
 select name,to_regprocedure(signature) as oid
 from (values ('admin_unlock','public.admin_unlock(text)'),('admin_lock','public.admin_lock()'),('admin_read','public.admin_read(text,text,text,integer)'),('admin_mutate','public.admin_mutate(text,text,text,text)')) f(name,signature)
)
select 'table: '||name as check_name,
 case when oid is null then 'NOT INSTALLED'
 when not (select relrowsecurity from pg_class where pg_class.oid=tables.oid) then 'FAIL: RLS disabled'
 when has_table_privilege('anon',oid,'SELECT,INSERT,UPDATE,DELETE') or has_table_privilege('authenticated',oid,'SELECT,INSERT,UPDATE,DELETE') then 'FAIL: direct access'
 else 'OK' end as status from tables
union all
select 'RPC: '||name,case when oid is null then 'NOT INSTALLED'
 when has_function_privilege('anon',oid,'EXECUTE') then 'FAIL: anonymous access'
 when not has_function_privilege('authenticated',oid,'EXECUTE') then 'FAIL: missing caller grant'
 when (select prosecdef from pg_proc where pg_proc.oid=functions.oid) then 'FAIL: public definer'
 else 'OK' end from functions
union all
select 'private schema',case when to_regnamespace('admin_private') is null then 'NOT INSTALLED'
 when has_schema_privilege('anon',to_regnamespace('admin_private'),'USAGE') then 'FAIL: anonymous schema access' else 'OK' end
union all
select 'pgcrypto',case when exists(select 1 from pg_extension e join pg_namespace n on n.oid=e.extnamespace where e.extname='pgcrypto' and n.nspname='extensions') then 'OK' else 'FAIL: pgcrypto missing' end
union all
select 'technical Auth account',case when (select count(*) from auth.users where lower(email)='admin@vatra.example' and email_confirmed_at is not null and deleted_at is null and (banned_until is null or banned_until<=now()))=1 then 'OK' else 'NOT CONFIGURED' end
union all
select 'service identity isolation',case when exists(select 1 from auth.users u where lower(u.email)='admin@vatra.example' and u.raw_app_meta_data->'vatra_service_account'='true'::jsonb and not exists(select 1 from public.accounts a where a.user_id=u.id)) then 'OK' else 'FAIL: service identity not isolated' end;
-- After installation and owner.sql, run separately:
-- select count(*)=1 as owner_ready from admin_private.admin_staff s join auth.users u on u.id=s.user_id where s.role='owner' and s.key_hash is null and lower(u.email)='admin@vatra.example' and u.email_confirmed_at is not null and u.deleted_at is null;
-- These catalog checks are not a substitute for the behavioral tests in STAGING.md.
