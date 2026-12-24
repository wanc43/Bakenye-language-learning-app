-- Private, editor-managed vocabulary recordings. No overwrite: each revision gets a new path.
insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values ('learning-audio','learning-audio',false,5242880,array['audio/mpeg','audio/mp4','audio/wav','audio/x-wav','audio/ogg'])
on conflict (id) do nothing;

alter table public.learning_pronunciation_entries add column if not exists storage_path text;
create unique index if not exists learning_pronunciation_storage_path_unique
on public.learning_pronunciation_entries(storage_path) where storage_path is not null;

create policy "learning_audio_editor_insert" on storage.objects for insert to authenticated
with check (bucket_id = 'learning-audio' and (select public.is_learning_editor())
  and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "learning_audio_editor_delete" on storage.objects for delete to authenticated
using (bucket_id = 'learning-audio' and (select public.is_learning_editor())
  and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "learning_audio_read" on storage.objects for select to authenticated
using (bucket_id = 'learning-audio' and (
  (select public.is_learning_editor()) or exists (
    select 1 from public.learning_pronunciation_entries e
    where e.storage_path = objects.name and e.review_status = 'approved' and e.is_demo = false
  )
));
