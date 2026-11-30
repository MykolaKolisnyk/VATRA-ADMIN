-- Exact report reference validation installed and verified in VATRA.
begin;
set local lock_timeout='3s';
set local statement_timeout='20s';
-- Enable only after VATRA's exact post/album reference constraints and INSERT policies are installed.
-- A regular member never receives additional storage privileges. Only a currently
-- unlocked owner can sign the exact private photo identified by a submitted report.
create or replace function admin_private.can_read_report_photo(p_bucket text,p_path text)
returns boolean language plpgsql stable security definer set search_path='' as $fn$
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
    (p_bucket='post-images' and to_jsonb(r)->>'post_id' is not null and to_jsonb(r)->>'album_id' is null and to_jsonb(r)->>'album_photo_id' is null
     and p_path ~ ('^'||r.target_vatra_id::text||'/posts/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}[.](jpg|png|webp)$'))
    or
    (p_bucket='album-photos' and to_jsonb(r)->>'album_id' is not null and to_jsonb(r)->>'album_photo_id' is not null and to_jsonb(r)->>'post_id' is null
     and p_path ~ ('^'||r.target_vatra_id::text||'/albums/'||(to_jsonb(r)->>'album_id')||'/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}[.](jpg|jpeg|png|webp)$'))
  )
 );
