-- VATRA Admin: staged integration; requires review and owner provisioning in SQL Editor.
-- No existing policies are removed. Do not expose admin_private in Data API settings.
begin;
create schema if not exists admin_private;
revoke all on schema admin_private from public, anon, authenticated;
create table if not exists admin_private.admin_staff (
 user_id uuid primary key references auth.users(id) on delete cascade,
 role text not null check(role in ('owner','moderator','analyst')),
 created_at timestamptz not null default now(),
 key_hash text,
 failures integer not null default 0 check(failures between 0 and 5),
 locked_until timestamptz,
 unlocked_session_id uuid,
 unlocked_until timestamptz,
 check((unlocked_session_id is null)=(unlocked_until is null))
);
create table if not exists admin_private.admin_audit (
 id bigint generated always as identity primary key,
 actor uuid not null, action text not null, target text not null,
 reason text not null, before_data jsonb, after_data jsonb,
 created_at timestamptz not null default now()
);
alter table admin_private.admin_staff enable row level security;
alter table admin_private.admin_audit enable row level security;
revoke all on all tables in schema admin_private from public, anon, authenticated;
create or replace function admin_private.current_staff() returns text
language plpgsql security definer set search_path='' as $$
declare r text;
begin
 if auth.uid() is null then raise exception 'VATRA session required' using errcode='42501'; end if;
 select s.role into r from admin_private.admin_staff s join auth.users u on u.id=s.user_id
 where s.user_id=auth.uid() and u.email_confirmed_at is not null and u.deleted_at is null and (u.banned_until is null or u.banned_until<=now())
 and exists(select 1 from auth.sessions z where z.user_id=u.id and z.id::text=auth.jwt()->>'session_id' and (z.not_after is null or z.not_after>now()));
 if r is null then raise exception 'Administrator access denied' using errcode='42501'; end if;
 return r;
end; $$;
create or replace function admin_private.require_staff() returns text
language plpgsql security definer set search_path='' as $$
declare r text;
begin
 r:=admin_private.current_staff();
 if not exists(select 1 from admin_private.admin_staff x where x.user_id=auth.uid() and x.unlocked_session_id::text=auth.jwt()->>'session_id' and x.unlocked_until>now()) then
  raise exception 'Administrator access key required' using errcode='42501';
 end if;
 return r;
