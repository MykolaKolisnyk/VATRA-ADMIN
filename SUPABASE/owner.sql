-- Run in SQL Editor only after the reviewed install.sql has been installed.
-- Create the confirmed technical Auth user admin@vatra.example in Authentication > Users.
-- Use a NEW random key as its password and as the value below; do not publish this file.
-- The VATRA Auth INSERT trigger automatically allocates a VATRA ID for this user.
begin;
do $$
declare uid uuid;
        new_key text := 'REPLACE_WITH_A_NEW_RANDOM_KEY';
begin
 if new_key='REPLACE_WITH_A_NEW_RANDOM_KEY' or length(new_key)<18 or octet_length(new_key)>72 then
  raise exception 'Set a new random key of 18 characters or more, up to 72 bytes';
 end if;
 select u.id into strict uid from auth.users u
 where lower(u.email)='admin@vatra.example' and u.email_confirmed_at is not null
 and u.deleted_at is null and (u.banned_until is null or u.banned_until<=now());
 if exists(select 1 from admin_private.admin_staff where role='owner' and user_id<>uid) then
  raise exception 'Another owner exists. Review owner configuration manually.';
 end if;
 insert into admin_private.admin_staff(user_id,role,key_hash)
 values(uid,'owner',extensions.crypt(new_key,extensions.gen_salt('bf',12)))
 on conflict(user_id) do update set role='owner',key_hash=excluded.key_hash,failures=0,
 locked_until=null,unlocked_session_id=null,unlocked_until=null;
end $$;
commit;
