-- Run only in the project owner's SQL Editor after install.sql has been reviewed and applied.
-- Replace placeholders locally. NEVER commit a real access key or its hash to GitHub.
begin;
do $$
declare uid uuid := '00000000-0000-0000-0000-000000000000';
        new_key text := 'REPLACE_WITH_A_NEW_RANDOM_KEY';
begin
 if uid='00000000-0000-0000-0000-000000000000' or new_key='REPLACE_WITH_A_NEW_RANDOM_KEY' or length(new_key)<20 or octet_length(new_key)>72 then
  raise exception 'Replace placeholders with the verified administrator Auth UUID and a new strong key';
 end if;
 if not exists(select 1 from auth.users u join public.accounts a on a.user_id=u.id where u.id=uid and u.email_confirmed_at is not null and u.deleted_at is null and (u.banned_until is null or u.banned_until<=now())) then
  raise exception 'Verified active VATRA account required';
 end if;
 insert into vatra_admin_private.staff(user_id,role) values(uid,'owner') on conflict(user_id) do update set role='owner';
 insert into vatra_admin_private.access_keys(user_id,key_hash) values(uid,extensions.crypt(new_key,extensions.gen_salt('bf',12)))
 on conflict(user_id) do update set key_hash=excluded.key_hash,failures=0,locked_until=null;
 delete from vatra_admin_private.unlocks where user_id=uid;
end $$;
commit;
