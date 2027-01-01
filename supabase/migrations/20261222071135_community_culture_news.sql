
-- Bakenye community, culture archive, events and editorial news.
-- User submissions remain unpublished until an authorized editor approves them.

create table if not exists public.cultural_records (
  id uuid primary key default gen_random_uuid(),
  record_type text not null check (record_type in ('article','oral_history','clan_history','archive_item','language_resource')),
  title text not null check (length(btrim(title)) between 3 and 180),
  summary text not null default '',
  body text not null default '',
  language_code text not null default 'en',
  contributor_display_name text,
  contributor_role text check (contributor_role is null or contributor_role in ('elder','native_speaker','cultural_leader','historian','community_member','institution')),
  source_attribution text not null default '',
  source_reference text not null default '',
  permission_confirmed boolean not null default false,
  access_level text not null default 'public' check (access_level in ('public','community','restricted')),
  review_status text not null default 'pending' check (review_status in ('pending','in_review','approved','rejected')),
  is_published boolean not null default false,
  audio_url text check (audio_url is null or audio_url ~ '^https://'),
  media_url text check (media_url is null or media_url ~ '^https://'),
  created_by uuid references public.profiles(id) on delete set null,
  published_by uuid references public.profiles(id) on delete set null,
  published_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint cultural_records_publication_guard check (
    not is_published or (review_status = 'approved' and permission_confirmed = true)
  )
);

create table if not exists public.cultural_submissions (
  id uuid primary key default gen_random_uuid(),
  submitted_by uuid not null references public.profiles(id) on delete cascade,
  submission_type text not null check (submission_type in ('article','oral_history','clan_history','archive_item','language_resource','audio_recording')),
  title text not null check (length(btrim(title)) between 3 and 180),
  content text not null check (length(btrim(content)) between 20 and 30000),
  contributor_display_name text,
  contributor_role text check (contributor_role is null or contributor_role in ('elder','native_speaker','cultural_leader','historian','community_member','institution')),
  source_attribution text not null default '',
  permission_confirmed boolean not null default false,
  audio_url text check (audio_url is null or audio_url ~ '^https://'),
  media_url text check (media_url is null or media_url ~ '^https://'),
  review_status text not null default 'pending' check (review_status in ('pending','in_review','approved','rejected')),
  reviewer_note text,
  reviewed_by uuid references public.profiles(id) on delete set null,
  reviewed_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.community_announcements (
  id uuid primary key default gen_random_uuid(),
  title text not null check (length(btrim(title)) between 3 and 180),
  body text not null check (length(btrim(body)) between 1 and 10000),
  category text not null default 'community' check (category in ('community','learning','heritage','safety')),
  is_published boolean not null default false,
  starts_at timestamptz,
  ends_at timestamptz,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  constraint community_announcement_dates check (ends_at is null or starts_at is null or ends_at > starts_at)
);

create table if not exists public.community_events (
  id uuid primary key default gen_random_uuid(),
  title text not null check (length(btrim(title)) between 3 and 180),
  description text not null default '',
  venue text not null default '',
  location text not null default '',
  starts_at timestamptz not null,
  ends_at timestamptz,
  organizer text not null default '',
  registration_url text check (registration_url is null or registration_url ~ '^https://'),
  status text not null default 'draft' check (status in ('draft','published','cancelled')),
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  constraint community_event_dates check (ends_at is null or ends_at > starts_at)
);

create table if not exists public.community_posts (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references public.profiles(id) on delete cascade,
  title text not null default '' check (length(title) <= 160),
  body text not null check (length(btrim(body)) between 3 and 4000),
  category text not null default 'discussion' check (category in ('discussion','language','heritage','diaspora','question')),
  moderation_status text not null default 'pending' check (moderation_status in ('pending','approved','rejected','hidden')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.community_reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  post_id uuid not null references public.community_posts(id) on delete cascade,
  reason text not null check (reason in ('harassment','hate','spam','misinformation','privacy','other')),
  details text not null default '' check (length(details) <= 2000),
  status text not null default 'open' check (status in ('open','under_review','resolved','dismissed')),
  reviewed_by uuid references public.profiles(id) on delete set null,
  resolution_note text,
  created_at timestamptz not null default now(),
  reviewed_at timestamptz,
  constraint community_report_once unique (reporter_id, post_id)
);

create table if not exists public.app_news (
  id uuid primary key default gen_random_uuid(),
  title text not null check (length(btrim(title)) between 3 and 180),
  summary text not null default '',
  body text not null check (length(btrim(body)) between 1 and 12000),
  category text not null default 'update' check (category in ('update','learning','heritage','community','partnership')),
  is_published boolean not null default false,
  published_at timestamptz,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  constraint app_news_publication_guard check (not is_published or published_at is not null)
);

create index if not exists cultural_records_publication_idx on public.cultural_records (access_level, published_at desc) where is_published and review_status = 'approved';
create index if not exists cultural_submissions_owner_idx on public.cultural_submissions (submitted_by, created_at desc);
create index if not exists community_announcements_feed_idx on public.community_announcements (starts_at desc) where is_published;
create index if not exists community_events_feed_idx on public.community_events (starts_at asc) where status = 'published';
create index if not exists community_posts_feed_idx on public.community_posts (created_at desc) where moderation_status = 'approved';
create index if not exists community_reports_queue_idx on public.community_reports (status, created_at desc);
create index if not exists app_news_feed_idx on public.app_news (published_at desc) where is_published;

alter table public.cultural_records enable row level security;
alter table public.cultural_submissions enable row level security;
alter table public.community_announcements enable row level security;
alter table public.community_events enable row level security;
alter table public.community_posts enable row level security;
alter table public.community_reports enable row level security;
alter table public.app_news enable row level security;

drop policy if exists cultural_records_read_published on public.cultural_records;
create policy cultural_records_read_published on public.cultural_records
for select to anon, authenticated
using (
  is_published = true and review_status = 'approved' and permission_confirmed = true
  and (access_level = 'public' or (access_level = 'community' and auth.uid() is not null)
       or (access_level = 'restricted' and (select private.is_admin())))
);

drop policy if exists cultural_records_admin_manage on public.cultural_records;
create policy cultural_records_admin_manage on public.cultural_records
for all to authenticated
using ((select private.is_admin()))
with check ((select private.is_admin()));

drop policy if exists cultural_submissions_insert_own on public.cultural_submissions;
create policy cultural_submissions_insert_own on public.cultural_submissions
for insert to authenticated
with check (submitted_by = (select auth.uid()) and permission_confirmed = true and review_status = 'pending');

drop policy if exists cultural_submissions_read_own_or_admin on public.cultural_submissions;
create policy cultural_submissions_read_own_or_admin on public.cultural_submissions
for select to authenticated
using (submitted_by = (select auth.uid()) or (select private.is_admin()));

drop policy if exists cultural_submissions_admin_manage on public.cultural_submissions;
create policy cultural_submissions_admin_manage on public.cultural_submissions
for update to authenticated
using ((select private.is_admin()))
with check ((select private.is_admin()));

drop policy if exists community_announcements_read_published on public.community_announcements;
create policy community_announcements_read_published on public.community_announcements
for select to anon, authenticated using (
  is_published = true and (starts_at is null or starts_at <= now()) and (ends_at is null or ends_at > now())
);

drop policy if exists community_announcements_admin_manage on public.community_announcements;
create policy community_announcements_admin_manage on public.community_announcements
for all to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));