end; $$;
create or replace function admin_private.unlock(p_key text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare r text; k admin_private.admin_staff%rowtype; sid uuid;
begin
 r:=admin_private.current_staff();
 sid:=(auth.jwt()->>'session_id')::uuid;
 select * into k from admin_private.admin_staff where user_id=auth.uid() for update;
 if not found then return jsonb_build_object('ok',false,'code','key_not_configured'); end if;
 if k.locked_until>now() then return jsonb_build_object('ok',false,'code','locked'); end if;
 if k.locked_until is not null then k.failures:=0; end if;
 -- The dedicated owner uses the password already verified by Supabase Auth.
 -- Do not copy Auth password hashes or accept OTP/recovery/OAuth as password login.
 if k.role='owner' and k.key_hash is null and exists(
  select 1 from auth.users u where u.id=auth.uid() and lower(u.email)='admin@vatra.example'
 ) then
  if (auth.jwt()->>'client_id') is not null or not exists(
   select 1 from jsonb_array_elements(case when jsonb_typeof(auth.jwt()->'amr')='array' then auth.jwt()->'amr' else '[]'::jsonb end) m
   where m->>'method'='password'
   and case when (m->>'timestamp') ~ '^[0-9]{1,12}$' then
     (m->>'timestamp')::numeric between extract(epoch from now())-300 and extract(epoch from now())+30
     else false end
  ) then return jsonb_build_object('ok',false,'code','fresh_password_required'); end if;
 else
  if k.key_hash is null then return jsonb_build_object('ok',false,'code','key_not_configured'); end if;
  if p_key is null or octet_length(p_key)>72 or length(p_key)<18 or extensions.crypt(p_key,k.key_hash) is distinct from k.key_hash then
   update admin_private.admin_staff set failures=least(k.failures+1,5),locked_until=case when k.failures+1>=5 then now()+interval '10 minutes' else null end where user_id=auth.uid();
   return jsonb_build_object('ok',false,'code','invalid');
  end if;
 end if;
 update admin_private.admin_staff set failures=0,locked_until=null,unlocked_session_id=sid,unlocked_until=now()+interval '30 minutes' where user_id=auth.uid();
 insert into admin_private.admin_audit(actor,action,target,reason) values(auth.uid(),'admin_unlock',auth.uid()::text,'Access key verified');
 return jsonb_build_object('ok',true,'role',r,'expires_in',1800);
end; $$;
create or replace function admin_private.lock_panel() returns boolean
language plpgsql security definer set search_path='' as $$
begin
 perform admin_private.current_staff();
 update admin_private.admin_staff set unlocked_session_id=null,unlocked_until=null where user_id=auth.uid() and unlocked_session_id::text=auth.jwt()->>'session_id';
 return true;
end; $$;
create or replace function public.admin_unlock(p_key text) returns jsonb language sql security invoker set search_path='' as $$ select admin_private.unlock(p_key); $$;
create or replace function public.admin_lock() returns boolean language sql security invoker set search_path='' as $$ select admin_private.lock_panel(); $$;
create table if not exists public.verification_requests (
 vatra_id bigint primary key references public.accounts(vatra_id) on delete cascade,
 request_id uuid not null default gen_random_uuid() unique,
 status text not null default 'pending' check(status in ('pending','approved','rejected')),
 statement text not null check(char_length(statement) between 10 and 1500),
 submitted_at timestamptz not null default now(), decided_at timestamptz,
 check((status='pending')=(decided_at is null))
);
alter table public.verification_requests enable row level security;
revoke all on public.verification_requests from public,anon,authenticated;
create or replace function admin_private.verification_state() returns jsonb
language plpgsql security definer set search_path='' as $$
declare a public.accounts%rowtype; req public.verification_requests%rowtype; checks jsonb; verified boolean;
begin
 select * into a from public.accounts where user_id=auth.uid();
 if auth.uid() is null or not found or exists(select 1 from admin_private.admin_staff where user_id=auth.uid()) then raise exception 'Member required' using errcode='42501'; end if;
 select * into req from public.verification_requests where vatra_id=a.vatra_id;
 select exists(select 1 from public.verified_accounts where vatra_id=a.vatra_id) into verified;
 checks:=jsonb_build_object(
 'age',a.created_at<=now()-interval '7 days',
 'photo',exists(select 1 from public.profile_media m join storage.objects o on o.bucket_id='avatars' and o.name=m.avatar_path where m.vatra_id=a.vatra_id and m.avatar_path ~ ('^'||a.vatra_id::text||'/avatar/[A-Za-z0-9_-]+[.](jpg|jpeg|png|webp)$')),
 'public',coalesce((select profile_visibility='public' from public.profile_preferences where vatra_id=a.vatra_id),true),
 'post',exists(select 1 from public.feed_posts where author_id=a.user_id and author_vatra_id=a.vatra_id and visibility='public' and archived_at is null and shared_post_id is null and created_at>=now()-interval '30 days' and not is_clip),
 'email',exists(select 1 from auth.users where id=a.user_id and email_confirmed_at is not null and deleted_at is null and (banned_until is null or banned_until<=now())),
 'active',not exists(select 1 from public.account_states where vatra_id=a.vatra_id and (state='deleted' or state='blocked' and (blocked_until is null or blocked_until>now())))
 );
 return jsonb_build_object('checks',checks,'eligible',not exists(select 1 from jsonb_each(checks) where value<>'true'::jsonb),'status',case when verified then 'verified' when req.status='approved' then 'revoked' else coalesce(req.status,'none') end,'submitted_at',req.submitted_at,'decided_at',req.decided_at,'retry_at',case when req.status='rejected' then req.decided_at+interval '7 days' end);
end; $$;
create or replace function admin_private.verification_submit(p_statement text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare a public.accounts%rowtype; st jsonb; msg text:=btrim(coalesce(p_statement,''));
begin
 if auth.uid() is null then raise exception 'Member required' using errcode='42501'; end if;
 select * into a from public.accounts where user_id=auth.uid() for update;
 if not found then raise exception 'Member required' using errcode='42501'; end if;
 st:=admin_private.verification_state();
 if st->>'status' in ('verified','pending') then return st; end if;
 if not (st->>'eligible')::boolean then raise exception 'Verification requirements not met' using errcode='42501'; end if;
 if st->>'status'='rejected' and (st->>'retry_at')::timestamptz>now() then raise exception 'Please wait before applying again'; end if;
 if char_length(msg)<10 or char_length(msg)>1500 then raise exception 'Invalid application text'; end if;
 insert into public.verification_requests(vatra_id,statement) values(a.vatra_id,msg)
 on conflict(vatra_id) do update set request_id=gen_random_uuid(),statement=excluded.statement,status='pending',submitted_at=now(),decided_at=null;
 return admin_private.verification_state();
end; $$;
create or replace function public.verification_state() returns jsonb language sql security invoker set search_path='' as $$ select admin_private.verification_state(); $$;
create or replace function public.verification_submit(p_statement text) returns jsonb language sql security invoker set search_path='' as $$ select admin_private.verification_submit(p_statement); $$;
revoke all on function admin_private.verification_state(),admin_private.verification_submit(text),public.verification_state(),public.verification_submit(text) from public,anon,authenticated;
grant execute on function admin_private.verification_state(),admin_private.verification_submit(text),public.verification_state(),public.verification_submit(text) to authenticated;
create or replace function admin_private.read_data(p_section text,p_search text,p_filter text,p_offset integer) returns jsonb
language plpgsql security definer set search_path='' as $$
declare r text; result jsonb; q text:=left(coalesce(p_search,''),200); f text:=coalesce(p_filter,''); o integer:=greatest(0,least(coalesce(p_offset,0),100000));
begin
 r:=admin_private.require_staff();
 if p_section='session' then return jsonb_build_object('role',r); end if;
 if p_section='dashboard' then
  return jsonb_build_object('users',(select count(*) from public.accounts),'new_users',(select count(*) from public.accounts where created_at>=now()-interval '7 days'),
   'blocked',(select count(*) from public.account_states where state='blocked' and (blocked_until is null or blocked_until>now())),
   'verified',(select count(*) from public.verified_accounts),'verification_pending',(select count(*) from public.verification_requests where status='pending'),'reports',(select count(*) from public.profile_reports where resolved_at is null),
   'market_pending',(select count(*) from public.marketplace_listings where moderation_status='pending'),
   'posts',(select count(*) from public.feed_posts where archived_at is null),'communities',(select count(*) from public.communities),
   'stories',(select count(*) from public.stories where expires_at>now()),'albums',(select count(*) from public.photo_albums),
   'market_cases',(select count(*) from public.marketplace_cases where state='open'),
   'maintenance',coalesce((select enabled from public.site_maintenance where id=1),false),
   'growth',(select coalesce(jsonb_agg(jsonb_build_object('day',d.registration_day::date,'count',coalesce(a.n,0)) order by d.registration_day),'[]'::jsonb) from generate_series(current_date-13,current_date,interval '1 day') as d(registration_day) left join (select created_at::date as registration_day,count(*) as n from public.accounts where created_at>=current_date-13 group by 1) a on a.registration_day=d.registration_day::date));
 end if;
 if r='analyst' then raise exception 'Analyst has aggregate access only' using errcode='42501'; end if;
 case p_section
 when 'users' then select jsonb_agg(to_jsonb(x)) into result from (select a.vatra_id::text id,coalesce(nullif(btrim(p.display_name),''),nullif(btrim(concat_ws(' ',au.raw_user_meta_data->>'first_name',au.raw_user_meta_data->>'last_name')),''),'Без імені') name,
  case when r='owner' then left(nullif(btrim(au.raw_user_meta_data->>'first_name'),''),120) end first_name,
  case when r='owner' then left(nullif(btrim(au.raw_user_meta_data->>'last_name'),''),120) end last_name,a.created_at,
  case when m.avatar_path ~ ('^'||a.vatra_id::text||'/avatar/[A-Za-z0-9_-]+[.](jpg|jpeg|png|webp)$') then m.avatar_path end avatar_path,
  case when s.state='deleted' then 'deleted' when s.state='blocked' and (s.blocked_until is null or s.blocked_until>now()) then 'blocked' else 'active' end status,
  s.blocked_until,(v.vatra_id is not null) verified,(st.user_id is not null) staff
  from public.accounts a join auth.users au on au.id=a.user_id left join public.public_profiles p using(vatra_id) left join public.profile_media m using(vatra_id) left join public.account_states s using(vatra_id) left join public.verified_accounts v using(vatra_id) left join admin_private.admin_staff st on st.user_id=a.user_id
  where (q='' or a.vatra_id::text=q or strpos(lower(coalesce(p.display_name,'')),lower(q))>0 or r='owner' and strpos(lower(concat_ws(' ',au.raw_user_meta_data->>'first_name',au.raw_user_meta_data->>'last_name')),lower(q))>0)
  and (f='' or f='verified' and v.vatra_id is not null or f='blocked' and s.state='blocked' and (s.blocked_until is null or s.blocked_until>now()) or f='active' and (s.state is null or s.state='blocked' and s.blocked_until<=now())) order by a.created_at desc,a.vatra_id desc limit 51 offset o) x;
 when 'verification' then
 if r<>'owner' then raise exception 'Owner only' using errcode='42501'; end if;
 select jsonb_agg(to_jsonb(x)) into result from (
 select a.vatra_id::text id,v.request_id::text request_id,coalesce(nullif(btrim(concat_ws(' ',u.raw_user_meta_data->>'first_name',u.raw_user_meta_data->>'last_name')),''),p.display_name,'Без імені') name,
 case when m.avatar_path ~ ('^'||a.vatra_id::text||'/avatar/[A-Za-z0-9_-]+[.](jpg|jpeg|png|webp)$') then m.avatar_path end avatar_path,
 v.statement,v.status,v.submitted_at,v.decided_at
 from public.verification_requests v join public.accounts a using(vatra_id) join auth.users u on u.id=a.user_id left join public.public_profiles p using(vatra_id) left join public.profile_media m using(vatra_id)
 where (f='' or v.status=f) and (q='' or a.vatra_id::text=q or strpos(lower(coalesce(p.display_name,'')||' '||coalesce(u.raw_user_meta_data->>'first_name','')||' '||coalesce(u.raw_user_meta_data->>'last_name','')),lower(q))>0)
 order by v.submitted_at desc,a.vatra_id desc limit 51 offset o) x;
 when 'reports' then
 if r<>'owner' then raise exception 'Owner only' using errcode='42501'; end if;
 with combined as (
  select 'profile'::text source, pr.id::text id, pr.target_vatra_id target, a.vatra_id reporter,
   pr.category,pr.reason,pr.details,pr.photo_path,null::text listing_id,null::text title,null::text description,
   pr.created_at,pr.resolution,case when pr.resolved_at is null then 'open' when pr.resolution like 'dismissed:%' then 'dismissed' else 'resolved' end status
  from public.profile_reports pr left join public.accounts a on a.user_id=pr.reporter_user_id
  union all
  select 'marketplace',c.id::text,c.seller_vatra_id,a.vatra_id,c.kind,c.reason,null::text,null::text,c.listing_id::text,l.title,left(l.description,2000),c.created_at,c.resolution,c.state
  from public.marketplace_cases c left join public.accounts a on a.user_id=c.submitter left join public.marketplace_listings l on l.id=c.listing_id
 ), named as (
  select c.source,c.id,c.target::text target,c.reporter::text reporter,c.category,c.reason,c.details,c.photo_path,c.listing_id,c.title,c.description,c.created_at,c.resolution,c.status,
   coalesce(nullif(btrim(concat_ws(' ',ur.raw_user_meta_data->>'first_name',ur.raw_user_meta_data->>'last_name')),''),nullif(btrim(pr.display_name),'')) reporter_name,
   coalesce(nullif(btrim(concat_ws(' ',ut.raw_user_meta_data->>'first_name',ut.raw_user_meta_data->>'last_name')),''),nullif(btrim(pt.display_name),'')) target_name,
   case when mt.avatar_path ~ ('^'||c.target::text||'/avatar/[A-Za-z0-9_-]+[.](jpg|jpeg|png|webp)
 when 'posts' then select jsonb_agg(to_jsonb(x)) into result from (select id::text,author_vatra_id::text target,left(body,2000) body,created_at,case when archived_at is null then 'visible' else 'archived' end status from public.feed_posts where visibility='public' and (q='' or id::text=q or author_vatra_id::text=q or strpos(lower(body),lower(q))>0) and (f='' or f='visible' and archived_at is null or f='archived' and archived_at is not null) order by created_at desc,id desc limit 51 offset o) x;
 when 'comments' then select jsonb_agg(to_jsonb(x)) into result from (select c.id::text,c.author_vatra_id::text target,left(c.body,2000) body,c.created_at,c.moderation_status status from public.post_comments c join public.feed_posts p on p.id=c.person_post_id where p.visibility='public' and p.archived_at is null and (f='' or c.moderation_status=f) and (q='' or c.id::text=q or c.author_vatra_id::text=q or strpos(lower(c.body),lower(q))>0) order by c.created_at desc,c.id desc limit 51 offset o) x;
 when 'communities' then select jsonb_agg(to_jsonb(x)) into result from (select club_id::text id,name,category,left(description,300) description,created_at from public.communities where q='' or club_id::text=q or strpos(lower(name),lower(q))>0 order by created_at desc,club_id desc limit 51 offset o) x;
 when 'stories' then select jsonb_agg(to_jsonb(x)) into result from (select id::text,author_vatra_id::text target,left(body,500) body,created_at,expires_at,case when expires_at>now() then 'active' else 'expired' end status from public.stories where visibility='public' and (q='' or id::text=q or author_vatra_id::text=q) and (f='' or f='active' and expires_at>now() or f='expired' and expires_at<=now()) order by created_at desc,id desc limit 51 offset o) x;
 when 'market' then select jsonb_agg(to_jsonb(x)) into result from (select id::text,seller_vatra_id::text target,title,price::text,currency,moderation_status status,moderation_reason reason,created_at from public.marketplace_listings where (f='' or moderation_status=f) and (q='' or id::text=q or seller_vatra_id::text=q or strpos(lower(title),lower(q))>0) order by created_at desc,id desc limit 51 offset o) x;
 when 'cases' then select jsonb_agg(to_jsonb(x)) into result from (select id::text,listing_id::text listing_id,seller_vatra_id::text target,kind,reason,state status,resolution,created_at from public.marketplace_cases where (f='' or state=f) and (q='' or id::text=q or listing_id::text=q or seller_vatra_id::text=q) order by created_at desc,id desc limit 51 offset o) x;
 when 'audit' then select jsonb_agg(to_jsonb(x)) into result from (select id::text,actor::text,action,target,reason,created_at from admin_private.admin_audit where (q='' or target=q or strpos(lower(action),lower(q))>0) and (r='owner' or actor=auth.uid()) order by id desc limit 51 offset o) x;
 when 'staff' then if r<>'owner' then raise exception 'Owner only' using errcode='42501'; end if; select jsonb_agg(to_jsonb(x)) into result from (select s.user_id::text id,s.role,a.vatra_id::text target,p.display_name name,s.created_at from admin_private.admin_staff s left join public.accounts a on a.user_id=s.user_id left join public.public_profiles p on p.vatra_id=a.vatra_id order by s.created_at desc,s.user_id limit 51 offset o) x;
 else raise exception 'Unknown section'; end case;
 return coalesce(result,'[]'::jsonb);
end; $$;
create or replace function admin_private.mutate(p_action text,p_target text,p_value text,p_reason text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare r text; target_user uuid; vid bigint; uid uuid; old_data jsonb; new_data jsonb; n integer; until_at timestamptz; why text:=btrim(coalesce(p_reason,''));
begin
 r:=admin_private.require_staff();
 if r='analyst' or length(why)>1000 then raise exception 'Action denied or invalid reason' using errcode='42501'; end if;
 if length(why)<3 then
  why:=case p_action
   when 'maintenance' then case p_value when 'true' then 'Технічний режим увімкнено' else 'Технічний режим вимкнено' end
   when 'ban' then 'Блокування адміністратором'
   when 'unban' then 'Розблокування адміністратором'
   when 'verify' then 'Верифікацію надано'
   when 'unverify' then 'Верифікацію відкликано'
   when 'report_resolve' then case p_value when 'accepted' then 'Скаргу прийнято адміністратором' else 'Скаргу відхилено адміністратором' end
   when 'post_archive' then 'Допис архівовано'
   when 'post_restore' then 'Допис відновлено'
   when 'comment_moderate' then 'Рішення адміністратора щодо коментаря'
   when 'market_moderate' then 'Рішення адміністратора щодо оголошення'
   when 'case_resolve' then 'Звернення розглянуто адміністратором'
   else 'Адміністративна дія' end;
 end if;
 if p_action in ('ban','unban','verify','unverify','staff_set') then
  if p_target !~ '^[1-9][0-9]{0,18}$' then raise exception 'Invalid VATRA ID'; end if;
  vid:=p_target::bigint;
  select a.user_id into target_user from public.accounts a where a.vatra_id=vid for update;
  if target_user is null then raise exception 'Account not found'; end if;
  if target_user=auth.uid() or exists(select 1 from admin_private.admin_staff where user_id=target_user) then raise exception 'Protected administrator account'; end if;
  if exists(select 1 from public.account_states where vatra_id=vid and state='deleted') then raise exception 'Deleted account'; end if;
  if p_action in ('ban','unban') then
   if r<>'owner' then raise exception 'Owner only' using errcode='42501'; end if;
   if p_action='ban' then
    until_at:=case p_value when '1' then now()+interval '1 day' when '7' then now()+interval '7 days' when '30' then now()+interval '30 days' when '365' then now()+interval '365 days' when 'permanent' then 'infinity'::timestamptz else null end;
    if until_at is null then raise exception 'Invalid duration'; end if;
   else until_at:=null; end if;
   -- Existing VATRA trigger private.vatra_sync_account_state mirrors auth.users.banned_until.
   select jsonb_build_object('banned_until',u.banned_until) into old_data from auth.users u where id=target_user and deleted_at is null for update;
   if not found then raise exception 'Auth account unavailable'; end if;
   -- Use finite date for Auth compatibility instead of PostgreSQL infinity.
   if until_at='infinity'::timestamptz then until_at:=now()+interval '100 years'; end if;
   update auth.users set banned_until=until_at,updated_at=now() where id=target_user and deleted_at is null;
   new_data:=jsonb_build_object('banned_until',until_at);
  elsif p_action in ('verify','unverify') then
   old_data:=jsonb_build_object('verified',exists(select 1 from public.verified_accounts where vatra_id=vid));
   if p_action='verify' then insert into public.verified_accounts(vatra_id) values(vid) on conflict do nothing; else delete from public.verified_accounts where vatra_id=vid; end if;
   if p_action='verify' then update public.verification_requests set status='approved',decided_at=now() where vatra_id=vid and status='pending'; end if;
   new_data:=jsonb_build_object('verified',p_action='verify');
  else
   if r<>'owner' or p_value not in ('moderator','analyst') then raise exception 'Owner only / invalid role'; end if;
   insert into admin_private.admin_staff(user_id,role) values(target_user,p_value); new_data:=jsonb_build_object('role',p_value);
  end if;
 elsif p_action in ('verification_approve','verification_reject') then
  if r<>'owner' or p_target !~ '^[1-9][0-9]{0,18}$' then raise exception 'Owner only / invalid target' using errcode='42501'; end if;
  vid:=p_target::bigint;
  select a.user_id into target_user from public.accounts a where a.vatra_id=vid for update;
  if not found or exists(select 1 from admin_private.admin_staff where user_id=target_user) then raise exception 'Invalid member'; end if;
  if p_action='verification_approve' and (exists(select 1 from public.account_states where vatra_id=vid and (state='deleted' or state='blocked' and (blocked_until is null or blocked_until>now()))) or not exists(select 1 from auth.users where id=target_user and deleted_at is null and email_confirmed_at is not null and (banned_until is null or banned_until<=now()))) then raise exception 'Member unavailable'; end if;
  update public.verification_requests set status=case when p_action='verification_approve' then 'approved' else 'rejected' end,decided_at=now()
  where vatra_id=vid and request_id::text=p_value and status='pending' returning jsonb_build_object('status',status) into new_data;
  if not found then raise exception 'Application already reviewed or changed'; end if;
  if p_action='verification_approve' then insert into public.verified_accounts(vatra_id) values(vid) on conflict do nothing; end if;
  why:=case when p_action='verification_approve' then 'Заявку схвалено' else 'Заявку відхилено' end;
 elsif p_action='staff_remove' then
  if r<>'owner' then raise exception 'Owner only'; end if; uid:=p_target::uuid;
  delete from admin_private.admin_staff where user_id=uid and role<>'owner' and user_id<>auth.uid() returning jsonb_build_object('role',role) into old_data;
  if not found then raise exception 'Protected or missing staff'; end if;
 elsif p_action='report_resolve' then
  if p_value not in ('accepted','dismissed') then raise exception 'Invalid resolution'; end if;
  update public.profile_reports set resolution=left(p_value||': '||why,1000),resolved_at=now() where id=p_target::uuid and resolved_at is null returning jsonb_build_object('resolution',resolution) into new_data;
  if not found then raise exception 'Report already resolved or missing'; end if;
 elsif p_action='post_archive' or p_action='post_restore' then
  select jsonb_build_object('archived_at',archived_at) into old_data from public.feed_posts where id=p_target::uuid and visibility='public' for update;
  if not found then raise exception 'Public post not found'; end if;
  update public.feed_posts set archived_at=case when p_action='post_archive' then now() else null end where id=p_target::uuid returning jsonb_build_object('archived_at',archived_at) into new_data;
 elsif p_action='comment_moderate' then
  if p_value not in ('visible','hidden','possible_spam') then raise exception 'Invalid moderation state'; end if;
  select jsonb_build_object('status',c.moderation_status) into old_data from public.post_comments c join public.feed_posts p on p.id=c.person_post_id where c.id=p_target::uuid and p.visibility='public' and p.archived_at is null for update of c;
  if not found then raise exception 'Comment not found'; end if;
  update public.post_comments set moderation_status=p_value where id=p_target::uuid returning jsonb_build_object('status',moderation_status) into new_data;
 elsif p_action='market_moderate' then
  if p_value not in ('approved','rejected','pending') then raise exception 'Invalid moderation state'; end if;
  select jsonb_build_object('status',moderation_status) into old_data from public.marketplace_listings where id=p_target::uuid for update;
  if not found then raise exception 'Listing not found'; end if;
  update public.marketplace_listings set moderation_status=p_value,moderation_reason=why where id=p_target::uuid returning jsonb_build_object('status',moderation_status) into new_data;
  insert into public.marketplace_moderation_history(listing_id,seller_vatra_id,actor_id,event,reason) select id,seller_vatra_id,auth.uid(),p_value,why from public.marketplace_listings where id=p_target::uuid;
 elsif p_action='case_resolve' then
  if p_value not in ('resolved','dismissed') then raise exception 'Invalid state'; end if;
  update public.marketplace_cases set state=p_value,resolution=why where id=p_target::uuid and state='open' returning jsonb_build_object('status',state) into new_data;
  if not found then raise exception 'Case already resolved or missing'; end if;
 elsif p_action='audit_clear' then
  if r<>'owner' or p_target<>'all' or p_value<>'confirm' then raise exception 'Owner only / confirmation required' using errcode='42501'; end if;
  -- Only this application's history. Never touch Auth or database security logs.
  delete from admin_private.admin_audit where action<>'audit_clear';
  get diagnostics n=row_count;
  new_data:=jsonb_build_object('removed',n);
  why:='Очищено журнал адміністративних дій';
 elsif p_action='maintenance' then
  if r<>'owner' or p_value not in ('true','false') or p_target<>'1' then raise exception 'Owner only / invalid state'; end if;
  select jsonb_build_object('enabled',enabled) into old_data from public.site_maintenance where id=1 for update;
  insert into public.site_maintenance(id,enabled) values(1,p_value::boolean) on conflict(id) do update set enabled=excluded.enabled;
  new_data:=jsonb_build_object('enabled',p_value::boolean);
 else raise exception 'Unknown action'; end if;
 insert into admin_private.admin_audit(actor,action,target,reason,before_data,after_data) values(auth.uid(),p_action,p_target,why,old_data,new_data);
 return jsonb_build_object('ok',true);
end; $$;
-- Public RPC wrappers run with caller rights. Privileged logic lives outside exposed schema.
create or replace function public.admin_read(p_section text,p_search text default '',p_filter text default '',p_offset integer default 0) returns jsonb language sql security invoker set search_path='' as $$ select admin_private.read_data(p_section,p_search,p_filter,p_offset); $$;
create or replace function public.admin_mutate(p_action text,p_target text,p_value text,p_reason text) returns jsonb language sql security invoker set search_path='' as $$ select admin_private.mutate(p_action,p_target,p_value,p_reason); $$;
revoke all on all functions in schema admin_private from public,anon,authenticated;
revoke all on function public.admin_read(text,text,text,integer),public.admin_mutate(text,text,text,text) from public,anon,authenticated;
grant usage on schema admin_private to authenticated;
grant execute on function admin_private.read_data(text,text,text,integer),admin_private.mutate(text,text,text,text) to authenticated;
grant execute on function public.admin_read(text,text,text,integer),public.admin_mutate(text,text,text,text) to authenticated;
revoke all on function public.admin_unlock(text),public.admin_lock() from public,anon,authenticated;
grant execute on function public.admin_unlock(text),public.admin_lock() to authenticated;
grant execute on function admin_private.unlock(text),admin_private.lock_panel() to authenticated;
commit;
) then mt.avatar_path end target_avatar_path
  from combined c
  left join public.accounts ar on ar.vatra_id=c.reporter left join auth.users ur on ur.id=ar.user_id left join public.public_profiles pr on pr.vatra_id=c.reporter
  left join public.accounts at on at.vatra_id=c.target left join auth.users ut on ut.id=at.user_id left join public.public_profiles pt on pt.vatra_id=c.target left join public.profile_media mt on mt.vatra_id=c.target
 )
 select jsonb_agg(to_jsonb(x) order by x.created_at desc,x.source,x.id desc) into result from (
  select * from named where (f='' or status=f)
  and (q='' or id=q or target=q or reporter=q or listing_id=q or strpos(lower(concat_ws(' ',reporter_name,target_name,reason,details,title)),lower(q))>0)
  order by created_at desc,source,id desc limit 51 offset o
 ) x;
 when 'posts' then select jsonb_agg(to_jsonb(x)) into result from (select id::text,author_vatra_id::text target,left(body,2000) body,created_at,case when archived_at is null then 'visible' else 'archived' end status from public.feed_posts where visibility='public' and (q='' or id::text=q or author_vatra_id::text=q or strpos(lower(body),lower(q))>0) and (f='' or f='visible' and archived_at is null or f='archived' and archived_at is not null) order by created_at desc,id desc limit 51 offset o) x;
 when 'comments' then select jsonb_agg(to_jsonb(x)) into result from (select c.id::text,c.author_vatra_id::text target,left(c.body,2000) body,c.created_at,c.moderation_status status from public.post_comments c join public.feed_posts p on p.id=c.person_post_id where p.visibility='public' and p.archived_at is null and (f='' or c.moderation_status=f) and (q='' or c.id::text=q or c.author_vatra_id::text=q or strpos(lower(c.body),lower(q))>0) order by c.created_at desc,c.id desc limit 51 offset o) x;
 when 'communities' then select jsonb_agg(to_jsonb(x)) into result from (select club_id::text id,name,category,left(description,300) description,created_at from public.communities where q='' or club_id::text=q or strpos(lower(name),lower(q))>0 order by created_at desc,club_id desc limit 51 offset o) x;
 when 'stories' then select jsonb_agg(to_jsonb(x)) into result from (select id::text,author_vatra_id::text target,left(body,500) body,created_at,expires_at,case when expires_at>now() then 'active' else 'expired' end status from public.stories where visibility='public' and (q='' or id::text=q or author_vatra_id::text=q) and (f='' or f='active' and expires_at>now() or f='expired' and expires_at<=now()) order by created_at desc,id desc limit 51 offset o) x;
 when 'market' then select jsonb_agg(to_jsonb(x)) into result from (select id::text,seller_vatra_id::text target,title,price::text,currency,moderation_status status,moderation_reason reason,created_at from public.marketplace_listings where (f='' or moderation_status=f) and (q='' or id::text=q or seller_vatra_id::text=q or strpos(lower(title),lower(q))>0) order by created_at desc,id desc limit 51 offset o) x;
 when 'cases' then select jsonb_agg(to_jsonb(x)) into result from (select id::text,listing_id::text listing_id,seller_vatra_id::text target,kind,reason,state status,resolution,created_at from public.marketplace_cases where (f='' or state=f) and (q='' or id::text=q or listing_id::text=q or seller_vatra_id::text=q) order by created_at desc,id desc limit 51 offset o) x;
 when 'audit' then select jsonb_agg(to_jsonb(x)) into result from (select id::text,actor::text,action,target,reason,created_at from admin_private.admin_audit where (q='' or target=q or strpos(lower(action),lower(q))>0) and (r='owner' or actor=auth.uid()) order by id desc limit 51 offset o) x;
 when 'staff' then if r<>'owner' then raise exception 'Owner only' using errcode='42501'; end if; select jsonb_agg(to_jsonb(x)) into result from (select s.user_id::text id,s.role,a.vatra_id::text target,p.display_name name,s.created_at from admin_private.admin_staff s left join public.accounts a on a.user_id=s.user_id left join public.public_profiles p on p.vatra_id=a.vatra_id order by s.created_at desc,s.user_id limit 51 offset o) x;
 else raise exception 'Unknown section'; end case;
 return coalesce(result,'[]'::jsonb);
end; $$;
create or replace function admin_private.mutate(p_action text,p_target text,p_value text,p_reason text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare r text; target_user uuid; vid bigint; uid uuid; old_data jsonb; new_data jsonb; n integer; until_at timestamptz; why text:=btrim(coalesce(p_reason,''));
begin
 r:=admin_private.require_staff();
 if r='analyst' or length(why)>1000 then raise exception 'Action denied or invalid reason' using errcode='42501'; end if;
 if length(why)<3 then
  why:=case p_action
   when 'maintenance' then case p_value when 'true' then 'Технічний режим увімкнено' else 'Технічний режим вимкнено' end
   when 'ban' then 'Блокування адміністратором'
   when 'unban' then 'Розблокування адміністратором'
   when 'verify' then 'Верифікацію надано'
   when 'unverify' then 'Верифікацію відкликано'
   when 'report_resolve' then case p_value when 'accepted' then 'Скаргу прийнято адміністратором' else 'Скаргу відхилено адміністратором' end
   when 'post_archive' then 'Допис архівовано'
   when 'post_restore' then 'Допис відновлено'
   when 'comment_moderate' then 'Рішення адміністратора щодо коментаря'
   when 'market_moderate' then 'Рішення адміністратора щодо оголошення'
   when 'case_resolve' then 'Звернення розглянуто адміністратором'
   else 'Адміністративна дія' end;
 end if;
 if p_action in ('ban','unban','verify','unverify','staff_set') then
  if p_target !~ '^[1-9][0-9]{0,18}$' then raise exception 'Invalid VATRA ID'; end if;
  vid:=p_target::bigint;
  select a.user_id into target_user from public.accounts a where a.vatra_id=vid for update;
  if target_user is null then raise exception 'Account not found'; end if;
  if target_user=auth.uid() or exists(select 1 from admin_private.admin_staff where user_id=target_user) then raise exception 'Protected administrator account'; end if;
  if exists(select 1 from public.account_states where vatra_id=vid and state='deleted') then raise exception 'Deleted account'; end if;
  if p_action in ('ban','unban') then
   if r<>'owner' then raise exception 'Owner only' using errcode='42501'; end if;
   if p_action='ban' then
    until_at:=case p_value when '1' then now()+interval '1 day' when '7' then now()+interval '7 days' when '30' then now()+interval '30 days' when '365' then now()+interval '365 days' when 'permanent' then 'infinity'::timestamptz else null end;
    if until_at is null then raise exception 'Invalid duration'; end if;
   else until_at:=null; end if;
   -- Existing VATRA trigger private.vatra_sync_account_state mirrors auth.users.banned_until.
   select jsonb_build_object('banned_until',u.banned_until) into old_data from auth.users u where id=target_user and deleted_at is null for update;
   if not found then raise exception 'Auth account unavailable'; end if;
   -- Use finite date for Auth compatibility instead of PostgreSQL infinity.
   if until_at='infinity'::timestamptz then until_at:=now()+interval '100 years'; end if;
   update auth.users set banned_until=until_at,updated_at=now() where id=target_user and deleted_at is null;
   new_data:=jsonb_build_object('banned_until',until_at);
  elsif p_action in ('verify','unverify') then
   old_data:=jsonb_build_object('verified',exists(select 1 from public.verified_accounts where vatra_id=vid));
   if p_action='verify' then insert into public.verified_accounts(vatra_id) values(vid) on conflict do nothing; else delete from public.verified_accounts where vatra_id=vid; end if;
   if p_action='verify' then update public.verification_requests set status='approved',decided_at=now() where vatra_id=vid and status='pending'; end if;
   new_data:=jsonb_build_object('verified',p_action='verify');
  else
   if r<>'owner' or p_value not in ('moderator','analyst') then raise exception 'Owner only / invalid role'; end if;
   insert into admin_private.admin_staff(user_id,role) values(target_user,p_value); new_data:=jsonb_build_object('role',p_value);
  end if;
 elsif p_action in ('verification_approve','verification_reject') then
  if r<>'owner' or p_target !~ '^[1-9][0-9]{0,18}$' then raise exception 'Owner only / invalid target' using errcode='42501'; end if;
  vid:=p_target::bigint;
  select a.user_id into target_user from public.accounts a where a.vatra_id=vid for update;
  if not found or exists(select 1 from admin_private.admin_staff where user_id=target_user) then raise exception 'Invalid member'; end if;
  if p_action='verification_approve' and (exists(select 1 from public.account_states where vatra_id=vid and (state='deleted' or state='blocked' and (blocked_until is null or blocked_until>now()))) or not exists(select 1 from auth.users where id=target_user and deleted_at is null and email_confirmed_at is not null and (banned_until is null or banned_until<=now()))) then raise exception 'Member unavailable'; end if;
  update public.verification_requests set status=case when p_action='verification_approve' then 'approved' else 'rejected' end,decided_at=now()
  where vatra_id=vid and request_id::text=p_value and status='pending' returning jsonb_build_object('status',status) into new_data;
  if not found then raise exception 'Application already reviewed or changed'; end if;
  if p_action='verification_approve' then insert into public.verified_accounts(vatra_id) values(vid) on conflict do nothing; end if;
  why:=case when p_action='verification_approve' then 'Заявку схвалено' else 'Заявку відхилено' end;
 elsif p_action='staff_remove' then
  if r<>'owner' then raise exception 'Owner only'; end if; uid:=p_target::uuid;
  delete from admin_private.admin_staff where user_id=uid and role<>'owner' and user_id<>auth.uid() returning jsonb_build_object('role',role) into old_data;
  if not found then raise exception 'Protected or missing staff'; end if;
 elsif p_action='report_resolve' then
  if p_value not in ('accepted','dismissed') then raise exception 'Invalid resolution'; end if;
  update public.profile_reports set resolution=left(p_value||': '||why,1000),resolved_at=now() where id=p_target::uuid and resolved_at is null returning jsonb_build_object('resolution',resolution) into new_data;
  if not found then raise exception 'Report already resolved or missing'; end if;
 elsif p_action='post_archive' or p_action='post_restore' then
  select jsonb_build_object('archived_at',archived_at) into old_data from public.feed_posts where id=p_target::uuid and visibility='public' for update;
  if not found then raise exception 'Public post not found'; end if;
  update public.feed_posts set archived_at=case when p_action='post_archive' then now() else null end where id=p_target::uuid returning jsonb_build_object('archived_at',archived_at) into new_data;
 elsif p_action='comment_moderate' then
  if p_value not in ('visible','hidden','possible_spam') then raise exception 'Invalid moderation state'; end if;
  select jsonb_build_object('status',c.moderation_status) into old_data from public.post_comments c join public.feed_posts p on p.id=c.person_post_id where c.id=p_target::uuid and p.visibility='public' and p.archived_at is null for update of c;
  if not found then raise exception 'Comment not found'; end if;
  update public.post_comments set moderation_status=p_value where id=p_target::uuid returning jsonb_build_object('status',moderation_status) into new_data;
 elsif p_action='market_moderate' then
  if p_value not in ('approved','rejected','pending') then raise exception 'Invalid moderation state'; end if;
  select jsonb_build_object('status',moderation_status) into old_data from public.marketplace_listings where id=p_target::uuid for update;
  if not found then raise exception 'Listing not found'; end if;
  update public.marketplace_listings set moderation_status=p_value,moderation_reason=why where id=p_target::uuid returning jsonb_build_object('status',moderation_status) into new_data;
  insert into public.marketplace_moderation_history(listing_id,seller_vatra_id,actor_id,event,reason) select id,seller_vatra_id,auth.uid(),p_value,why from public.marketplace_listings where id=p_target::uuid;
 elsif p_action='case_resolve' then
  if p_value not in ('resolved','dismissed') then raise exception 'Invalid state'; end if;
  update public.marketplace_cases set state=p_value,resolution=why where id=p_target::uuid and state='open' returning jsonb_build_object('status',state) into new_data;
  if not found then raise exception 'Case already resolved or missing'; end if;
 elsif p_action='audit_clear' then
  if r<>'owner' or p_target<>'all' or p_value<>'confirm' then raise exception 'Owner only / confirmation required' using errcode='42501'; end if;
  -- Only this application's history. Never touch Auth or database security logs.
  delete from admin_private.admin_audit where action<>'audit_clear';
  get diagnostics n=row_count;
  new_data:=jsonb_build_object('removed',n);
  why:='Очищено журнал адміністративних дій';
 elsif p_action='maintenance' then
  if r<>'owner' or p_value not in ('true','false') or p_target<>'1' then raise exception 'Owner only / invalid state'; end if;
  select jsonb_build_object('enabled',enabled) into old_data from public.site_maintenance where id=1 for update;
  insert into public.site_maintenance(id,enabled) values(1,p_value::boolean) on conflict(id) do update set enabled=excluded.enabled;
  new_data:=jsonb_build_object('enabled',p_value::boolean);
 else raise exception 'Unknown action'; end if;
 insert into admin_private.admin_audit(actor,action,target,reason,before_data,after_data) values(auth.uid(),p_action,p_target,why,old_data,new_data);
 return jsonb_build_object('ok',true);
end; $$;
-- Public RPC wrappers run with caller rights. Privileged logic lives outside exposed schema.
create or replace function public.admin_read(p_section text,p_search text default '',p_filter text default '',p_offset integer default 0) returns jsonb language sql security invoker set search_path='' as $$ select admin_private.read_data(p_section,p_search,p_filter,p_offset); $$;
create or replace function public.admin_mutate(p_action text,p_target text,p_value text,p_reason text) returns jsonb language sql security invoker set search_path='' as $$ select admin_private.mutate(p_action,p_target,p_value,p_reason); $$;
revoke all on all functions in schema admin_private from public,anon,authenticated;
revoke all on function public.admin_read(text,text,text,integer),public.admin_mutate(text,text,text,text) from public,anon,authenticated;
grant usage on schema admin_private to authenticated;
grant execute on function admin_private.read_data(text,text,text,integer),admin_private.mutate(text,text,text,text) to authenticated;
grant execute on function public.admin_read(text,text,text,integer),public.admin_mutate(text,text,text,text) to authenticated;
revoke all on function public.admin_unlock(text),public.admin_lock() from public,anon,authenticated;
grant execute on function public.admin_unlock(text),public.admin_lock() to authenticated;
grant execute on function admin_private.unlock(text),admin_private.lock_panel() to authenticated;
commit;
