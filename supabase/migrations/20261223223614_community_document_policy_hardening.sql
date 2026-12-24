grant select, insert, update, delete on public.community_documents to authenticated;

drop policy if exists community_documents_read_published_or_owner on public.community_documents;
create policy community_documents_read_published
on public.community_documents for select
to anon, authenticated
using (review_status = 'approved' and is_published = true);

create policy community_documents_read_own
on public.community_documents for select
to authenticated
using (uploaded_by = (select auth.uid()));

drop policy if exists community_documents_storage_read on storage.objects;
create policy community_documents_storage_read_published
on storage.objects for select
to anon
using (
  bucket_id = 'community-documents'
  and exists (
    select 1 from public.community_documents d
    where d.storage_path = name
      and d.review_status = 'approved'
      and d.is_published = true
  )
);

create policy community_documents_storage_read_authenticated
on storage.objects for select
to authenticated
using (
  bucket_id = 'community-documents'
  and (
    (storage.foldername(name))[1] = (select auth.uid())::text
    or (select private.is_admin())
    or exists (
      select 1 from public.community_documents d
      where d.storage_path = name
        and d.review_status = 'approved'
        and d.is_published = true
    )
  )
);
