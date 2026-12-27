alter table public.direct_messages
  drop constraint if exists direct_messages_audio_path_duration_check,
  add constraint direct_messages_audio_path_duration_check
  check (
    (audio_path is null and audio_duration_ms is null)
    or (
      audio_path is not null
      and audio_duration_ms is not null
      and audio_duration_ms between 1 and 120000
    )
  );

alter table public.community_group_messages
  drop constraint if exists community_group_messages_audio_path_duration_check,
  add constraint community_group_messages_audio_path_duration_check
  check (
    (audio_path is null and audio_duration_ms is null)
    or (
      audio_path is not null
      and audio_duration_ms is not null
      and audio_duration_ms between 1 and 120000
    )
  );

alter table public.community_posts
  drop constraint if exists community_posts_audio_path_duration_check,
  add constraint community_posts_audio_path_duration_check
  check (
    (audio_path is null and audio_duration_ms is null)
    or (
      audio_path is not null
      and audio_duration_ms is not null
      and audio_duration_ms between 1 and 120000
    )
  );

alter table public.community_announcements
  drop constraint if exists community_announcements_audio_path_duration_check,
  add constraint community_announcements_audio_path_duration_check
  check (
    (audio_path is null and audio_duration_ms is null)
    or (
      audio_path is not null
      and audio_duration_ms is not null
      and audio_duration_ms between 1 and 120000
    )
  );

alter table public.app_news
  drop constraint if exists app_news_audio_path_duration_check,
  add constraint app_news_audio_path_duration_check
  check (
    (audio_path is null and audio_duration_ms is null)
    or (
      audio_path is not null
      and audio_duration_ms is not null
      and audio_duration_ms between 1 and 120000
    )
  );
