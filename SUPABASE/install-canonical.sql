-- VATRA ADMIN: staged canonical member-ID installation snapshot.
-- Requires all 51 VATRA column migrations. NOT for existing installations.
-- NOT an upgrade or repair script. For existing installations use VATRA migration history.
-- Requires the matching VATRA base schema and a disposable staging test first.
-- Does not create a technical Auth user, copy keys, recreate legacy RPC aliases, or change existing objects.
begin;
set local lock_timeout='3s';
set local search_path=public,extensions;
do $preflight$
begin
 if current_user<>'postgres' then raise exception 'Run as the database owner'; end if;
 if to_regnamespace('admin_private') is not null or to_regclass('public.verification_requests') is not null
  or exists(select 1 from pg_proc where pronamespace='public'::regnamespace and proname in ('admin_lock','admin_mutate','admin_read','admin_unlock','my_restriction','vatra_my_restriction','verification_state','verification_submit'))
  or exists(select 1 from pg_policies where schemaname='storage' and tablename='objects' and policyname='vatra_admin_exact_report_photo')
 then raise exception 'Existing ADMIN installation: use verify.sql and VATRA migration history, never reinstall'; end if;
 if not exists(select 1 from pg_attribute where attrelid=to_regclass('public.accounts') and attname='member_id' and atttypid='bigint'::regtype and not attisdropped)
  or not exists(select 1 from pg_attribute where attrelid=to_regclass('public.post_comments') and attname='person_post-id' and not attisdropped)
  or exists(select 1 from (values ('feed_posts','author_member-id'),('feed_posts','shared_post-id'),('profile_reports','album_photo-id'),('profile_reports','target_member-id'),('marketplace_listings','seller_member-id'),('marketplace_moderation-history','seller_member-id'),('account_states','member_id'),('public_profiles','member_id'),('profile_preferences','member_id'),('profile_media','member_id'),('verified_accounts','member_id')) v(rel,col) where not exists(select 1 from pg_attribute a where a.attrelid=to_regclass(format('public.%I',v.rel)) and a.attname=v.col and not a.attisdropped))
  or to_regclass('public."marketplace_moderation-history"') is null
  or not exists(select 1 from pg_proc where pronamespace='private'::regnamespace and proname='assign_member-id')
 then raise exception 'Base VATRA schema differs from this installation snapshot'; end if;
end
$preflight$;
create schema admin_private;
revoke all on schema admin_private from public, anon, authenticated, service_role;
grant usage on schema admin_private to authenticated;

create table admin_private."account_restrictions" (
 "member_id" bigint not null,
 "reason" text not null,
 "description" text not null,
 "blocked_at" timestamp with time zone default now() not null,
 "blocked_until" timestamp with time zone not null,
 "notice_window-at" timestamp with time zone,
 "notice_attempts" integer default 0 not null,
 "notice_used-sent-at" timestamp with time zone,
 constraint "account_restrictions-description-check" CHECK (char_length(description) >= 3 AND char_length(description) <= 800),
 constraint "account_restrictions-member-id-fkey" FOREIGN KEY (member_id) REFERENCES public.accounts(member_id) ON DELETE CASCADE,
 constraint "account_restrictions-notice-attempts-check" CHECK (notice_attempts >= 0 AND notice_attempts <= 5),
 constraint "account_restrictions-pkey" PRIMARY KEY (member_id),
 constraint "account_restrictions-reason-check" CHECK (char_length(reason) >= 3 AND char_length(reason) <= 150)
);
alter table admin_private."account_restrictions" enable row level security;
revoke all on admin_private."account_restrictions" from public, anon, authenticated, service_role;

create table admin_private."admin_audit" (
 "id" bigint generated always as identity not null,
 "actor" uuid not null,
 "action" text not null,
 "target" text not null,
 "reason" text not null,
 "before_data" jsonb,
 "after_data" jsonb,
 "created_at" timestamp with time zone default now() not null,
 constraint "admin_audit-pkey" PRIMARY KEY (id)
);
alter table admin_private."admin_audit" enable row level security;
revoke all on admin_private."admin_audit" from public, anon, authenticated, service_role;

