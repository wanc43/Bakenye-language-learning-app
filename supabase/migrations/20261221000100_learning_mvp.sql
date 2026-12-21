-- Bakenye learning MVP: additive, forward-only migration.
-- Safe to apply to an empty public schema; does not drop or rewrite existing objects.
create extension if not exists pgcrypto;

create table if not exists public.learning_courses (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique,
  title text not null,
  description text not null default '',
  level text not null default 'beginner' check (level in ('beginner','intermediate','advanced')),
  sort_order integer not null default 0,
  is_published boolean not null default false,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.learning_lessons (
  id uuid primary key default gen_random_uuid(),
  course_id uuid not null references public.learning_courses(id) on delete cascade,
  slug text not null,
  title text not null,
  summary text not null default '',
  body text not null default '',
  sort_order integer not null default 0,
  estimated_minutes integer not null default 5 check (estimated_minutes between 1 and 240),
  is_published boolean not null default false,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(course_id, slug)
);

create table if not exists public.learning_exercises (
  id uuid primary key default gen_random_uuid(),
  lesson_id uuid not null references public.learning_lessons(id) on delete cascade,
  prompt text not null,
  exercise_type text not null default 'text' check (exercise_type in ('text','multiple_choice')),
  options jsonb not null default '[]'::jsonb check (jsonb_typeof(options) = 'array'),
  answer_key text,
  explanation text not null default '',
  sort_order integer not null default 0,
  created_at timestamptz not null default now()
);

create table if not exists public.learning_progress (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  lesson_id uuid not null references public.learning_lessons(id) on delete cascade,
  status text not null default 'in_progress' check (status in ('in_progress','completed')),
  score numeric(5,2) check (score is null or (score >= 0 and score <= 100)),
  completed_at timestamptz,
  updated_at timestamptz not null default now(),
  unique(user_id, lesson_id)
);

create index if not exists learning_lessons_course_order_idx on public.learning_lessons(course_id, sort_order);
create index if not exists learning_exercises_lesson_order_idx on public.learning_exercises(lesson_id, sort_order);
create index if not exists learning_progress_user_updated_idx on public.learning_progress(user_id, updated_at desc);

alter table public.learning_courses enable row level security;
alter table public.learning_lessons enable row level security;
alter table public.learning_exercises enable row level security;
alter table public.learning_progress enable row level security;

drop policy if exists "Published courses are public" on public.learning_courses;
create policy "Published courses are public" on public.learning_courses for select to anon, authenticated using (is_published or (select auth.uid()) = created_by);

drop policy if exists "Admins manage courses" on public.learning_courses;
create policy "Admins manage courses" on public.learning_courses for all to authenticated
using (coalesce((auth.jwt() -> 'app_metadata' ->> 'role') in ('admin','super_admin'), false))
with check (coalesce((auth.jwt() -> 'app_metadata' ->> 'role') in ('admin','super_admin'), false));

drop policy if exists "Published lessons are public" on public.learning_lessons;
create policy "Published lessons are public" on public.learning_lessons for select to anon, authenticated
using (is_published and exists (select 1 from public.learning_courses c where c.id = course_id and c.is_published));

drop policy if exists "Admins manage lessons" on public.learning_lessons;
create policy "Admins manage lessons" on public.learning_lessons for all to authenticated
using (coalesce((auth.jwt() -> 'app_metadata' ->> 'role') in ('admin','super_admin'), false))
with check (coalesce((auth.jwt() -> 'app_metadata' ->> 'role') in ('admin','super_admin'), false));

drop policy if exists "Published exercises are public" on public.learning_exercises;
create policy "Published exercises are public" on public.learning_exercises for select to anon, authenticated
using (exists (select 1 from public.learning_lessons l join public.learning_courses c on c.id=l.course_id where l.id=lesson_id and l.is_published and c.is_published));

drop policy if exists "Admins manage exercises" on public.learning_exercises;
create policy "Admins manage exercises" on public.learning_exercises for all to authenticated
using (coalesce((auth.jwt() -> 'app_metadata' ->> 'role') in ('admin','super_admin'), false))
with check (coalesce((auth.jwt() -> 'app_metadata' ->> 'role') in ('admin','super_admin'), false));

drop policy if exists "Learners read own progress" on public.learning_progress;
create policy "Learners read own progress" on public.learning_progress for select to authenticated using ((select auth.uid()) = user_id);

drop policy if exists "Learners create own progress" on public.learning_progress;
create policy "Learners create own progress" on public.learning_progress for insert to authenticated with check ((select auth.uid()) = user_id);

drop policy if exists "Learners update own progress" on public.learning_progress;
create policy "Learners update own progress" on public.learning_progress for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

grant select on public.learning_courses, public.learning_lessons, public.learning_exercises to anon, authenticated;
grant select, insert, update on public.learning_progress to authenticated;
grant insert, update, delete on public.learning_courses, public.learning_lessons, public.learning_exercises to authenticated;
