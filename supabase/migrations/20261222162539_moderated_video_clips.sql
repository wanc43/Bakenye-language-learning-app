-- Moderated short-form video feed for Bakenye Clips.
create table if not exists public.video_clips (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(trim(title)) between 3 and 120),
  caption text not null default '' check (char_length(caption) <= 1200),
  storage_path text not null unique,
  created_by uuid not null references auth.users(id) on delete cascade,
  review_status text not null default 'pending'
    check (review_status in ('pending','approved','rejected')),
  is_published boolean not null default false,
  created_at timestamptz not null default now(),
  reviewed_by uuid references auth.users(id),
  reviewed_at timestamptz,
  constraint video_clips_publish_requires_approval
    check (not is_published or review_status = 'approved')
);

create index if not exists video_clips_published_created_idx
  on public.video_clips (created_at desc)
  where review_status = 'approved' and is_published = true;

alter table public.video_clips enable row level security;

grant select on public.video_clips to anon, authenticated;
grant insert, update, select on public.video_clips to authenticated;

drop policy if exists "Published clips are readable" on public.video_clips;
create policy "Published clips are readable"
  on public.video_clips for select to anon, authenticated
  using (review_status = 'approved' and is_published = true);

drop policy if exists "Contributors read their own clips" on public.video_clips;
create policy "Contributors read their own clips"
  on public.video_clips for select to authenticated
  using (created_by = (select auth.uid()));

drop policy if exists "Contributors submit clips" on public.video_clips;
create policy "Contributors submit clips"
  on public.video_clips for insert to authenticated
  with check (
    created_by = (select auth.uid())
    and review_status = 'pending'
    and is_published = false
  );

drop policy if exists "Admins read all clips" on public.video_clips;
create policy "Admins read all clips"
  on public.video_clips for select to authenticated
  using (private.is_admin());

drop policy if exists "Admins moderate clips" on public.video_clips;
create policy "Admins moderate clips"
  on public.video_clips for update to authenticated
  using (private.is_admin())
  with check (private.is_admin());

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('community-videos', 'community-videos', false, 104857600,
  array['video/mp4','video/webm','video/quicktime'])
on conflict (id) do update set
  public = false,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "Video owners and viewers read clip files" on storage.objects;
create policy "Video owners and viewers read clip files"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'community-videos'
    and (
      (storage.foldername(name))[1] = (select auth.uid())::text
      or private.is_admin()
      or exists (
        select 1 from public.video_clips vc
        where vc.storage_path = name
          and vc.review_status = 'approved'
          and vc.is_published = true
      )
    )
  );

drop policy if exists "Video contributors upload own clips" on storage.objects;
create policy "Video contributors upload own clips"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'community-videos'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

drop policy if exists "Video owners delete own clips" on storage.objects;
create policy "Video owners delete own clips"
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'community-videos'
    and (
      (storage.foldername(name))[1] = (select auth.uid())::text
      or private.is_admin()
    )
  );

-- Anonymous playback is limited to approved, published clip objects.
drop policy if exists "Anonymous viewers read published video files" on storage.objects;
create policy "Anonymous viewers read published video files"
  on storage.objects for select to anon
  using (
    bucket_id = 'community-videos'
    and exists (
      select 1 from public.video_clips vc
      where vc.storage_path = name
        and vc.review_status = 'approved'
        and vc.is_published = true
    )
  );
