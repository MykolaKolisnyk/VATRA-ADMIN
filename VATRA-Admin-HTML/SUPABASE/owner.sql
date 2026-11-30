-- Execute only in Supabase SQL Editor as project owner. Replace the UUID with the
-- administrator's actual Auth > Users ID. Do not use a publicly supplied identity.
-- Prefer a dedicated staff account with TOTP enabled.
insert into vatra_admin_private.staff(user_id,role)
values ('00000000-0000-0000-0000-000000000000'::uuid,'owner');
