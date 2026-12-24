create table if not exists public.community_documents (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(btrim(title)) between 3 and 180),
  description text not null default '' check (char_length(description) <= 2000),
  file_name text not null,
  storage_path text not null unique,
  mime_type text not null check (mime_type in (
    'application/pdf',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
  )),
  file_size bigint not null check (file_size between 1 and 26214400),
  uploaded_by uuid not null references public.profiles(id) on delete cascade,
  contributor_display_name text not null default 'Bakenye member',
  review_status text not null default 'pending'
    check (review_status in ('pending', 'approved', 'rejected')),
  is_published boolean not null default false,
  reviewed_by uuid references public.profiles(id) on delete set null,
  reviewed_at timestamptz,
  reviewer_note text,
  created_at timestamptz not null default now()
);

create index if not exists community_documents_published_idx
  on public.community_documents (created_at desc)
  where review_status = 'approved' and is_published = true;
create index if not exists community_documents_uploader_idx
  on public.community_documents (uploaded_by, created_at desc);

alter table public.community_documents enable row level security;
grant select, insert on public.community_documents to authenticated;
grant select on public.community_documents to anon;

drop policy if exists community_documents_read_published_or_owner on public.community_documents;
create policy community_documents_read_published_or_owner
on public.community_documents for select
to anon, authenticated
using (
  (review_status = 'approved' and is_published = true)
  or uploaded_by = (select auth.uid())
  or (select private.is_admin())
);

drop policy if exists community_documents_submit_own on public.community_documents;
create policy community_documents_submit_own
on public.community_documents for insert
to authenticated
with check (
  uploaded_by = (select auth.uid())
  and review_status = 'pending'
  and is_published = false
  and storage_path like ((select auth.uid())::text || '/%')
);

drop policy if exists community_documents_admin_manage on public.community_documents;
create policy community_documents_admin_manage
on public.community_documents for all
to authenticated
using ((select private.is_admin()))
with check ((select private.is_admin()));

create or replace function public.set_community_document_contributor()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.uploaded_by := (select auth.uid());
  new.contributor_display_name := coalesce(
    (select nullif(btrim(p.name), '') from public.profiles p where p.id = (select auth.uid())),
    'Bakenye member'
  );
  return new;
end;
$$;

drop trigger if exists community_documents_set_contributor on public.community_documents;
create trigger community_documents_set_contributor
before insert on public.community_documents
for each row execute function public.set_community_document_contributor();

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'community-documents',
  'community-documents',
  false,
  26214400,
  array[
    'application/pdf',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
  ]
)
on conflict (id) do update
set public = false,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists community_documents_storage_insert_own on storage.objects;
create policy community_documents_storage_insert_own
on storage.objects for insert
to authenticated
with check (
  bucket_id = 'community-documents'
  and (storage.foldername(name))[1] = (select auth.uid())::text
);

drop policy if exists community_documents_storage_read on storage.objects;
create policy community_documents_storage_read
on storage.objects for select
to anon, authenticated
using (
  bucket_id = 'community-documents'
  and (
    (select private.is_admin())
    or (storage.foldername(name))[1] = (select auth.uid())::text
    or exists (
      select 1
      from public.community_documents d
      where d.storage_path = name
        and d.review_status = 'approved'
        and d.is_published = true
    )
  )
);

drop policy if exists community_documents_storage_delete_own on storage.objects;
create policy community_documents_storage_delete_own
on storage.objects for delete
to authenticated
using (
  bucket_id = 'community-documents'
  and (
    (storage.foldername(name))[1] = (select auth.uid())::text
    or (select private.is_admin())
  )
);
