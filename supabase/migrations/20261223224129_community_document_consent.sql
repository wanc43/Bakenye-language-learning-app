alter table public.community_documents
  add column if not exists permission_confirmed boolean not null default false;

alter table public.community_documents
  add constraint community_documents_permission_confirmed_check
  check (permission_confirmed = true);

drop policy if exists community_documents_submit_own on public.community_documents;
create policy community_documents_submit_own
on public.community_documents for insert
to authenticated
with check (
  uploaded_by = (select auth.uid())
  and review_status = 'pending'
  and is_published = false
  and permission_confirmed = true
  and storage_path like ((select auth.uid())::text || '/%')
);
