-- Isolated regression. No production data, storage objects, or user IDs are modified.
begin;
create temp table fixture_reports(target_vatra_id bigint,category text,photo_path text,post_id uuid,album_id uuid,album_photo_id uuid);
create temp table fixture_identity(is_signed_in boolean,staff_role text,unlocked boolean);
insert into fixture_identity values(true,'owner',true);
create function pg_temp.fixture_uid() returns uuid language sql stable as $$select case when is_signed_in then '00000000-0000-4000-8000-000000000001'::uuid end from pg_temp.fixture_identity$$;
create function pg_temp.fixture_staff() returns text language plpgsql stable as $$declare r text;begin select staff_role into r from pg_temp.fixture_identity where unlocked and is_signed_in;if r is null then raise exception 'No access' using errcode='42501';end if;return r;end$$;
create or replace function pg_temp.can_read_report_photo(p_bucket text,p_path text)
returns boolean language plpgsql stable security definer set search_path='' as $fn$
begin
 if p_bucket not in ('post-images','album-photos') or p_path is null or length(p_path)>500 then return false; end if;
 if pg_temp.fixture_uid() is null then return false; end if;
 begin
  if pg_temp.fixture_staff()<>'owner' then return false; end if;
 exception when insufficient_privilege then return false;
 end;
 return exists(
  select 1 from pg_temp.fixture_reports r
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

insert into fixture_reports values
(101,'specific_photo','101/posts/00000000-0000-4000-8000-000000000001.webp','10000000-0000-4000-8000-000000000001',null,null),
(101,'specific_photo','101/albums/20000000-0000-4000-8000-000000000001/00000000-0000-4000-8000-000000000002.jpg',null,'20000000-0000-4000-8000-000000000001','30000000-0000-4000-8000-000000000001'),
(101,'specific_photo','101/avatar/old.jpg',null,null,null),
(101,'specific_album',null,null,'20000000-0000-4000-8000-000000000002',null),
(101,'specific_photo','102/posts/00000000-0000-4000-8000-000000000003.webp','10000000-0000-4000-8000-000000000002',null,null),
(101,'specific_photo','101/albums/20000000-0000-4000-8000-000000000003/00000000-0000-4000-8000-000000000003.jpg',null,'20000000-0000-4000-8000-000000000001','30000000-0000-4000-8000-000000000002');
do $test$
declare p text:='101/posts/00000000-0000-4000-8000-000000000001.webp'; a text:='101/albums/20000000-0000-4000-8000-000000000001/00000000-0000-4000-8000-000000000002.jpg'; b record;
begin
 if pg_temp.can_read_report_photo('post-images',p) is distinct from true or pg_temp.can_read_report_photo('album-photos',a) is distinct from true then raise exception 'Owner denied exact evidence';end if;
 for b in select * from (values ('album-photos',p),('post-images',a),('post-images','101/posts/00000000-0000-4000-8000-000000000099.webp'),('post-images','102/posts/00000000-0000-4000-8000-000000000003.webp'),('album-photos','101/albums/20000000-0000-4000-8000-000000000003/00000000-0000-4000-8000-000000000003.jpg'),('avatars','101/avatar/old.jpg'),('album-photos','101/albums/20000000-0000-4000-8000-000000000002/00000000-0000-4000-8000-000000000004.jpg'),('post-images',null)) v(bucket,path) loop
  if pg_temp.can_read_report_photo(b.bucket,b.path) is distinct from false then raise exception 'Unreported, forged, or wrong-bucket path accepted';end if;
 end loop;
 update pg_temp.fixture_identity set unlocked=false;
 if pg_temp.can_read_report_photo('post-images',p) is distinct from false then raise exception 'Locked owner allowed';end if;
 update pg_temp.fixture_identity set unlocked=true,staff_role='moderator';
 if pg_temp.can_read_report_photo('post-images',p) is distinct from false then raise exception 'Nonowner allowed';end if;
 update pg_temp.fixture_identity set staff_role=null;
 if pg_temp.can_read_report_photo('album-photos',a) is distinct from false then raise exception 'Ordinary member allowed';end if;
 update pg_temp.fixture_identity set is_signed_in=false,staff_role='owner';
 if pg_temp.can_read_report_photo('post-images',p) is distinct from false then raise exception 'Anonymous allowed';end if;
end;
$test$;
select 'PASS: exact evidence only, wrong bucket, unrelated photo, forged owner/album, locked owner, nonowner and anonymous denied' as result;
rollback;
