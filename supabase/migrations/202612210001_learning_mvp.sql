-- Bakenye learning MVP: additive migration only.
-- Apply after reviewing this file. It does not drop or rewrite existing tables.
create extension if not exists pgcrypto;

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

create table if not exists private.learning_admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  granted_at timestamptz not null default now()
);
revoke all on private.learning_admins from public, anon, authenticated;

create or replace function private.is_learning_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from private.learning_admins a
    where a.user_id = (select auth.uid())
  );
$$;
revoke all on function private.is_learning_admin() from public;
grant usage on schema private to anon, authenticated;
grant execute on function private.is_learning_admin() to anon, authenticated;

create table if not exists public.learning_courses (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  description text not null default '',
  level text not null default 'beginner'
    check (level in ('beginner','intermediate','advanced')),
  status text not null default 'draft'
    check (status in ('draft','published','archived')),
  sort_order integer not null default 0,
  published_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.learning_paths (
  id uuid primary key default gen_random_uuid(),
  course_id uuid not null references public.learning_courses(id) on delete cascade,
  title text not null,
  description text not null default '',
  sort_order integer not null default 0,
  status text not null default 'draft'
    check (status in ('draft','published','archived')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.learning_lessons (
  id uuid primary key default gen_random_uuid(),
  path_id uuid not null references public.learning_paths(id) on delete cascade,
  title text not null,
  summary text not null default '',
  body_markdown text not null default '',
  duration_minutes integer not null default 5 check (duration_minutes between 1 and 240),
  sort_order integer not null default 0,
  status text not null default 'draft'
    check (status in ('draft','published','archived')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.learning_exercises (
  id uuid primary key default gen_random_uuid(),
  lesson_id uuid not null references public.learning_lessons(id) on delete cascade,
  title text not null default 'Practice',
  prompt text not null,
  exercise_type text not null default 'multiple_choice'
    check (exercise_type in ('multiple_choice','short_answer')),
  options jsonb not null default '[]'::jsonb
    check (jsonb_typeof(options) = 'array'),
  sort_order integer not null default 0,
  status text not null default 'draft'
    check (status in ('draft','published','archived')),
  created_at timestamptz not null default now()
);

-- Answer keys are deliberately outside the exposed public schema.
create table if not exists private.learning_exercise_answers (
  exercise_id uuid primary key references public.learning_exercises(id) on delete cascade,
  answer text not null,
  explanation text not null default ''
);
revoke all on private.learning_exercise_answers from public, anon, authenticated;

create table if not exists public.learning_lesson_completions (
  user_id uuid not null references auth.users(id) on delete cascade,
  lesson_id uuid not null references public.learning_lessons(id) on delete cascade,
  completed_at timestamptz not null default now(),
  primary key (user_id, lesson_id)
);

create index if not exists learning_paths_course_order_idx
  on public.learning_paths(course_id, sort_order);
create index if not exists learning_lessons_path_order_idx
  on public.learning_lessons(path_id, sort_order);
create index if not exists learning_exercises_lesson_order_idx
  on public.learning_exercises(lesson_id, sort_order);
create index if not exists learning_completions_user_idx
  on public.learning_lesson_completions(user_id, completed_at desc);

alter table public.learning_courses enable row level security;
alter table public.learning_paths enable row level security;
alter table public.learning_lessons enable row level security;
alter table public.learning_exercises enable row level security;
alter table public.learning_lesson_completions enable row level security;

drop policy if exists "Published courses are readable" on public.learning_courses;
create policy "Published courses are readable" on public.learning_courses
for select to anon, authenticated
using (status = 'published' or (select private.is_learning_admin()));
drop policy if exists "Learning admins manage courses" on public.learning_courses;
create policy "Learning admins manage courses" on public.learning_courses
for all to authenticated
using ((select private.is_learning_admin()))
with check ((select private.is_learning_admin()));

drop policy if exists "Published paths are readable" on public.learning_paths;
create policy "Published paths are readable" on public.learning_paths
for select to anon, authenticated
using (
  status = 'published'
  and exists (select 1 from public.learning_courses c
              where c.id = course_id and c.status = 'published')
  or (select private.is_learning_admin())
);
drop policy if exists "Learning admins manage paths" on public.learning_paths;
create policy "Learning admins manage paths" on public.learning_paths
for all to authenticated
using ((select private.is_learning_admin()))
with check ((select private.is_learning_admin()));

drop policy if exists "Published lessons are readable" on public.learning_lessons;
create policy "Published lessons are readable" on public.learning_lessons
for select to anon, authenticated
using (
  status = 'published'
  and exists (
    select 1 from public.learning_paths p
    join public.learning_courses c on c.id = p.course_id
    where p.id = path_id and p.status = 'published' and c.status = 'published'
  )
  or (select private.is_learning_admin())
);
drop policy if exists "Learning admins manage lessons" on public.learning_lessons;
create policy "Learning admins manage lessons" on public.learning_lessons
for all to authenticated
using ((select private.is_learning_admin()))
with check ((select private.is_learning_admin()));

drop policy if exists "Published exercises are readable" on public.learning_exercises;
create policy "Published exercises are readable" on public.learning_exercises
for select to anon, authenticated
using (
  status = 'published'
  and exists (
    select 1 from public.learning_lessons l
    join public.learning_paths p on p.id = l.path_id
    join public.learning_courses c on c.id = p.course_id
    where l.id = lesson_id and l.status = 'published'
      and p.status = 'published' and c.status = 'published'
  )
  or (select private.is_learning_admin())
);
drop policy if exists "Learning admins manage exercises" on public.learning_exercises;
create policy "Learning admins manage exercises" on public.learning_exercises
for all to authenticated
using ((select private.is_learning_admin()))
with check ((select private.is_learning_admin()));

drop policy if exists "Learners read own completions" on public.learning_lesson_completions;
create policy "Learners read own completions" on public.learning_lesson_completions
for select to authenticated
using ((select auth.uid()) = user_id);
drop policy if exists "Learners add own completions" on public.learning_lesson_completions;
create policy "Learners add own completions" on public.learning_lesson_completions
for insert to authenticated
with check ((select auth.uid()) = user_id);
drop policy if exists "Learners remove own completions" on public.learning_lesson_completions;
create policy "Learners remove own completions" on public.learning_lesson_completions
for delete to authenticated
using ((select auth.uid()) = user_id);

create or replace function public.check_learning_answer(
  p_exercise_id uuid,
  p_answer text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_expected text;
  v_explanation text;
  v_correct boolean;
begin
  select a.answer, a.explanation
    into v_expected, v_explanation
  from private.learning_exercise_answers a
  join public.learning_exercises e on e.id = a.exercise_id
  join public.learning_lessons l on l.id = e.lesson_id
  join public.learning_paths p on p.id = l.path_id
  join public.learning_courses c on c.id = p.course_id
  where a.exercise_id = p_exercise_id
    and e.status = 'published'
    and l.status = 'published'
    and p.status = 'published'
    and c.status = 'published';

  if not found then
    raise exception 'Exercise not found or not published';
  end if;

  v_correct := lower(trim(coalesce(p_answer, ''))) = lower(trim(v_expected));
  return jsonb_build_object('correct', v_correct, 'explanation', v_explanation);
end;
$$;
revoke all on function public.check_learning_answer(uuid, text) from public;
grant execute on function public.check_learning_answer(uuid, text) to anon, authenticated;

grant select on public.learning_courses, public.learning_paths,
  public.learning_lessons, public.learning_exercises to anon, authenticated;
grant select, insert, delete on public.learning_lesson_completions to authenticated;
grant usage on schema public to anon, authenticated;

comment on schema private is 'Non-exposed Bakenye application data, including learning answer keys and trusted admin assignments.';
comment on table public.learning_courses is 'Published learning courses for the Bakenye language learning experience.';
comment on table public.learning_lesson_completions is 'Per-user lesson completion records; only the owner can read or modify.';
