alter table public.app_notifications
  drop constraint if exists app_notifications_notification_type_check;
alter table public.app_notifications
  add constraint app_notifications_notification_type_check check (notification_type in (
    'message_request','direct_message','group_message','group_join_request',
    'archive_published','video_published','learning_media_published',
    'pronunciation_published','admin_media_published'
  ));

create or replace function private.notify_admin_media_published()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if new.review_status <> 'approved' or not new.is_published then
    return new;
  end if;
  if tg_op = 'UPDATE' then
    if old.review_status = 'approved' and old.is_published then
      return new;
    end if;
  end if;
  insert into public.app_notifications
    (user_id, actor_id, notification_type, title, body, entity_id)
  select p.id, auth.uid(), 'admin_media_published', 'New Bakenye media',
    format('"%s" is now available in %s.', new.title, initcap(new.target_area)), new.id
  from public.profiles p
  where p.status = 'active'
  on conflict (user_id, notification_type, entity_id)
    where entity_id is not null do nothing;
  return new;
end;
$$;
revoke all on function private.notify_admin_media_published() from public, anon, authenticated;
drop trigger if exists notify_admin_media_published on public.admin_media_assets;
create trigger notify_admin_media_published
after insert or update of review_status, is_published on public.admin_media_assets
for each row execute function private.notify_admin_media_published();
