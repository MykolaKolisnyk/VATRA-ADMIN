-- Read-only checks. Safe before and after install.sql; does not expose any key or user UUID.
with tables as (
 select name,to_regclass(name) as oid
 from (values ('admin_private.admin_staff'),('admin_private.admin_audit'),('admin_private.account_restrictions'),('public.verification_requests')) t(name)
), functions as (
 select name,to_regprocedure(signature) as oid
 from (values ('admin_unlock','public.admin_unlock(text)'),('admin_lock','public.admin_lock()'),('admin_read','public.admin_read(text,text,text,integer)'),('admin_mutate','public.admin_mutate(text,text,text,text)'),('my_restriction','public.my_restriction()'),('verification_state','public.verification_state()'),('verification_submit','public.verification_submit(text)')) f(name,signature)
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
select 'service identity isolation',case when exists(select 1 from auth.users u where lower(u.email)='admin@vatra.example' and u.raw_app_meta_data->'vatra_service_account'='true'::jsonb and not exists(select 1 from public.accounts a where a.user_id=u.id)) then 'OK' else 'FAIL: service identity not isolated' end 
union all
select 'session column',case when exists(select 1 from pg_attribute where attrelid=to_regclass('admin_private.admin_staff') and attname='unlocked_session-id' and not attisdropped) then 'OK' else 'FAIL: old schema' end
union all
select 'restriction notice columns',case when (select count(*) from pg_attribute where attrelid=to_regclass('admin_private.account_restrictions') and attname in ('notice_window-at','notice_used-sent-at') and not attisdropped)=2 then 'OK' else 'FAIL: old schema' end
union all
select 'staff private helpers',case when (select count(*) from pg_proc p where p.pronamespace=to_regnamespace('admin_private') and p.proname in ('current_staff','require_staff') and p.prosecdef and not has_function_privilege('anon',p.oid,'EXECUTE') and not has_function_privilege('authenticated',p.oid,'EXECUTE'))=2 then 'OK' else 'FAIL: helper permissions' end
union all
select 'report evidence policy',case
 when (select count(*) from pg_policies where schemaname='storage' and tablename='objects' and policyname in ('vatra_admin_exact_report_photo','admin_exact-report-photo'))<>1 then 'FAIL: missing or duplicate evidence policy'
 when exists(select 1 from pg_policies where schemaname='storage' and tablename='objects' and policyname in ('vatra_admin_exact_report_photo','admin_exact-report-photo') and permissive='PERMISSIVE' and cmd='SELECT' and roles='{authenticated}'::name[] and qual like '%admin_private."can_read-report-photo"%') then 'OK'
 else 'FAIL: evidence policy definition' end
union all
select 'audit identity sequence',case
 when to_regclass('admin_private.admin_audit') is null then 'NOT INSTALLED'
 when (select count(*) from pg_class c where c.relnamespace=to_regnamespace('admin_private') and c.relkind='S' and c.relname in ('admin_audit_id_seq','admin_audit-id-seq'))<>1 then 'FAIL: missing or duplicate audit sequence'
 when exists(select 1 from pg_class c join pg_depend d on d.classid='pg_class'::regclass and d.objid=c.oid and d.refclassid='pg_class'::regclass and d.deptype='i' join pg_attribute a on a.attrelid=d.refobjid and a.attnum=d.refobjsubid where c.relnamespace=to_regnamespace('admin_private') and c.relkind='S' and c.relname in ('admin_audit_id_seq','admin_audit-id-seq') and a.attrelid=to_regclass('admin_private.admin_audit') and a.attname='id' and a.attidentity='a' and not a.attisdropped and not has_sequence_privilege('anon',c.oid,'USAGE,SELECT,UPDATE') and not has_sequence_privilege('authenticated',c.oid,'USAGE,SELECT,UPDATE') and not has_sequence_privilege('service_role',c.oid,'USAGE,SELECT,UPDATE')) then 'OK'
 else 'FAIL: audit identity binding or direct access' end
union all
select 'legacy restriction RPC',case when to_regprocedure('public.vatra_my_restriction()') is null then 'OK' else 'TRANSITIONAL: remove after supported VATRA client cutover' end;
-- After installation and owner.sql, run separately:
-- select count(*)=1 as owner_ready from admin_private.admin_staff s join auth.users u on u.id=s.user_id where s.role='owner' and s.key_hash is null and lower(u.email)='admin@vatra.example' and u.email_confirmed_at is not null and u.deleted_at is null;
-- These catalog checks are not a substitute for the behavioral tests in STAGING.md.
