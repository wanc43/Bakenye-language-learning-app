create or replace function private.notify_published_content()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_new jsonb := to_jsonb(new);
  v_old jsonb;
  v_id uuid;
  v_title text;
  v_review_status text;
  v_is_published boolean;
begin
  v_id := (v_new ->> 'id')::uuid;
  v_title := coalesce(nullif(v_new ->> 'title', ''), nullif(v_new ->> 'lukenye_text', ''), 'New Bakenye content');
  v_review_status := coalesce(v_new ->> 'review_status', '');
  v_is_published := coalesce((v_new ->> 'is_published')::boolean, true);

  if coalesce((v_new ->> 'is_demo')::boolean, false) then
    return new;
  end if;

  if tg_argv[3] = 'media_required'
     and nullif(v_new ->> 'media_url', '') is null
     and nullif(v_new ->> 'storage_path', '') is null
     and nullif(v_new ->> 'audio_url', '') is null then
    return new;
  end if;

  if v_review_status <> 'approved' or not v_is_published then
    return new;
  end if;

  if tg_op = 'UPDATE' then
    v_old := to_jsonb(old);
    if coalesce(v_old ->> 'review_status', '') = 'approved'
       and coalesce((v_old ->> 'is_published')::boolean, true)
       and not coalesce((v_old ->> 'is_demo')::boolean, false) then
      return new;
    end if;
  end if;

  insert into public.app_notifications (
    user_id, actor_id, notification_type, title, body, entity_id
  )
  select
    p.id, auth.uid(), tg_argv[0], tg_argv[1],
    format('"%s" %s', v_title, tg_argv[2]), v_id
  from public.profiles p
  where p.status = 'active'
  on conflict (user_id, notification_type, entity_id)
    where entity_id is not null
    do nothing;

  return new;
end;
$$;

revoke all on function private.notify_published_content() from public, anon, authenticated;

drop trigger if exists notify_published_learning_media_assets on public.learning_media_assets;
create trigger notify_published_learning_media_assets
after insert or update of review_status, is_published, is_demo, media_url
on public.learning_media_assets
for each row
execute function private.notify_published_content(
  'learning_media_published',
  'New Bakenye learning media published',
  'is now available in the learning and music collections.',
  'media_required'
);

drop trigger if exists notify_published_pronunciation_entries on public.learning_pronunciation_entries;
create trigger notify_published_pronunciation_entries
after insert or update of review_status, is_demo, storage_path, audio_url
on public.learning_pronunciation_entries
for each row
execute function private.notify_published_content(
  'pronunciation_published',
  'New Lukenye pronunciation recording published',
  'is now available in Learn Lukenye.',
  'media_required'
);
