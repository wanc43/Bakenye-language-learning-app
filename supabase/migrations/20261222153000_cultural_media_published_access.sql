-- Separate anonymous access from authenticated owner/admin access so
-- anonymous requests never need EXECUTE on the private admin helper.

drop policy if exists cultural_media_read_own_or_admin on storage.objects;
drop policy if exists cultural_media_read_published_archive on storage.objects;
drop policy if exists cultural_media_read_authorized on storage.objects;
drop policy if exists cultural_media_read_authenticated on storage.objects;
drop policy if exists cultural_media_read_public on storage.objects;

create policy cultural_media_read_authenticated
on storage.objects for select to authenticated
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
        and record.access_level in ('public','community')
    )
  )
);

create policy cultural_media_read_public
on storage.objects for select to anon
using (
  bucket_id = 'cultural-media'
  and exists (
    select 1
    from public.cultural_records as record
    where record.media_path = storage.objects.name
      and record.is_published = true
      and record.review_status = 'approved'
      and record.permission_confirmed = true
      and record.access_level = 'public'
  )
);
