drop policy if exists "voice notes delete own folder" on storage.objects;
create policy "voice notes delete unreferenced own files"
on storage.objects for delete to authenticated
using (
  bucket_id = 'voice-notes'
  and (storage.foldername(name))[1] = auth.uid()::text
  and not exists (select 1 from public.direct_messages m where m.audio_path = storage.objects.name)
  and not exists (select 1 from public.community_group_messages m where m.audio_path = storage.objects.name)
  and not exists (select 1 from public.community_posts p where p.audio_path = storage.objects.name)
  and not exists (select 1 from public.community_announcements a where a.audio_path = storage.objects.name)
  and not exists (select 1 from public.app_news n where n.audio_path = storage.objects.name)
);
