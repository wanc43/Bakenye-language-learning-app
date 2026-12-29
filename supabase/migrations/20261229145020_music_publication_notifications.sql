-- Notify active accounts when a permission-cleared Lukenye recording
-- becomes published. The music table and private bucket are provisioned by
-- the existing admin_music_management and secure_music_storage migrations.

alter table public.app_notifications
  drop constraint if exists app_notifications_notification_type_check;

alter table public.app_notifications
  add constraint app_notifications_notification_type_check
  check (notification_type in (
    'message_request', 'direct_message', 'group_message', 'group_join_request',
    'archive_published', 'video_published', 'learning_media_published',
    'pronunciation_published', 'admin_media_published', 'music_published'
  ));

create or replace function private.notify_published_lukenye_music()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.is_published is not true or new.permission_confirmed is not true then
    return new;
  end if;
  if tg_op = 'UPDATE' then
    if old.is_published is true then
      return new;
    end if;
  end if;
  insert into public.app_notifications
    (user_id, actor_id, notification_type, title, body, entity_id)
  select profile.id, auth.uid(), 'music_published',
    'New Lukenye music published',
    format('"%s" is now available in the Music collection.', new.title),
    new.id
  from public.profiles profile
  where profile.status = 'active'
  on conflict (user_id, notification_type, entity_id)
    where entity_id is not null do nothing;
  return new;
end;
$$;

revoke all on function private.notify_published_lukenye_music()
  from public, anon, authenticated;

drop trigger if exists notify_published_lukenye_music
  on public.lukenye_music_tracks;

create trigger notify_published_lukenye_music
after insert or update of is_published, permission_confirmed
on public.lukenye_music_tracks
for each row execute function private.notify_published_lukenye_music();
