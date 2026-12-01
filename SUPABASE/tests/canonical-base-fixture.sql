-- Synthetic isolated CI base; not a complete VATRA schema or production dump.
create role anon nologin;
create role authenticated nologin;
create role service_role nologin;
create schema auth;
create schema storage;
create schema private;
create schema extensions;
create extension pgcrypto with schema extensions;
create function auth.uid() returns uuid language sql stable as $$ select (nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'sub')::uuid $$;
create function auth.jwt() returns jsonb language sql stable as $$ select nullif(current_setting('request.jwt.claims',true),'')::jsonb $$;
create table auth.users(id uuid primary key,email text,email_confirmed_at timestamptz,deleted_at timestamptz,banned_until timestamptz,updated_at timestamptz,raw_app_meta_data jsonb,raw_user_meta_data jsonb);
create table auth.sessions(id uuid primary key,user_id uuid not null references auth.users(id),not_after timestamptz);
create table public.accounts(user_id uuid primary key references auth.users(id),member_id bigint not null unique,created_at timestamptz not null default now());
create table public.account_states(member_id bigint primary key references public.accounts(member_id),state text,blocked_until timestamptz,changed_at timestamptz);
create table public.verified_accounts(member_id bigint primary key references public.accounts(member_id));
create table public.profile_media(member_id bigint primary key,avatar_path text,cover_path text);
create table public.profile_preferences(member_id bigint primary key,profile_visibility text);
create table public.public_profiles(member_id bigint primary key,display_name text);
create table public.feed_posts(id uuid primary key,author_id uuid,"author_member-id" bigint,visibility text,archived_at timestamptz,"shared_post-id" uuid,created_at timestamptz,is_clip boolean);
create table public.post_comments(id uuid primary key,"person_post-id" uuid,moderation_status text);
create table public.profile_reports(id uuid primary key,category text,photo_path text,"target_member-id" bigint,post_id uuid,album_id uuid,"album_photo-id" uuid,resolution text,resolved_at timestamptz);
create table public.marketplace_listings(id uuid primary key,"seller_member-id" bigint,moderation_status text,moderation_reason text);
create table public."marketplace_moderation-history"(listing_id uuid,"seller_member-id" bigint,actor_id uuid,event text,reason text);
create table public.marketplace_cases(id uuid primary key,state text,resolution text);
create table public.communities(id uuid primary key);
create table public.stories(id uuid primary key,expires_at timestamptz);
create table public.photo_albums(id uuid primary key);
create table public.site_maintenance(id integer primary key,enabled boolean);
create table storage.objects(bucket_id text,name text,primary key(bucket_id,name));
alter table storage.objects enable row level security;
grant usage on schema storage to authenticated;
grant select on storage.objects to authenticated;
-- Stub is solely a schema precondition. Service identity allocation is not tested here.
create function private."assign_member-id"() returns trigger language plpgsql as $$ begin return new; end $$;
-- Reproduce the currently deployed state-sync behavior for the synthetic Auth table.
create function private."sync_account-state"() returns trigger language plpgsql security definer set search_path='' as $$
declare v_id bigint;
begin
 select a.member_id into v_id from public.accounts a where a.user_id=new.id;
 if v_id is null then return new; end if;
 if new.deleted_at is not null then
  insert into public.account_states(member_id,state,blocked_until,changed_at) values(v_id,'deleted',null,now()) on conflict(member_id) do update set state='deleted',blocked_until=null,changed_at=now();
 elsif new.banned_until is not null and new.banned_until>now() then
  insert into public.account_states(member_id,state,blocked_until,changed_at) values(v_id,'blocked',new.banned_until,now()) on conflict(member_id) do update set state='blocked',blocked_until=excluded.blocked_until,changed_at=now();
 else delete from public.account_states where member_id=v_id and state='blocked';
 end if;
 return new;
end $$;
create trigger vatra_auth_state_changed after update of banned_until,deleted_at on auth.users for each row execute function private."sync_account-state"();
insert into auth.users(id,email,email_confirmed_at,raw_app_meta_data,raw_user_meta_data) values
 ('10000000-0000-4000-8000-000000000001','admin@vatra.example',now(),'{"vatra_service_account":true}','{}'),
 ('10000000-0000-4000-8000-000000000002','member@example.invalid',now(),'{}','{}'),
 ('10000000-0000-4000-8000-000000000003','analyst@example.invalid',now(),'{}','{}');
insert into auth.sessions(id,user_id) values
 ('20000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000001'),
 ('20000000-0000-4000-8000-000000000002','10000000-0000-4000-8000-000000000001'),
 ('20000000-0000-4000-8000-000000000003','10000000-0000-4000-8000-000000000002'),
 ('20000000-0000-4000-8000-000000000004','10000000-0000-4000-8000-000000000003');
insert into public.accounts values('10000000-0000-4000-8000-000000000002',101,now()-interval '10 days'),('10000000-0000-4000-8000-000000000003',102,now()-interval '10 days');
insert into public.profile_media values(101,'101/avatar/test.webp',null);
insert into public.profile_preferences values(101,'public');
insert into public.feed_posts values('30000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000002',101,'public',null,null,now(),false);
insert into public.post_comments values('30000000-0000-4000-8000-000000000002','30000000-0000-4000-8000-000000000001','visible');
insert into public.marketplace_listings values('30000000-0000-4000-8000-000000000003',101,'pending',null);
insert into storage.objects values('avatars','101/avatar/test.webp'),('post-images','101/posts/40000000-0000-4000-8000-000000000001.webp'),('post-images','101/posts/40000000-0000-4000-8000-000000000002.webp');
insert into public.profile_reports(id,category,photo_path,"target_member-id",post_id) values('30000000-0000-4000-8000-000000000004','specific_photo','101/posts/40000000-0000-4000-8000-000000000001.webp',101,'30000000-0000-4000-8000-000000000001');
