-- Run after install.sql and creation of the confirmed admin@vatra.example Auth user.
-- No password or password hash is copied. The Auth password is the access key.
begin;
do $$
declare uid uuid;
begin
 select u.id into strict uid from auth.users u where lower(u.email)='admin@vatra.example' and u.email_confirmed_at is not null and u.deleted_at is null and (u.banned_until is null or u.banned_until<=now()) and u.raw_app_meta_data->'vatra_service_account'='true'::jsonb;
 if exists(select 1 from public.accounts where user_id=uid) then raise exception 'Separate service identity from social accounts first'; end if;
 if exists(select 1 from admin_private.admin_staff where role='owner' and user_id<>uid) then raise exception 'Another owner exists'; end if;
 insert into admin_private.admin_staff(user_id,role) values(uid,'owner') on conflict(user_id) do nothing;
 if not exists(select 1 from admin_private.admin_staff where user_id=uid and role='owner' and key_hash is null) then raise exception 'Existing configuration requires manual review'; end if;
end $$;
commit;