create table admin_private."admin_staff" (
 "user_id" uuid not null,
 "role" text not null,
 "created_at" timestamp with time zone default now() not null,
 "key_hash" text,
 "failures" integer default 0 not null,
 "locked_until" timestamp with time zone,
 "unlocked_session-id" uuid,
 "unlocked_until" timestamp with time zone,
 constraint "admin_staff-check" CHECK (("unlocked_session-id" IS NULL) = (unlocked_until IS NULL)),
 constraint "admin_staff-failures-check" CHECK (failures >= 0 AND failures <= 5),
 constraint "admin_staff-pkey" PRIMARY KEY (user_id),
 constraint "admin_staff-role-check" CHECK (role = ANY (ARRAY['owner'::text, 'moderator'::text, 'analyst'::text])),
 constraint "admin_staff-user-id-fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE
);
alter table admin_private."admin_staff" enable row level security;
revoke all on admin_private."admin_staff" from public, anon, authenticated, service_role;

create table public."verification_requests" (
 "member_id" bigint not null,
 "request_id" uuid default gen_random_uuid() not null,
 "status" text default 'pending'::text not null,
 "statement" text not null,
 "submitted_at" timestamp with time zone default now() not null,
 "decided_at" timestamp with time zone,
 constraint "verification_requests-check" CHECK ((status = 'pending'::text) = (decided_at IS NULL)),
 constraint "verification_requests-member-id-fkey" FOREIGN KEY (member_id) REFERENCES public.accounts(member_id) ON DELETE CASCADE,
 constraint "verification_requests-pkey" PRIMARY KEY (member_id),
 constraint "verification_requests-request-id-key" UNIQUE (request_id),
 constraint "verification_requests-statement-check" CHECK (char_length(statement) >= 10 AND char_length(statement) <= 1500),
 constraint "verification_requests-status-check" CHECK (status = ANY (ARRAY['pending'::text, 'approved'::text, 'rejected'::text]))
);
alter table public."verification_requests" enable row level security;
revoke all on public."verification_requests" from public, anon, authenticated, service_role;
grant all on public."verification_requests" to service_role;
revoke all on all sequences in schema admin_private from public, anon, authenticated, service_role;

CREATE FUNCTION admin_private.current_staff()
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r text;
begin
 if auth.uid() is null then raise exception 'VATRA session required' using errcode='42501'; end if;
 select s.role into r from admin_private.admin_staff s join auth.users u on u.id=s.user_id
 where s.user_id=auth.uid() and u.email_confirmed_at is not null and u.deleted_at is null and (u.banned_until is null or u.banned_until<=now())
 and exists(select 1 from auth.sessions z where z.user_id=u.id and z.id::text=auth.jwt()->>'session_id' and (z.not_after is null or z.not_after>now()));
 if r is null then raise exception 'Administrator access denied' using errcode='42501'; end if;
 return r;
end; $function$;
revoke all on function admin_private.current_staff() from public, anon, authenticated, service_role;

CREATE FUNCTION admin_private.require_staff()
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r text;
begin
 r:=admin_private.current_staff();
 if not exists(select 1 from admin_private.admin_staff x where x.user_id=auth.uid() and x."unlocked_session-id"::text=auth.jwt()->>'session_id' and x.unlocked_until>now()) then
  raise exception 'Administrator access key required' using errcode='42501';
 end if;
 return r;
end; $function$;
revoke all on function admin_private.require_staff() from public, anon, authenticated, service_role;

