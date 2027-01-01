-- Voice notes are stored privately. Paths are scoped to the uploading member.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('voice-notes', 'voice-notes', false, 12582912, array['audio/mp4', 'audio/wav'])
on conflict (id) do update set
  public = false,
  file_size_limit = 12582912,
  allowed_mime_types = array['audio/mp4', 'audio/wav'];

alter table public.direct_messages
  add column if not exists audio_path text,
  add column if not exists audio_duration_ms integer;

alter table public.community_group_messages
  add column if not exists audio_path text,
  add column if not exists audio_duration_ms integer;

alter table public.community_posts
  add column if not exists audio_path text,
  add column if not exists audio_duration_ms integer;

-- Voice-only posts/messages are valid, but empty text without an audio object is not.
alter table public.direct_messages
  drop constraint if exists direct_messages_body_check;
alter table public.direct_messages
  add constraint direct_messages_body_or_audio_check
  check (
    char_length(trim(body)) <= 4000
    and (char_length(trim(body)) >= 1 or audio_path is not null)
  );

alter table public.community_group_messages
  drop constraint if exists community_group_messages_body_check;
alter table public.community_group_messages
  add constraint community_group_messages_body_or_audio_check
  check (
    char_length(trim(body)) <= 4000
    and (char_length(trim(body)) >= 1 or audio_path is not null)
  );

alter table public.community_posts
  drop constraint if exists community_posts_body_check;
alter table public.community_posts
  add constraint community_posts_body_or_audio_check
  check (
    length(btrim(body)) <= 4000
    and (length(btrim(body)) >= 3 or audio_path is not null)
  );

alter table public.community_announcements
  add column if not exists audio_path text,
  add column if not exists audio_duration_ms integer;

alter table public.app_news
  add column if not exists audio_path text,
  add column if not exists audio_duration_ms integer;

alter table public.direct_messages
  drop constraint if exists direct_messages_audio_path_duration_check;
alter table public.direct_messages
  add constraint direct_messages_audio_path_duration_check
  check (
    (audio_path is null and audio_duration_ms is null)
    or (audio_path is not null and audio_duration_ms between 1 and 120000)
  );

alter table public.community_group_messages
  drop constraint if exists community_group_messages_audio_path_duration_check;
alter table public.community_group_messages
  add constraint community_group_messages_audio_path_duration_check
  check (
    (audio_path is null and audio_duration_ms is null)
    or (audio_path is not null and audio_duration_ms between 1 and 120000)
  );

alter table public.community_posts
  drop constraint if exists community_posts_audio_path_duration_check;
alter table public.community_posts
  add constraint community_posts_audio_path_duration_check
  check (
    (audio_path is null and audio_duration_ms is null)
    or (audio_path is not null and audio_duration_ms between 1 and 120000)
  );

alter table public.community_announcements
  drop constraint if exists community_announcements_audio_path_duration_check;
alter table public.community_announcements
  add constraint community_announcements_audio_path_duration_check
  check (
    (audio_path is null and audio_duration_ms is null)
    or (audio_path is not null and audio_duration_ms between 1 and 120000)
  );

alter table public.app_news
  drop constraint if exists app_news_audio_path_duration_check;
alter table public.app_news
  add constraint app_news_audio_path_duration_check
  check (
    (audio_path is null and audio_duration_ms is null)
    or (audio_path is not null and audio_duration_ms between 1 and 120000)
  );

alter table public.direct_messages
  drop constraint if exists direct_messages_audio_duration_check;
alter table public.direct_messages
  add constraint direct_messages_audio_duration_check
  check (audio_duration_ms is null or audio_duration_ms between 1 and 120000);

alter table public.community_group_messages
  drop constraint if exists community_group_messages_audio_duration_check;
alter table public.community_group_messages
  add constraint community_group_messages_audio_duration_check
  check (audio_duration_ms is null or audio_duration_ms between 1 and 120000);

alter table public.community_posts
  drop constraint if exists community_posts_audio_duration_check;
alter table public.community_posts
  add constraint community_posts_audio_duration_check
  check (audio_duration_ms is null or audio_duration_ms between 1 and 120000);

alter table public.community_announcements
  drop constraint if exists community_announcements_audio_duration_check;
alter table public.community_announcements
  add constraint community_announcements_audio_duration_check
  check (audio_duration_ms is null or audio_duration_ms between 1 and 120000);

alter table public.app_news
  drop constraint if exists app_news_audio_duration_check;
alter table public.app_news
  add constraint app_news_audio_duration_check
  check (audio_duration_ms is null or audio_duration_ms between 1 and 120000);

-- Uploaders can only write inside their own UID folder. Reads are checked
-- against the owning content row and its existing RLS visibility rules.
drop policy if exists "voice notes upload own folder" on storage.objects;
create policy "voice notes upload own folder"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'voice-notes'
  and (storage.foldername(name))[1] = auth.uid()::text
);

drop policy if exists "voice notes read accessible content" on storage.objects;
create policy "voice notes read accessible content"
on storage.objects for select to authenticated
using (
  bucket_id = 'voice-notes'
  and (
    exists (
      select 1 from public.direct_messages m
      where m.audio_path = name
    )
    or exists (
      select 1 from public.community_group_messages m
      where m.audio_path = name
    )
    or exists (
      select 1 from public.community_posts p
      where p.audio_path = name
        and (
          p.moderation_status = 'approved'
          or private.is_admin()
        )
    )
    or exists (
      select 1 from public.community_announcements a
      where a.audio_path = name and a.is_published = true
    )
    or exists (
      select 1 from public.app_news n
      where n.audio_path = name and n.is_published = true
    )
    or (storage.foldername(name))[1] = auth.uid()::text
  )
);

drop policy if exists "voice notes delete own folder" on storage.objects;
create policy "voice notes delete own folder"
on storage.objects for delete to authenticated
using (
  bucket_id = 'voice-notes'
  and (storage.foldername(name))[1] = auth.uid()::text
);
