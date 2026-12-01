-- Run only in disposable admin_canonical_ci after install-canonical.sql and owner.sql.
begin;
do $$ begin
 if current_database()<>'admin_canonical_ci' or current_user<>'postgres' then raise exception 'CI database required'; end if;
 if (select count(*) from pg_class where relnamespace='admin_private'::regnamespace and relkind='r')<>3 then raise exception 'unexpected private tables'; end if;
 if (select count(*) from pg_proc where pronamespace='admin_private'::regnamespace)<>10 then raise exception 'unexpected private routines'; end if;
 if to_regclass('admin_private.admin_audit_id_seq') is not null or to_regclass('admin_private."admin_audit-id-seq"') is null or to_regclass(pg_get_serial_sequence('admin_private.admin_audit','id')) is distinct from to_regclass('admin_private."admin_audit-id-seq"') then raise exception 'audit identity sequence name or binding'; end if;
 if has_sequence_privilege('anon','admin_private."admin_audit-id-seq"','USAGE,SELECT,UPDATE') or has_sequence_privilege('authenticated','admin_private."admin_audit-id-seq"','USAGE,SELECT,UPDATE') or has_sequence_privilege('service_role','admin_private."admin_audit-id-seq"','USAGE,SELECT,UPDATE') then raise exception 'audit identity sequence direct access'; end if;
 if to_regprocedure('public.vatra_my_restriction()') is not null then raise exception 'legacy alias recreated'; end if;
 if exists(select 1 from pg_class where oid in ('admin_private.admin_staff'::regclass,'admin_private.admin_audit'::regclass,'admin_private.account_restrictions'::regclass,'public.verification_requests'::regclass) and (not relrowsecurity or has_table_privilege('authenticated',oid,'SELECT,INSERT,UPDATE,DELETE') or has_table_privilege('anon',oid,'SELECT,INSERT,UPDATE,DELETE'))) then raise exception 'table exposure'; end if;
end $$;
insert into admin_private.admin_staff(user_id,role,key_hash) values('10000000-0000-4000-8000-000000000003','analyst',extensions.crypt('synthetic-ci-key-only-123',extensions.gen_salt('bf',4)));
set local role anon;
do $$ begin
 begin perform public.admin_read('session'); raise exception 'anonymous read allowed'; exception when insufficient_privilege then null; end;
end $$;
reset role;
set local role authenticated;
select set_config('request.jwt.claims',jsonb_build_object('sub','10000000-0000-4000-8000-000000000002','session_id','20000000-0000-4000-8000-000000000003')::text,true);
do $$ begin
 begin perform public.admin_read('session'); raise exception 'member read allowed'; exception when insufficient_privilege then null; end;
 if (public.verification_state()->>'eligible')::boolean is distinct from true then raise exception 'verification eligibility'; end if;
 if public.verification_submit('Synthetic verification application')->>'status' is distinct from 'pending' then raise exception 'application submission'; end if;
 if exists(select 1 from storage.objects where bucket_id='post-images') then raise exception 'member evidence exposure'; end if;
end $$;
reset role;
set local role authenticated;
select set_config('request.jwt.claims',jsonb_build_object('sub','10000000-0000-4000-8000-000000000001','session_id','20000000-0000-4000-8000-000000000001')::text,true);
do $$ begin
 if public.admin_unlock('')->>'code' is distinct from 'fresh_password_required' then raise exception 'accepted missing password AMR'; end if;
 begin perform public.admin_read('session'); raise exception 'locked owner allowed'; exception when insufficient_privilege then null; end;
end $$;
select set_config('request.jwt.claims',jsonb_build_object('sub','10000000-0000-4000-8000-000000000001','session_id','20000000-0000-4000-8000-000000000001','amr',jsonb_build_array(jsonb_build_object('method','password','timestamp',extract(epoch from now())::bigint)))::text,true);
do $$ begin
 if (public.admin_unlock('')->>'ok')::boolean is distinct from true then raise exception 'owner unlock'; end if;
 if public.admin_read('session')->>'role' is distinct from 'owner' then raise exception 'owner role'; end if;
 if (public.admin_read('dashboard')->>'users')::int is distinct from 2 then raise exception 'dashboard count'; end if;
 if (select count(*) from storage.objects where bucket_id='post-images')<>1 then raise exception 'evidence path not restricted'; end if;
 if (public.admin_mutate('verify','101','','Synthetic approval')->>'ok')::boolean is distinct from true then raise exception 'verify action'; end if;
 if (public.admin_mutate('ban','101','1',E'Synthetic reason\nSynthetic restriction description')->>'ok')::boolean is distinct from true then raise exception 'ban action'; end if;
 if (public.admin_mutate('comment_moderate','30000000-0000-4000-8000-000000000002','hidden','Synthetic moderation')->>'ok')::boolean is distinct from true then raise exception 'comment action'; end if;
 if (public.admin_mutate('market_moderate','30000000-0000-4000-8000-000000000003','approved','Synthetic moderation')->>'ok')::boolean is distinct from true then raise exception 'market action'; end if;