CREATE FUNCTION admin_private.unlock(p_key text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
 update admin_private.admin_staff set failures=0,locked_until=null,"unlocked_session-id"=sid,unlocked_until=now()+interval '30 minutes' where user_id=auth.uid();
 insert into admin_private.admin_audit(actor,action,target,reason) values(auth.uid(),'admin_unlock',auth.uid()::text,'Access key verified');
 return jsonb_build_object('ok',true,'role',r,'expires_in',1800);
end; $function$;
revoke all on function admin_private.unlock(p_key text) from public, anon, authenticated, service_role;
grant execute on function admin_private.unlock(p_key text) to authenticated;

CREATE FUNCTION admin_private.lock_panel()
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 perform admin_private.current_staff();
 update admin_private.admin_staff set "unlocked_session-id"=null,unlocked_until=null where user_id=auth.uid() and "unlocked_session-id"::text=auth.jwt()->>'session_id';
 return true;
end; $function$;
revoke all on function admin_private.lock_panel() from public, anon, authenticated, service_role;
grant execute on function admin_private.lock_panel() to authenticated;

CREATE FUNCTION admin_private.verification_state()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare a public.accounts%rowtype; req public.verification_requests%rowtype; checks jsonb; verified boolean;
begin
 select * into a from public.accounts where user_id=auth.uid();
 if auth.uid() is null or not found or exists(select 1 from admin_private.admin_staff where user_id=auth.uid()) then raise exception 'Member required' using errcode='42501'; end if;
 select * into req from public.verification_requests where member_id=a.member_id;
 select exists(select 1 from public.verified_accounts where member_id=a.member_id) into verified;
 checks:=jsonb_build_object(
 'age',a.created_at<=now()-interval '7 days',
 'photo',exists(select 1 from public.profile_media m join storage.objects o on o.bucket_id='avatars' and o.name=m.avatar_path where m.member_id=a.member_id and m.avatar_path ~ ('^'||a.member_id::text||'/avatar/[A-Za-z0-9_-]+[.](jpg|jpeg|png|webp)$function$;)),
 'public',coalesce((select profile_visibility='public' from public.profile_preferences where member_id=a.member_id),true),
 'post',exists(select 1 from public.feed_posts where author_id=a.user_id and "author_member-id"=a.member_id and visibility='public' and archived_at is null and "shared_post-id" is null and created_at>=now()-interval '30 days' and not is_clip),
 'email',exists(select 1 from auth.users where id=a.user_id and email_confirmed_at is not null and deleted_at is null and (banned_until is null or banned_until<=now())),
 'active',not exists(select 1 from public.account_states where member_id=a.member_id and (state='deleted' or state='blocked' and (blocked_until is null or blocked_until>now())))
 );
 return jsonb_build_object('checks',checks,'eligible',not exists(select 1 from jsonb_each(checks) where value<>'true'::jsonb),'status',case when verified then 'verified' when req.status='approved' then 'revoked' else coalesce(req.status,'none') end,'submitted_at',req.submitted_at,'decided_at',req.decided_at,'retry_at',case when req.status='rejected' then req.decided_at+interval '7 days' end);
end; $function$;
revoke all on function admin_private.verification_state() from public, anon, authenticated, service_role;
grant execute on function admin_private.verification_state() to authenticated;

CREATE FUNCTION admin_private.verification_submit(p_statement text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
 insert into public.verification_requests(member_id,statement) values(a.member_id,msg)
 on conflict(member_id) do update set request_id=gen_random_uuid(),statement=excluded.statement,status='pending',submitted_at=now(),decided_at=null;
 return admin_private.verification_state();
end; $function$;
revoke all on function admin_private.verification_submit(p_statement text) from public, anon, authenticated, service_role;
grant execute on function admin_private.verification_submit(p_statement text) to authenticated;

CREATE FUNCTION admin_private.my_restriction()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select jsonb_build_object('reason',b.reason,'description',b.description,'blocked_at',b.blocked_at,'blocked_until',s.blocked_until)
 from public.accounts a join public.account_states s using(member_id) join admin_private.account_restrictions b using(member_id)
 where a.user_id=auth.uid() and s.state='blocked' and s.blocked_until>now() and b.blocked_until=s.blocked_until
$function$;
revoke all on function admin_private.my_restriction() from public, anon, authenticated, service_role;
grant execute on function admin_private.my_restriction() to authenticated;

CREATE FUNCTION admin_private."can_read-report-photo"(p_bucket text, p_path text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 if p_bucket not in ('post-images','album-photos') or p_path is null or length(p_path)>500 then return false; end if;
 if auth.uid() is null then return false; end if;
 begin
  if admin_private.require_staff()<>'owner' then return false; end if;
 exception when insufficient_privilege then return false;
 end;
 return exists(
  select 1 from public.profile_reports r
  where r.category='specific_photo' and r.photo_path=p_path
  and (
    (p_bucket='post-images' and to_jsonb(r)->>'post_id' is not null and to_jsonb(r)->>'album_id' is null and to_jsonb(r)->>'album_photo-id' is null
     and p_path ~ ('^'||r."target_member-id"::text||'/posts/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}[.](jpg|png|webp)$function$;))
    or
    (p_bucket='album-photos' and to_jsonb(r)->>'album_id' is not null and to_jsonb(r)->>'album_photo-id' is not null and to_jsonb(r)->>'post_id' is null
     and p_path ~ ('^'||r."target_member-id"::text||'/albums/'||(to_jsonb(r)->>'album_id')||'/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}[.](jpg|jpeg|png|webp)$function$;))
  )
 );
end;
$function$;
revoke all on function admin_private."can_read-report-photo"(p_bucket text, p_path text) from public, anon, authenticated, service_role;
grant execute on function admin_private."can_read-report-photo"(p_bucket text, p_path text) to authenticated;

CREATE FUNCTION admin_private.read_data(p_section text, p_search text, p_filter text, p_offset integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
 when 'users' then select jsonb_agg(to_jsonb(x)) into result from (select a.member_id::text id,coalesce(nullif(btrim(p.display_name),''),nullif(btrim(concat_ws(' ',au.raw_user_meta_data->>'first_name',au.raw_user_meta_data->>'last_name')),''),'Без імені') name,
  case when r='owner' then left(nullif(btrim(au.raw_user_meta_data->>'first_name'),''),120) end first_name,
  case when r='owner' then left(nullif(btrim(au.raw_user_meta_data->>'last_name'),''),120) end last_name,a.created_at,
  case when m.avatar_path ~ ('^'||a.member_id::text||'/avatar/[A-Za-z0-9_-]+[.](jpg|jpeg|png|webp)$function$;) then m.avatar_path end avatar_path,
  case when s.state='deleted' then 'deleted' when s.state='blocked' and (s.blocked_until is null or s.blocked_until>now()) then 'blocked' else 'active' end status,
  s.blocked_until,s.changed_at blocked_at,br.reason block_reason,br.description block_description,(v.member_id is not null) verified,(st.user_id is not null) staff
  from public.accounts a join auth.users au on au.id=a.user_id left join public.public_profiles p using(member_id) left join public.profile_media m using(member_id) left join public.account_states s using(member_id) left join public.verified_accounts v using(member_id) left join admin_private.admin_staff st on st.user_id=a.user_id left join admin_private.account_restrictions br on br.member_id=a.member_id and br.blocked_until=s.blocked_until
  where (q='' or a.member_id::text=q or strpos(lower(coalesce(p.display_name,'')),lower(q))>0 or r='owner' and strpos(lower(concat_ws(' ',au.raw_user_meta_data->>'first_name',au.raw_user_meta_data->>'last_name')),lower(q))>0)
  and (f='' or f='verified' and v.member_id is not null or f='blocked' and s.state='blocked' and (s.blocked_until is null or s.blocked_until>now()) or f='active' and (s.state is null or s.state='blocked' and s.blocked_until<=now())) order by a.created_at desc,a.member_id desc limit 51 offset o) x;
 when 'verification' then
 if r<>'owner' then raise exception 'Owner only' using errcode='42501'; end if;
 select jsonb_agg(to_jsonb(x)) into result from (
 select a.member_id::text id,v.request_id::text request_id,coalesce(nullif(btrim(concat_ws(' ',u.raw_user_meta_data->>'first_name',u.raw_user_meta_data->>'last_name')),''),p.display_name,'Без імені') name,
 case when m.avatar_path ~ ('^'||a.member_id::text||'/avatar/[A-Za-z0-9_-]+[.](jpg|jpeg|png|webp)$function$;) then m.avatar_path end avatar_path,
 v.statement,v.status,v.submitted_at,v.decided_at
 from public.verification_requests v join public.accounts a using(member_id) join auth.users u on u.id=a.user_id left join public.public_profiles p using(member_id) left join public.profile_media m using(member_id)
 where (f='' or v.status=f) and (q='' or a.member_id::text=q or strpos(lower(coalesce(p.display_name,'')||' '||coalesce(u.raw_user_meta_data->>'first_name','')||' '||coalesce(u.raw_user_meta_data->>'last_name','')),lower(q))>0)
 order by v.submitted_at desc,a.member_id desc limit 51 offset o) x;
 when 'reports' then
 if r<>'owner' then raise exception 'Owner only' using errcode='42501'; end if;
 with combined as (
  select 'profile'::text source, pr.id::text id, pr."target_member-id" target, a.member_id reporter,
   pr.category,pr.reason,pr.details,pr.photo_path,null::text listing_id,null::text title,null::text description,
   to_jsonb(pr)->>'post_id' post_id,to_jsonb(pr)->>'album_id' album_id,to_jsonb(pr)->>'album_photo-id' album_photo_id,
   pr.created_at,pr.resolution,case when pr.resolved_at is null then 'open' when pr.resolution like 'dismissed:%' then 'dismissed' else 'resolved' end status
  from public.profile_reports pr left join public.accounts a on a.user_id=pr."reporter_user-id"
  union all
  select 'marketplace',c.id::text,c."seller_member-id",a.member_id,c.kind,c.reason,null::text,null::text,c.listing_id::text,l.title,left(l.description,2000),null::text,null::text,null::text,c.created_at,c.resolution,c.state
  from public.marketplace_cases c left join public.accounts a on a.user_id=c.submitter left join public.marketplace_listings l on l.id=c.listing_id
 ), named as (
  select c.source,c.id,c.target::text target,c.reporter::text reporter,c.category,c.reason,c.details,c.photo_path,c.listing_id,c.title,c.description,c.created_at,c.resolution,c.status,c.post_id,c.album_id,c.album_photo_id,
   al.title album_title,left(al.description,2000) album_description,left(ap.caption,1500) photo_caption,
   case when c.post_id is not null and c.photo_path is not null then 'post-images' when c.album_photo_id is not null and c.photo_path is not null then 'album-photos' end evidence_bucket,
   coalesce(nullif(btrim(concat_ws(' ',ur.raw_user_meta_data->>'first_name',ur.raw_user_meta_data->>'last_name')),''),nullif(btrim(pr.display_name),'')) reporter_name,
   coalesce(nullif(btrim(concat_ws(' ',ut.raw_user_meta_data->>'first_name',ut.raw_user_meta_data->>'last_name')),''),nullif(btrim(pt.display_name),'')) target_name,
   case when mt.avatar_path ~ ('^'||c.target::text||'/avatar/[A-Za-z0-9_-]+[.](jpg|jpeg|png|webp)$function$;) then mt.avatar_path end target_avatar_path,
   case when mr.avatar_path ~ ('^'||c.reporter::text||'/avatar/[A-Za-z0-9_-]+[.](jpg|jpeg|png|webp)$function$;) then mr.avatar_path end reporter_avatar_path
  from combined c
  left join public.photo_albums al on al.id::text=c.album_id and al."owner_member-id"=c.target
  left join public.album_photos ap on ap.id::text=c.album_photo_id and ap.album_id=al.id and ap."owner_member-id"=c.target and ap.media_path=c.photo_path
  left join public.accounts ar on ar.member_id=c.reporter left join auth.users ur on ur.id=ar.user_id left join public.public_profiles pr on pr.member_id=c.reporter left join public.profile_media mr on mr.member_id=c.reporter
  left join public.accounts at on at.member_id=c.target left join auth.users ut on ut.id=at.user_id left join public.public_profiles pt on pt.member_id=c.target left join public.profile_media mt on mt.member_id=c.target
 )
 select jsonb_agg(to_jsonb(x) order by x.created_at desc,x.source,x.id desc) into result from (
  select * from named where (f='' or status=f)
  and (q='' or id=q or target=q or reporter=q or listing_id=q or post_id=q or album_id=q or strpos(lower(concat_ws(' ',reporter_name,target_name,reason,details,title,album_title)),lower(q))>0)
  order by created_at desc,source,id desc limit 51 offset o
 ) x;
 when 'posts' then select jsonb_agg(to_jsonb(x) order by x.created_at desc,x.id desc) into result from (
 select p.id::text,p."author_member-id"::text target,
 coalesce(nullif(btrim(concat_ws(' ',u.raw_user_meta_data->>'first_name',u.raw_user_meta_data->>'last_name')),''),nullif(btrim(pr.display_name),'')) author_name,
 case when m.avatar_path ~ ('^'||p."author_member-id"::text||'/avatar/[A-Za-z0-9_-]+[.](jpg|jpeg|png|webp)$function$;) then m.avatar_path end author_avatar_path,
 left(p.body,20000) body,p.created_at,case when p.archived_at is null then 'visible' else 'archived' end status,
 p.media_kind,p.media_path,p.media_items,p.is_clip,p."shared_post-id"::text as shared_post_id,p.poll
 from public.feed_posts p left join public.accounts a on a.member_id=p."author_member-id" left join auth.users u on u.id=a.user_id left join public.public_profiles pr on pr.member_id=p."author_member-id" left join public.profile_media m on m.member_id=p."author_member-id"
 where p.visibility='public'  and (q='' or p.id::text=q or p."author_member-id"::text=q or strpos(lower(concat_ws(' ',p.body,pr.display_name,u.raw_user_meta_data->>'first_name',u.raw_user_meta_data->>'last_name')),lower(q))>0)
 and (f='' or f='visible' and p.archived_at is null or f='archived' and p.archived_at is not null) order by p.created_at desc,p.id desc limit 51 offset o) x;
 when 'comments' then select jsonb_agg(to_jsonb(x) order by x.created_at desc,x.id desc) into result from (
 select c.id::text,c."author_member-id"::text target,
 coalesce(nullif(btrim(concat_ws(' ',u.raw_user_meta_data->>'first_name',u.raw_user_meta_data->>'last_name')),''),nullif(btrim(pr.display_name),'')) author_name,
 case when m.avatar_path ~ ('^'||c."author_member-id"::text||'/avatar/[A-Za-z0-9_-]+[.](jpg|jpeg|png|webp)$function$;) then m.avatar_path end author_avatar_path,
 left(c.body,20000) body,c.created_at,c.moderation_status status,
 c.media_kind,c.media_path,c."person_post-id"::text post_id
 from public.post_comments c join public.feed_posts p on p.id=c."person_post-id" left join public.accounts a on a.member_id=c."author_member-id" left join auth.users u on u.id=a.user_id left join public.public_profiles pr on pr.member_id=c."author_member-id" left join public.profile_media m on m.member_id=c."author_member-id"
 where p.visibility='public' and p.archived_at is null and (q='' or c.id::text=q or c."author_member-id"::text=q or strpos(lower(concat_ws(' ',c.body,pr.display_name,u.raw_user_meta_data->>'first_name',u.raw_user_meta_data->>'last_name')),lower(q))>0)
 and (f='' or c.moderation_status=f) order by c.created_at desc,c.id desc limit 51 offset o) x;
 when 'communities' then select jsonb_agg(to_jsonb(x)) into result from (select club_id::text id,name,category,left(description,300) description,created_at from public.communities where q='' or club_id::text=q or strpos(lower(name),lower(q))>0 order by created_at desc,club_id desc limit 51 offset o) x;
 when 'stories' then select jsonb_agg(to_jsonb(x)) into result from (select id::text,"author_member-id"::text target,left(body,500) body,created_at,expires_at,case when expires_at>now() then 'active' else 'expired' end status from public.stories where visibility='public' and (q='' or id::text=q or "author_member-id"::text=q) and (f='' or f='active' and expires_at>now() or f='expired' and expires_at<=now()) order by created_at desc,id desc limit 51 offset o) x;
 when 'market' then select jsonb_agg(to_jsonb(x)) into result from (select id::text,"seller_member-id"::text target,title,price::text,currency,moderation_status status,moderation_reason reason,created_at from public.marketplace_listings where (f='' or moderation_status=f) and (q='' or id::text=q or "seller_member-id"::text=q or strpos(lower(title),lower(q))>0) order by created_at desc,id desc limit 51 offset o) x;
 when 'cases' then select jsonb_agg(to_jsonb(x)) into result from (select id::text,listing_id::text listing_id,"seller_member-id"::text target,kind,reason,state status,resolution,created_at from public.marketplace_cases where (f='' or state=f) and (q='' or id::text=q or listing_id::text=q or "seller_member-id"::text=q) order by created_at desc,id desc limit 51 offset o) x;
 when 'audit' then select jsonb_agg(to_jsonb(x)) into result from (select id::text,actor::text,action,target,reason,created_at from admin_private.admin_audit where (q='' or target=q or strpos(lower(action),lower(q))>0) and (r='owner' or actor=auth.uid()) order by id desc limit 51 offset o) x;
 when 'staff' then if r<>'owner' then raise exception 'Owner only' using errcode='42501'; end if; select jsonb_agg(to_jsonb(x)) into result from (select s.user_id::text id,s.role,a.member_id::text target,p.display_name name,s.created_at from admin_private.admin_staff s left join public.accounts a on a.user_id=s.user_id left join public.public_profiles p on p.member_id=a.member_id order by s.created_at desc,s.user_id limit 51 offset o) x;
 else raise exception 'Unknown section'; end case;
 return coalesce(result,'[]'::jsonb);
end; $function$;
revoke all on function admin_private.read_data(p_section text, p_search text, p_filter text, p_offset integer) from public, anon, authenticated, service_role;
grant execute on function admin_private.read_data(p_section text, p_search text, p_filter text, p_offset integer) to authenticated;

CREATE FUNCTION admin_private.mutate(p_action text, p_target text, p_value text, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r text; target_user uuid; vid bigint; uid uuid; old_data jsonb; new_data jsonb; n integer; until_at timestamptz; ban_reason text; ban_description text; why text:=btrim(coalesce(p_reason,''));
begin
 r:=admin_private.require_staff();
 if r='analyst' or length(why)>1000 then raise exception 'Action denied or invalid reason' using errcode='42501'; end if;
 if p_action='ban' then
  ban_reason:=btrim(split_part(why,E'\n',1));
  ban_description:=btrim(substr(why,strpos(why,E'\n')+1));
  if strpos(why,E'\n')=0 or char_length(ban_reason) not between 3 and 150 or char_length(ban_description) not between 3 and 800 then raise exception 'Вкажіть причину та опис блокування'; end if;
 end if;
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
  if p_target !~ '^[1-9][0-9]{0,18}$function$; then raise exception 'Invalid VATRA ID'; end if;
  vid:=p_target::bigint;
  select a.user_id into target_user from public.accounts a where a.member_id=vid for update;
  if target_user is null then raise exception 'Account not found'; end if;
  if target_user=auth.uid() or exists(select 1 from admin_private.admin_staff where user_id=target_user) then raise exception 'Protected administrator account'; end if;
  if exists(select 1 from public.account_states where member_id=vid and state='deleted') then raise exception 'Deleted account'; end if;
  if p_action in ('ban','unban') then
   if r<>'owner' then raise exception 'Owner only' using errcode='42501'; end if;
   if p_action='ban' then
    until_at:=case p_value when '1' then now()+interval '1 day' when '7' then now()+interval '7 days' when '30' then now()+interval '30 days' when '365' then now()+interval '365 days' when 'permanent' then 'infinity'::timestamptz else null end;
    if until_at is null then raise exception 'Invalid duration'; end if;
   else until_at:=null; end if;
   -- Existing VATRA trigger private."sync_account-state" mirrors auth.users.banned_until.
   select jsonb_build_object('banned_until',u.banned_until) into old_data from auth.users u where id=target_user and deleted_at is null for update;
   if not found then raise exception 'Auth account unavailable'; end if;
   -- Use finite date for Auth compatibility instead of PostgreSQL infinity.
   if until_at='infinity'::timestamptz then until_at:=now()+interval '100 years'; end if;
   update auth.users set banned_until=until_at,updated_at=now() where id=target_user and deleted_at is null;
   if p_action='ban' then
    insert into admin_private.account_restrictions(member_id,reason,description,blocked_at,blocked_until) values(vid,ban_reason,ban_description,now(),until_at)
    on conflict(member_id) do update set reason=excluded.reason,description=excluded.description,blocked_at=excluded.blocked_at,blocked_until=excluded.blocked_until;
   else delete from admin_private.account_restrictions where member_id=vid; end if;
   new_data:=jsonb_build_object('banned_until',until_at);
  elsif p_action in ('verify','unverify') then
   old_data:=jsonb_build_object('verified',exists(select 1 from public.verified_accounts where member_id=vid));
   if p_action='verify' then insert into public.verified_accounts(member_id) values(vid) on conflict do nothing; else delete from public.verified_accounts where member_id=vid; end if;
   if p_action='verify' then update public.verification_requests set status='approved',decided_at=now() where member_id=vid and status='pending'; end if;
   new_data:=jsonb_build_object('verified',p_action='verify');
  else
   if r<>'owner' or p_value not in ('moderator','analyst') then raise exception 'Owner only / invalid role'; end if;
   insert into admin_private.admin_staff(user_id,role) values(target_user,p_value); new_data:=jsonb_build_object('role',p_value);
  end if;
 elsif p_action in ('verification_approve','verification_reject') then
  if r<>'owner' or p_target !~ '^[1-9][0-9]{0,18}$function$; then raise exception 'Owner only / invalid target' using errcode='42501'; end if;
  vid:=p_target::bigint;
  select a.user_id into target_user from public.accounts a where a.member_id=vid for update;
  if not found or exists(select 1 from admin_private.admin_staff where user_id=target_user) then raise exception 'Invalid member'; end if;
  if p_action='verification_approve' and (exists(select 1 from public.account_states where member_id=vid and (state='deleted' or state='blocked' and (blocked_until is null or blocked_until>now()))) or not exists(select 1 from auth.users where id=target_user and deleted_at is null and email_confirmed_at is not null and (banned_until is null or banned_until<=now()))) then raise exception 'Member unavailable'; end if;
  update public.verification_requests set status=case when p_action='verification_approve' then 'approved' else 'rejected' end,decided_at=now()
  where member_id=vid and request_id::text=p_value and status='pending' returning jsonb_build_object('status',status) into new_data;
  if not found then raise exception 'Application already reviewed or changed'; end if;
  if p_action='verification_approve' then insert into public.verified_accounts(member_id) values(vid) on conflict do nothing; end if;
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
  select jsonb_build_object('status',c.moderation_status) into old_data from public.post_comments c join public.feed_posts p on p.id=c."person_post-id" where c.id=p_target::uuid and p.visibility='public' and p.archived_at is null for update of c;
  if not found then raise exception 'Comment not found'; end if;
  update public.post_comments set moderation_status=p_value where id=p_target::uuid returning jsonb_build_object('status',moderation_status) into new_data;
 elsif p_action='market_moderate' then
  if p_value not in ('approved','rejected','pending') then raise exception 'Invalid moderation state'; end if;
  select jsonb_build_object('status',moderation_status) into old_data from public.marketplace_listings where id=p_target::uuid for update;
  if not found then raise exception 'Listing not found'; end if;
  update public.marketplace_listings set moderation_status=p_value,moderation_reason=why where id=p_target::uuid returning jsonb_build_object('status',moderation_status) into new_data;
  insert into public."marketplace_moderation-history"(listing_id,"seller_member-id",actor_id,event,reason) select id,"seller_member-id",auth.uid(),p_value,why from public.marketplace_listings where id=p_target::uuid;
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
end; $function$;
revoke all on function admin_private.mutate(p_action text, p_target text, p_value text, p_reason text) from public, anon, authenticated, service_role;
grant execute on function admin_private.mutate(p_action text, p_target text, p_value text, p_reason text) to authenticated;

CREATE FUNCTION public.admin_lock()
 RETURNS boolean
 LANGUAGE sql
 SET search_path TO ''
AS $function$ select admin_private.lock_panel(); $function$;
revoke all on function public.admin_lock() from public, anon, authenticated, service_role;
grant execute on function public.admin_lock() to authenticated, service_role;

CREATE FUNCTION public.admin_mutate(p_action text, p_target text, p_value text, p_reason text)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO ''
AS $function$ select admin_private.mutate(p_action,p_target,p_value,p_reason); $function$;
revoke all on function public.admin_mutate(p_action text, p_target text, p_value text, p_reason text) from public, anon, authenticated, service_role;
grant execute on function public.admin_mutate(p_action text, p_target text, p_value text, p_reason text) to authenticated, service_role;

CREATE FUNCTION public.admin_read(p_section text, p_search text DEFAULT ''::text, p_filter text DEFAULT ''::text, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO ''
AS $function$ select admin_private.read_data(p_section,p_search,p_filter,p_offset); $function$;
revoke all on function public.admin_read(p_section text, p_search text, p_filter text, p_offset integer) from public, anon, authenticated, service_role;
grant execute on function public.admin_read(p_section text, p_search text, p_filter text, p_offset integer) to authenticated, service_role;

CREATE FUNCTION public.admin_unlock(p_key text)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO ''
AS $function$ select admin_private.unlock(p_key); $function$;
revoke all on function public.admin_unlock(p_key text) from public, anon, authenticated, service_role;
grant execute on function public.admin_unlock(p_key text) to authenticated, service_role;

CREATE FUNCTION public.my_restriction()
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$ select admin_private.my_restriction(); $function$;
revoke all on function public.my_restriction() from public, anon, authenticated, service_role;
grant execute on function public.my_restriction() to authenticated, service_role;

CREATE FUNCTION public.verification_state()
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO ''
AS $function$ select admin_private.verification_state(); $function$;
revoke all on function public.verification_state() from public, anon, authenticated, service_role;
grant execute on function public.verification_state() to authenticated, service_role;

CREATE FUNCTION public.verification_submit(p_statement text)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO ''
AS $function$ select admin_private.verification_submit(p_statement); $function$;
revoke all on function public.verification_submit(p_statement text) from public, anon, authenticated, service_role;
grant execute on function public.verification_submit(p_statement text) to authenticated, service_role;

-- Create the original evidence policy only on a clean staging installation.
-- If the managed storage owner does not permit this, the transaction rolls back.
create policy vatra_admin_exact_report_photo on storage.objects for select to authenticated
 using (bucket_id in ('post-images','album-photos') and admin_private."can_read-report-photo"(bucket_id,name));
notify pgrst,'reload schema';
commit;
