-- Run only in the project owner's SQL Editor after install.sql has been reviewed and applied.
-- Create the dedicated confirmed Auth user admin@vatra.example via the Dashboard first.
-- Set its Auth password to the same new key supplied here. No social account is required.
-- Replace placeholders locally. NEVER commit a real access key or its hash to GitHub.
begin;
do $$
declare uid uuid := '00000000-0000-0000-0000-000000000000';
        new_key text := 'REPLACE_WITH_A_NEW_RANDOM_KEY';
begin
 if uid='00000000-0000-0000-0000-000000000000' or new_key='REPLACE_WITH_A_NEW_RANDOM_KEY' or length(new_key)<18 or octet_length(new_key)>72 then
  raise exception 'Replace placeholders with the verified administrator Auth UUID and a new strong key';
 end if;
 if not exists(select 1 from auth.users u where u.id=uid and lower(u.email)='admin@vatra.example' and u.email_confirmed_at is not null and u.deleted_at is null and (u.banned_until is null or u.banned_until<=now())) then
  raise exception 'Verified independent administrator Auth account required';
 end if;
 insert into admin_private.admin_staff(user_id,role,key_hash) values(uid,'owner',extensions.crypt(new_key,extensions.gen_salt('bf',12)))
 on conflict(user_id) do update set role='owner',key_hash=excluded.key_hash,failures=0,locked_until=null,unlocked_session_id=null,unlocked_until=null;
end $$;
commit;
