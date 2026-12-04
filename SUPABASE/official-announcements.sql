-- Official VATRA announcements; the existing member inbox is the delivery channel.
alter table public.member_notifications
  add column official_title text,
  add column official_body text;
alter table public.member_notifications drop constraint "member_notifications-kind-check";
alter table public.member_notifications add constraint "member_notifications-kind-check" check
  (kind in ('friend_request','friend_accepted','friend_declined','post_like','comment_like','avatar_like','avatar_comment_like','official_announcement'));
alter table public.member_notifications add constraint member_notifications_official_content_check check
  (case when kind='official_announcement' then official_title is not null and official_body is not null
    and char_length(official_title) between 1 and 120 and char_length(official_body) between 1 and 2000
    else official_title is null and official_body is null end);
-- Members can read their own inbox and mark notices read, never edit message content or sender.
revoke update on public.member_notifications from authenticated, anon, public;
grant update(read_at) on public.member_notifications to authenticated;
grant select(official_title,official_body) on public.member_notifications to authenticated;
create function admin_private.announcement(p_request uuid, p_title text, p_body text, p_expected_count integer)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare
  r text; title text:=btrim(coalesce(p_title,'')); body text:=btrim(coalesce(p_body,''));
  recipients bigint[]; n integer; delivered integer; previous jsonb;
begin
  r:=admin_private.require_staff();
  if r is distinct from 'owner' then raise exception 'Owner only' using errcode='42501'; end if;
  if p_request is not null then
    -- Serialize retries of the same request and return its original result.
    perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('vatra-announcement:'||p_request::text,0));
    select a.after_data into previous from admin_private.admin_audit a
      where a.action='official_announcement' and a.target=p_request::text and a.actor=auth.uid() order by a.id desc limit 1;
    if found then
      if previous->>'title' is distinct from title or previous->>'body' is distinct from body then
        raise exception 'Ідентифікатор розсилки вже використано.';
      end if;
      return jsonb_build_object('ok',true,'delivered',(previous->>'delivered')::integer,'request_id',p_request);
    end if;
  end if;
  select coalesce(array_agg(a.member_id order by a.member_id),'{}'::bigint[]) into recipients
    from public.accounts a join auth.users u on u.id=a.user_id join public.member_directory d using(member_id)
    where u.deleted_at is null and not exists(select 1 from public.account_states s where s.member_id=a.member_id and s.state='deleted');
  n:=cardinality(recipients);
  if p_request is null then
    return jsonb_build_object('ok',true,'recipients',n);
  end if;
  if char_length(title) not between 1 and 120 or char_length(body) not between 1 and 2000 then
    raise exception 'Вкажіть заголовок (до 120 символів) і текст (до 2000 символів).';
  end if;
  if n=0 or p_expected_count is distinct from n then
    raise exception 'Кількість отримувачів змінилася. Оновіть розділ і підтвердьте розсилку знову.';
  end if;
  -- The system sender is rendered as VATRA; self actor maintains the existing FK without impersonating a member.
  insert into public.member_notifications("recipient_member-id","actor_member-id",kind,target_kind,target_id,event_key,official_title,official_body)
    select id,id,'official_announcement','person',p_request,'official_announcement:'||p_request::text,title,body
    from unnest(recipients) as id;
  get diagnostics delivered=row_count;
  insert into admin_private.admin_audit(actor,action,target,reason,after_data)
    values(auth.uid(),'official_announcement',p_request::text,'Офіційне оголошення VATRA: '||title,
      jsonb_build_object('title',title,'body',body,'delivered',delivered));
  return jsonb_build_object('ok',true,'delivered',delivered,'request_id',p_request);
end; $$;
revoke all on function admin_private.announcement(uuid,text,text,integer) from public,anon,authenticated;
grant execute on function admin_private.announcement(uuid,text,text,integer) to authenticated;
create function public.admin_announcement(p_request uuid default null,p_title text default null,p_body text default null,p_expected_count integer default null)
returns jsonb language sql security invoker set search_path=''
as $$ select admin_private.announcement(p_request,p_title,p_body,p_expected_count); $$;
revoke all on function public.admin_announcement(uuid,text,text,integer) from public,anon,authenticated;
grant execute on function public.admin_announcement(uuid,text,text,integer) to authenticated;
notify pgrst,'reload schema';