end $$;
reset role;
do $$ begin
 if not exists(select 1 from public.account_states where member_id=101 and state='blocked') or not exists(select 1 from admin_private.account_restrictions where member_id=101) then raise exception 'ban not synchronized'; end if;
 if not exists(select 1 from public.verification_requests where member_id=101 and status='approved') or not exists(select 1 from public.verified_accounts where member_id=101) then raise exception 'verification not persisted'; end if;
 if not exists(select 1 from public.post_comments where moderation_status='hidden') or not exists(select 1 from public."marketplace_moderation-history" where event='approved') then raise exception 'moderation not persisted'; end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claims',jsonb_build_object('sub','10000000-0000-4000-8000-000000000002','session_id','20000000-0000-4000-8000-000000000003')::text,true);
do $$ begin
 if public.my_restriction()->>'reason' is distinct from 'Synthetic reason' then raise exception 'member restriction notice'; end if;
end $$;
select set_config('request.jwt.claims',jsonb_build_object('sub','10000000-0000-4000-8000-000000000001','session_id','20000000-0000-4000-8000-000000000002','amr',jsonb_build_array(jsonb_build_object('method','password','timestamp',extract(epoch from now())::bigint)))::text,true);
do $$ begin
 if (public.admin_unlock('')->>'ok')::boolean is distinct from true then raise exception 'second session unlock'; end if;
 if (public.admin_mutate('unban','101','','Synthetic unblock')->>'ok')::boolean is distinct from true then raise exception 'unban action'; end if;
end $$;
select set_config('request.jwt.claims',jsonb_build_object('sub','10000000-0000-4000-8000-000000000001','session_id','20000000-0000-4000-8000-000000000001')::text,true);
do $$ begin
 begin perform public.admin_read('session'); raise exception 'old session remained unlocked'; exception when insufficient_privilege then null; end;
 perform public.admin_lock();
end $$;
select set_config('request.jwt.claims',jsonb_build_object('sub','10000000-0000-4000-8000-000000000001','session_id','20000000-0000-4000-8000-000000000002')::text,true);
do $$ begin
 if public.admin_read('session')->>'role' is distinct from 'owner' then raise exception 'old session locked new session'; end if;
 perform public.admin_lock();
 begin perform public.admin_read('session'); raise exception 'lock did not revoke access'; exception when insufficient_privilege then null; end;
end $$;
select set_config('request.jwt.claims',jsonb_build_object('sub','10000000-0000-4000-8000-000000000003','session_id','20000000-0000-4000-8000-000000000004')::text,true);
do $$ begin
 if (public.admin_unlock('synthetic-ci-key-only-123')->>'ok')::boolean is distinct from true then raise exception 'analyst unlock'; end if;
 if public.admin_read('session')->>'role' is distinct from 'analyst' then raise exception 'analyst role'; end if;
 begin perform public.admin_mutate('maintenance','1','true','Synthetic denial'); raise exception 'analyst mutation allowed'; exception when insufficient_privilege then null; end;
 if exists(select 1 from storage.objects where bucket_id='post-images') then raise exception 'analyst evidence exposure'; end if;
end $$;
reset role;
do $$ begin
 if exists(select 1 from public.account_states where member_id=101 and state='blocked') or exists(select 1 from admin_private.account_restrictions where member_id=101) then raise exception 'unban not synchronized'; end if;
 if (select count(*) from admin_private.admin_audit where action in ('verify','ban','unban','comment_moderate','market_moderate'))<>5 then raise exception 'audit actions missing'; end if;
end $$;
rollback;
select 'ADMIN clean install, ACL, owner and analyst sessions, verification, ban/unban, moderation, evidence and audit checks passed (synthetic base)' as result;
