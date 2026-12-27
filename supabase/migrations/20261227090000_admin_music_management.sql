-- Admin-managed Lukenye music catalogue and public playback assets.
-- Metadata changes remain restricted to active admins; public users can only read published tracks.
alter table public.lukenye_music_tracks
  add column if not exists album text not null default '',
  add column if not exists cover_image_url text,
  add column if not exists audio_storage_path text,
  add column if not exists cover_storage_path text,
  add column if not exists permission_confirmed boolean not null default false;

create index if not exists lukenye_music_tracks_published_created_idx
  on public.lukenye_music_tracks (created_at desc)
  where is_published = true;

drop policy if exists "Active admins manage Lukenye music" on public.lukenye_music_tracks;
create policy "Active admins manage Lukenye music"
  on public.lukenye_music_tracks
  for all
  to authenticated
  using ((select private."current_role"()) in ('admin', 'super_admin'))
  with check ((select private."current_role"()) in ('admin', 'super_admin'));

alter table public.lukenye_music_tracks
  drop constraint if exists lukenye_music_permission_before_publish;
alter table public.lukenye_music_tracks
  add constraint lukenye_music_permission_before_publish
  check (not is_published or permission_confirmed);

grant insert, update, delete on public.lukenye_music_tracks to authenticated;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'lukenye-music',
  'lukenye-music',
  true,
  52428800,
  array[
    'audio/mpeg',
    'audio/mp4',
    'audio/wav',
    'audio/x-wav',
    'audio/ogg',
    'image/jpeg',
    'image/png',
    'image/webp'
  ]
)
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "Active admins upload Lukenye music files" on storage.objects;
create policy "Active admins upload Lukenye music files"
  on storage.objects
  for insert
  to authenticated
  with check (
    bucket_id = 'lukenye-music'
    and (select private."current_role"()) in ('admin', 'super_admin')
  );

drop policy if exists "Active admins delete Lukenye music files" on storage.objects;
create policy "Active admins delete Lukenye music files"
  on storage.objects
  for delete
  to authenticated
  using (
    bucket_id = 'lukenye-music'
    and (select private."current_role"()) in ('admin', 'super_admin')
  );

comment on column public.lukenye_music_tracks.album is
  'Album or collection name supplied by the music editor.';
comment on column public.lukenye_music_tracks.audio_storage_path is
  'Storage path for the uploaded source audio in the lukenye-music bucket.';
comment on column public.lukenye_music_tracks.cover_storage_path is
  'Storage path for the uploaded album cover in the lukenye-music bucket.';
