create index if not exists direct_messages_audio_path_idx
  on public.direct_messages (audio_path)
  where audio_path is not null;

create index if not exists community_group_messages_audio_path_idx
  on public.community_group_messages (audio_path)
  where audio_path is not null;

create index if not exists community_posts_audio_path_idx
  on public.community_posts (audio_path)
  where audio_path is not null;

create index if not exists community_announcements_audio_path_idx
  on public.community_announcements (audio_path)
  where audio_path is not null;

create index if not exists app_news_audio_path_idx
  on public.app_news (audio_path)
  where audio_path is not null;