drop policy if exists community_events_read_published on public.community_events;
create policy community_events_read_published on public.community_events
for select to anon, authenticated using (status = 'published');

drop policy if exists community_events_admin_manage on public.community_events;
create policy community_events_admin_manage on public.community_events
for all to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));

drop policy if exists community_posts_read_approved_or_own on public.community_posts;
create policy community_posts_read_approved_or_own on public.community_posts
for select to authenticated using (
  moderation_status = 'approved' or author_id = (select auth.uid()) or (select private.is_admin())
);

drop policy if exists community_posts_insert_pending_own on public.community_posts;
create policy community_posts_insert_pending_own on public.community_posts
for insert to authenticated with check (
  author_id = (select auth.uid()) and moderation_status = 'pending'
);

drop policy if exists community_posts_update_own_pending on public.community_posts;
create policy community_posts_update_own_pending on public.community_posts
for update to authenticated using (
  author_id = (select auth.uid()) and moderation_status = 'pending'
) with check (
  author_id = (select auth.uid()) and moderation_status = 'pending'
);

drop policy if exists community_posts_admin_manage on public.community_posts;
create policy community_posts_admin_manage on public.community_posts
for all to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));

drop policy if exists community_reports_insert_own on public.community_reports;
create policy community_reports_insert_own on public.community_reports
for insert to authenticated with check (reporter_id = (select auth.uid()));

drop policy if exists community_reports_read_own_or_admin on public.community_reports;
create policy community_reports_read_own_or_admin on public.community_reports
for select to authenticated using (reporter_id = (select auth.uid()) or (select private.is_admin()));

drop policy if exists community_reports_admin_manage on public.community_reports;
create policy community_reports_admin_manage on public.community_reports
for update to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));

drop policy if exists app_news_read_published on public.app_news;
create policy app_news_read_published on public.app_news
for select to anon, authenticated using (is_published = true and published_at <= now());

drop policy if exists app_news_admin_manage on public.app_news;
create policy app_news_admin_manage on public.app_news
for all to authenticated using ((select private.is_admin())) with check ((select private.is_admin()));

grant select on public.cultural_records, public.community_announcements, public.community_events, public.app_news to anon, authenticated;
grant select, insert on public.cultural_submissions to authenticated;
grant update on public.cultural_submissions to authenticated;
grant select, insert, update on public.community_posts to authenticated;
grant select, insert, update on public.community_reports to authenticated;
grant insert, update, delete on public.cultural_records, public.community_announcements, public.community_events, public.app_news to authenticated;
