-- Record contributor consent and enforce it at the database boundary.
alter table public.video_clips
  add column if not exists permission_confirmed boolean not null default false;

drop policy if exists "Contributors submit clips" on public.video_clips;
create policy "Contributors submit clips"
  on public.video_clips for insert to authenticated
  with check (
    created_by = (select auth.uid())
    and storage_path like ((select auth.uid())::text || '/%')
    and review_status = 'pending'
    and is_published = false
    and permission_confirmed = true
  );
