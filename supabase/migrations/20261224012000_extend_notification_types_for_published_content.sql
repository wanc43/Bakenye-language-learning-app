alter table public.app_notifications
  drop constraint if exists app_notifications_notification_type_check;

alter table public.app_notifications
  add constraint app_notifications_notification_type_check
  check (notification_type in (
    'message_request',
    'direct_message',
    'group_message',
    'group_join_request',
    'archive_published',
    'video_published',
    'learning_media_published',
    'pronunciation_published'
  ));