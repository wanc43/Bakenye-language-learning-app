-- Prevent contributors from deleting a video object while a clip row
-- still references it. Delete the clip record through an authorized workflow
-- before removing the underlying object, so a published feed item cannot point
-- at a missing file.
drop policy if exists "Video owners delete own clips" on storage.objects;
create policy "Video owners delete unreferenced clip files"
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'community-videos'
    and not exists (
      select 1
        from public.video_clips vc
       where vc.storage_path = name
    )
    and (
      (storage.foldername(name))[1] = (select auth.uid())::text
      or private.is_admin()
    )
  );
