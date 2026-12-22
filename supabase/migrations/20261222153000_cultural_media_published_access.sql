-- A single read policy avoids multiple permissive SELECT policies while
-- allowing owners/admins to review private uploads and readers to access only
-- approved, consented archive media at its configured visibility level.

drop policy if exists cultural_media_read_own_or_admin on storage.objects;
drop policy if exists cultural_media_read_published_archive on storage.objects;
drop policy if exists cultural_media_read_authorized on storage.objects;

create policy cultural_media_read_authorized
on storage.objects for select to anon, authenticated
using (
  bucket_id = 'cultural-media'
  and (
    (storage.foldername(name))[1] = (select auth.uid())::text
    or (select private.is_admin())
    or exists (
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
  )
);
