create extension if not exists pg_trgm with schema extensions;

alter table public.member_profiles
  add column if not exists avatar_path text,
  add column if not exists last_seen_at timestamptz;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.member_profiles'::regclass
      and conname = 'member_profiles_avatar_path_owner_check'
  ) then
    alter table public.member_profiles
      add constraint member_profiles_avatar_path_owner_check
      check (avatar_path is null or avatar_path like user_id::text || '/%');
  end if;
end;
$$;

create index if not exists member_profiles_discovery_search_idx
  on public.member_profiles using gin (username extensions.gin_trgm_ops, display_name extensions.gin_trgm_ops)
  where is_discoverable = true;

create index if not exists member_profiles_online_status_idx
  on public.member_profiles (last_seen_at desc)
  where is_discoverable = true and show_online_status = true;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'member-avatars',
  'member-avatars',
  false,
  5242880,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update
set public = false,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists member_avatars_upload_own on storage.objects;
create policy member_avatars_upload_own
on storage.objects for insert
to authenticated
with check (
  bucket_id = 'member-avatars'
  and (storage.foldername(name))[1] = (select auth.uid())::text
);

drop policy if exists member_avatars_read_visible_profile on storage.objects;
create policy member_avatars_read_visible_profile
on storage.objects for select
to authenticated
using (
  bucket_id = 'member-avatars'
  and exists (
    select 1
    from public.member_profiles mp
    where mp.user_id::text = (storage.foldername(name))[1]
      and mp.avatar_path = name
  )
);

drop policy if exists member_avatars_update_own on storage.objects;
create policy member_avatars_update_own
on storage.objects for update
to authenticated
using (
  bucket_id = 'member-avatars'
  and (storage.foldername(name))[1] = (select auth.uid())::text
)
with check (
  bucket_id = 'member-avatars'
  and (storage.foldername(name))[1] = (select auth.uid())::text
);

drop policy if exists member_avatars_delete_own on storage.objects;
create policy member_avatars_delete_own
on storage.objects for delete
to authenticated
using (
  bucket_id = 'member-avatars'
  and (storage.foldername(name))[1] = (select auth.uid())::text
);
