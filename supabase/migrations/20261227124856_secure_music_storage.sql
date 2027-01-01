-- Keep unpublished music files private. Public playback uses short-lived signed URLs
-- only for files referenced by published catalogue rows.
update storage.buckets
set public = false
where id = 'lukenye-music';

alter table public.lukenye_music_tracks
  alter column audio_url drop not null;

drop policy if exists "Published Lukenye music files are readable" on storage.objects;
create policy "Published Lukenye music files are readable"
  on storage.objects
  for select
  to anon, authenticated
  using (
    bucket_id = 'lukenye-music'
    and (
      exists (
        select 1
        from public.lukenye_music_tracks t
        where t.audio_storage_path = objects.name
          and t.is_published = true
      )
      or exists (
        select 1
        from public.lukenye_music_tracks t
        where t.cover_storage_path = objects.name
          and t.is_published = true
      )
      or (select private."current_role"()) in ('admin', 'super_admin')
    )
  );
