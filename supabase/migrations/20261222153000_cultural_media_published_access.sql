-- Published archive media is readable only when the linked cultural record
-- is approved, consented and within the caller's access level. Pending uploads
-- remain private because they have no published cultural_records row.

drop policy if exists cultural_media_read_published_archive on storage.objects;
create policy cultural_media_read_published_archive
on storage.objects for select to anon, authenticated
using (
  bucket_id = 'cultural-media'
  and exists (
    select 1
    from public.cultural_records as record
    where record.media_path = storage.objects.name
      and record.is_published = true
      and record.review_status = 'approved'
      and record.permission_confirmed = true
      and (
        record.access_level = 'public'
        or (
          record.access_level = 'community'
          and (select auth.uid()) is not null
        )
      )
  )
);
