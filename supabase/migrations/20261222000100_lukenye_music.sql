-- Curated Lukenye music library. Only published recordings are readable by app users.
create table if not exists public.lukenye_music_tracks (
  id uuid primary key default gen_random_uuid(),
  title text not null check (length(btrim(title)) between 1 and 160),
  artist text not null default '',
  cultural_context text not null default '',
  audio_url text not null check (audio_url ~ '^https://'),
  duration_seconds integer check (duration_seconds is null or duration_seconds > 0),
  is_published boolean not null default false,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);

alter table public.lukenye_music_tracks enable row level security;
grant select on public.lukenye_music_tracks to anon, authenticated;

drop policy if exists "Anyone can read published Lukenye music" on public.lukenye_music_tracks;
create policy "Anyone can read published Lukenye music"
  on public.lukenye_music_tracks
  for select
  to anon, authenticated
  using (is_published = true);

comment on table public.lukenye_music_tracks is
  'Admin-curated Lukenye music. Publish only recordings with documented permission and reviewed cultural metadata.';