end;
$fn$;
revoke all on function admin_private.can_read_report_photo(text,text) from public,anon,authenticated;
grant execute on function admin_private.can_read_report_photo(text,text) to authenticated;
drop policy if exists vatra_admin_exact_report_photo on storage.objects;
create policy vatra_admin_exact_report_photo on storage.objects for select to authenticated
using (bucket_id in ('post-images','album-photos') and admin_private.can_read_report_photo(bucket_id,name));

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
  s.blocked_until,s.changed_at blocked_at,br.reason block_reason,br.description block_description,(v.vatra_id is not null) verified,(st.user_id is not null) staff
  from public.accounts a join auth.users au on au.id=a.user_id left join public.public_profiles p using(vatra_id) left join public.profile_media m using(vatra_id) left join public.account_states s using(vatra_id) left join public.verified_accounts v using(vatra_id) left join admin_private.admin_staff st on st.user_id=a.user_id left join admin_private.account_restrictions br on br.vatra_id=a.vatra_id and br.blocked_until=s.blocked_until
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
   to_jsonb(pr)->>'post_id' post_id,to_jsonb(pr)->>'album_id' album_id,to_jsonb(pr)->>'album_photo_id' album_photo_id,
   pr.created_at,pr.resolution,case when pr.resolved_at is null then 'open' when pr.resolution like 'dismissed:%' then 'dismissed' else 'resolved' end status
  from public.profile_reports pr left join public.accounts a on a.user_id=pr.reporter_user_id
  union all
  select 'marketplace',c.id::text,c.seller_vatra_id,a.vatra_id,c.kind,c.reason,null::text,null::text,c.listing_id::text,l.title,left(l.description,2000),null::text,null::text,null::text,c.created_at,c.resolution,c.state
  from public.marketplace_cases c left join public.accounts a on a.user_id=c.submitter left join public.marketplace_listings l on l.id=c.listing_id
 ), named as (
  select c.source,c.id,c.target::text target,c.reporter::text reporter,c.category,c.reason,c.details,c.photo_path,c.listing_id,c.title,c.description,c.created_at,c.resolution,c.status,c.post_id,c.album_id,c.album_photo_id,
   al.title album_title,left(al.description,2000) album_description,left(ap.caption,1500) photo_caption,
   case when c.post_id is not null and c.photo_path is not null then 'post-images' when c.album_photo_id is not null and c.photo_path is not null then 'album-photos' end evidence_bucket,
   coalesce(nullif(btrim(concat_ws(' ',ur.raw_user_meta_data->>'first_name',ur.raw_user_meta_data->>'last_name')),''),nullif(btrim(pr.display_name),'')) reporter_name,
   coalesce(nullif(btrim(concat_ws(' ',ut.raw_user_meta_data->>'first_name',ut.raw_user_meta_data->>'last_name')),''),nullif(btrim(pt.display_name),'')) target_name,
   case when mt.avatar_path ~ ('^'||c.target::text||'/avatar/[A-Za-z0-9_-]+[.](jpg|jpeg|png|webp)$') then mt.avatar_path end target_avatar_path,
   case when mr.avatar_path ~ ('^'||c.reporter::text||'/avatar/[A-Za-z0-9_-]+[.](jpg|jpeg|png|webp)$') then mr.avatar_path end reporter_avatar_path
  from combined c
  left join public.photo_albums al on al.id::text=c.album_id and al.owner_vatra_id=c.target
  left join public.album_photos ap on ap.id::text=c.album_photo_id and ap.album_id=al.id and ap.owner_vatra_id=c.target and ap.media_path=c.photo_path
  left join public.accounts ar on ar.vatra_id=c.reporter left join auth.users ur on ur.id=ar.user_id left join public.public_profiles pr on pr.vatra_id=c.reporter left join public.profile_media mr on mr.vatra_id=c.reporter
  left join public.accounts at on at.vatra_id=c.target left join auth.users ut on ut.id=at.user_id left join public.public_profiles pt on pt.vatra_id=c.target left join public.profile_media mt on mt.vatra_id=c.target
 )
 select jsonb_agg(to_jsonb(x) order by x.created_at desc,x.source,x.id desc) into result from (
  select * from named where (f='' or status=f)
  and (q='' or id=q or target=q or reporter=q or listing_id=q or post_id=q or album_id=q or strpos(lower(concat_ws(' ',reporter_name,target_name,reason,details,title,album_title)),lower(q))>0)
  order by created_at desc,source,id desc limit 51 offset o
 ) x;
 when 'posts' then select jsonb_agg(to_jsonb(x) order by x.created_at desc,x.id desc) into result from (
 select p.id::text,p.author_vatra_id::text target,
 coalesce(nullif(btrim(concat_ws(' ',u.raw_user_meta_data->>'first_name',u.raw_user_meta_data->>'last_name')),''),nullif(btrim(pr.display_name),'')) author_name,
 case when m.avatar_path ~ ('^'||p.author_vatra_id::text||'/avatar/[A-Za-z0-9_-]+[.](jpg|jpeg|png|webp)$') then m.avatar_path end author_avatar_path,
 left(p.body,20000) body,p.created_at,case when p.archived_at is null then 'visible' else 'archived' end status,
 p.media_kind,p.media_path,p.media_items,p.is_clip,p.shared_post_id::text,p.poll
 from public.feed_posts p left join public.accounts a on a.vatra_id=p.author_vatra_id left join auth.users u on u.id=a.user_id left join public.public_profiles pr on pr.vatra_id=p.author_vatra_id left join public.profile_media m on m.vatra_id=p.author_vatra_id
 where p.visibility='public'  and (q='' or p.id::text=q or p.author_vatra_id::text=q or strpos(lower(concat_ws(' ',p.body,pr.display_name,u.raw_user_meta_data->>'first_name',u.raw_user_meta_data->>'last_name')),lower(q))>0)
 and (f='' or f='visible' and p.archived_at is null or f='archived' and p.archived_at is not null) order by p.created_at desc,p.id desc limit 51 offset o) x;
 when 'comments' then select jsonb_agg(to_jsonb(x) order by x.created_at desc,x.id desc) into result from (
 select c.id::text,c.author_vatra_id::text target,
 coalesce(nullif(btrim(concat_ws(' ',u.raw_user_meta_data->>'first_name',u.raw_user_meta_data->>'last_name')),''),nullif(btrim(pr.display_name),'')) author_name,
 case when m.avatar_path ~ ('^'||c.author_vatra_id::text||'/avatar/[A-Za-z0-9_-]+[.](jpg|jpeg|png|webp)$') then m.avatar_path end author_avatar_path,
 left(c.body,20000) body,c.created_at,c.moderation_status status,
 c.media_kind,c.media_path,c.person_post_id::text post_id
 from public.post_comments c join public.feed_posts p on p.id=c.person_post_id left join public.accounts a on a.vatra_id=c.author_vatra_id left join auth.users u on u.id=a.user_id left join public.public_profiles pr on pr.vatra_id=c.author_vatra_id left join public.profile_media m on m.vatra_id=c.author_vatra_id
 where p.visibility='public' and p.archived_at is null and (q='' or c.id::text=q or c.author_vatra_id::text=q or strpos(lower(concat_ws(' ',c.body,pr.display_name,u.raw_user_meta_data->>'first_name',u.raw_user_meta_data->>'last_name')),lower(q))>0)
 and (f='' or c.moderation_status=f) order by c.created_at desc,c.id desc limit 51 offset o) x;
 when 'communities' then select jsonb_agg(to_jsonb(x)) into result from (select club_id::text id,name,category,left(description,300) description,created_at from public.communities where q='' or club_id::text=q or strpos(lower(name),lower(q))>0 order by created_at desc,club_id desc limit 51 offset o) x;
 when 'stories' then select jsonb_agg(to_jsonb(x)) into result from (select id::text,author_vatra_id::text target,left(body,500) body,created_at,expires_at,case when expires_at>now() then 'active' else 'expired' end status from public.stories where visibility='public' and (q='' or id::text=q or author_vatra_id::text=q) and (f='' or f='active' and expires_at>now() or f='expired' and expires_at<=now()) order by created_at desc,id desc limit 51 offset o) x;
 when 'market' then select jsonb_agg(to_jsonb(x)) into result from (select id::text,seller_vatra_id::text target,title,price::text,currency,moderation_status status,moderation_reason reason,created_at from public.marketplace_listings where (f='' or moderation_status=f) and (q='' or id::text=q or seller_vatra_id::text=q or strpos(lower(title),lower(q))>0) order by created_at desc,id desc limit 51 offset o) x;
 when 'cases' then select jsonb_agg(to_jsonb(x)) into result from (select id::text,listing_id::text listing_id,seller_vatra_id::text target,kind,reason,state status,resolution,created_at from public.marketplace_cases where (f='' or state=f) and (q='' or id::text=q or listing_id::text=q or seller_vatra_id::text=q) order by created_at desc,id desc limit 51 offset o) x;
 when 'audit' then select jsonb_agg(to_jsonb(x)) into result from (select id::text,actor::text,action,target,reason,created_at from admin_private.admin_audit where (q='' or target=q or strpos(lower(action),lower(q))>0) and (r='owner' or actor=auth.uid()) order by id desc limit 51 offset o) x;
 when 'staff' then if r<>'owner' then raise exception 'Owner only' using errcode='42501'; end if; select jsonb_agg(to_jsonb(x)) into result from (select s.user_id::text id,s.role,a.vatra_id::text target,p.display_name name,s.created_at from admin_private.admin_staff s left join public.accounts a on a.user_id=s.user_id left join public.public_profiles p on p.vatra_id=a.vatra_id order by s.created_at desc,s.user_id limit 51 offset o) x;
 else raise exception 'Unknown section'; end case;
 return coalesce(result,'[]'::jsonb);
end; $$;
commit;
