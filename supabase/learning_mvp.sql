-- Bakenye Learning MVP
-- Additive schema only. This file does not drop or replace existing objects.
-- Apply after reviewing the project-specific admin bootstrap instructions below.

begin;

create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to authenticated;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text,
  name text,
  avatar_url text,
  role text not null default 'learner'
    check (role in ('learner','admin','super_admin')),
  status text not null default 'active'
    check (status in ('active','suspended','pending')),
  created_at timestamptz not null default now()
);

create table if not exists public.learning_paths (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  description text not null default '',
  sort_order integer not null default 0,
  is_published boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.learning_modules (
  id uuid primary key default gen_random_uuid(),
  path_id uuid not null references public.learning_paths(id) on delete cascade,
  title text not null,
  description text not null default '',
  sort_order integer not null default 0,
  is_published boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.lessons (
  id uuid primary key default gen_random_uuid(),
  module_id uuid not null references public.learning_modules(id) on delete cascade,
  title text not null,
  summary text not null default '',
  body text not null default '',
  sort_order integer not null default 0,
  estimated_minutes integer not null default 5 check (estimated_minutes between 1 and 240),
  is_published boolean not null default false,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.exercises (
  id uuid primary key default gen_random_uuid(),
  lesson_id uuid not null references public.lessons(id) on delete cascade,
  prompt text not null,
  explanation text not null default '',
  sort_order integer not null default 0,
  is_published boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.exercise_options (
  id uuid primary key default gen_random_uuid(),
  exercise_id uuid not null references public.exercises(id) on delete cascade,
  option_text text not null,
  sort_order integer not null default 0
);

-- Answer keys are deliberately separated from public exercise options.
create table if not exists public.exercise_answer_keys (
  exercise_id uuid primary key references public.exercises(id) on delete cascade,
  correct_option_id uuid not null references public.exercise_options(id) on delete cascade
);

create table if not exists public.lesson_progress (
  user_id uuid not null references auth.users(id) on delete cascade,
  lesson_id uuid not null references public.lessons(id) on delete cascade,
  completed_at timestamptz,
  last_score integer check (last_score between 0 and 100),
  updated_at timestamptz not null default now(),
  primary key (user_id, lesson_id)
);

create index if not exists learning_modules_path_order_idx
  on public.learning_modules(path_id, sort_order);
create index if not exists lessons_module_order_idx
  on public.lessons(module_id, sort_order);
create index if not exists exercises_lesson_order_idx
  on public.exercises(lesson_id, sort_order);
create index if not exists exercise_options_exercise_order_idx
  on public.exercise_options(exercise_id, sort_order);
create index if not exists lesson_progress_user_updated_idx
  on public.lesson_progress(user_id, updated_at desc);

create or replace function private.current_role()
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select p.role
  from public.profiles as p
  where p.id = (select auth.uid())
    and p.status = 'active'
  limit 1;
$$;

create or replace function private.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(private.current_role() in ('admin','super_admin'), false);
$$;

revoke all on function private.current_role() from public;
revoke all on function private.is_admin() from public;
grant execute on function private.current_role() to authenticated;
grant execute on function private.is_admin() to authenticated;

create or replace function private.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, email, name, role)
  values (
    new.id,
    new.email,
    coalesce(new.raw_user_meta_data ->> 'full_name', ''),
    'learner'
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

revoke all on function private.handle_new_user() from public;

drop trigger if exists bakenye_create_profile_after_signup on auth.users;
create trigger bakenye_create_profile_after_signup
  after insert on auth.users
  for each row execute function private.handle_new_user();

alter table public.profiles enable row level security;
alter table public.learning_paths enable row level security;
alter table public.learning_modules enable row level security;
alter table public.lessons enable row level security;
alter table public.exercises enable row level security;
alter table public.exercise_options enable row level security;
alter table public.exercise_answer_keys enable row level security;
alter table public.lesson_progress enable row level security;

drop policy if exists "profiles_read_self_or_admin" on public.profiles;
create policy "profiles_read_self_or_admin"
  on public.profiles for select to authenticated
  using (id = (select auth.uid()) or (select private.is_admin()));

drop policy if exists "profiles_update_self_without_role_change_or_admin" on public.profiles;
create policy "profiles_update_self_without_role_change_or_admin"
  on public.profiles for update to authenticated
  using (id = (select auth.uid()) or (select private.is_admin()))
  with check (
    (id = (select auth.uid()) and role = (select private.current_role()))
    or (select private.is_admin())
  );

drop policy if exists "published_paths_read" on public.learning_paths;
create policy "published_paths_read"
  on public.learning_paths for select to anon, authenticated
  using (is_published or (select private.is_admin()));
drop policy if exists "admins_manage_paths" on public.learning_paths;
create policy "admins_manage_paths"
  on public.learning_paths for all to authenticated
  using ((select private.is_admin()))
  with check ((select private.is_admin()));

drop policy if exists "published_modules_read" on public.learning_modules;
create policy "published_modules_read"
  on public.learning_modules for select to anon, authenticated
  using (
    (is_published and exists (
      select 1 from public.learning_paths p
      where p.id = path_id and p.is_published
    ))
    or (select private.is_admin())
  );
drop policy if exists "admins_manage_modules" on public.learning_modules;
create policy "admins_manage_modules"
  on public.learning_modules for all to authenticated
  using ((select private.is_admin()))
  with check ((select private.is_admin()));

drop policy if exists "published_lessons_read" on public.lessons;
create policy "published_lessons_read"
  on public.lessons for select to anon, authenticated
  using (
    (is_published and exists (
      select 1
      from public.learning_modules m
      join public.learning_paths p on p.id = m.path_id
      where m.id = module_id and m.is_published and p.is_published
    ))
    or (select private.is_admin())
  );
drop policy if exists "admins_manage_lessons" on public.lessons;
create policy "admins_manage_lessons"
  on public.lessons for all to authenticated
  using ((select private.is_admin()))
  with check ((select private.is_admin()));

drop policy if exists "published_exercises_read" on public.exercises;
create policy "published_exercises_read"
  on public.exercises for select to anon, authenticated
  using (
    (is_published and exists (
      select 1 from public.lessons l
      where l.id = lesson_id and l.is_published
    ))
    or (select private.is_admin())
  );
drop policy if exists "admins_manage_exercises" on public.exercises;
create policy "admins_manage_exercises"
  on public.exercises for all to authenticated
  using ((select private.is_admin()))
  with check ((select private.is_admin()));

drop policy if exists "options_for_published_exercises" on public.exercise_options;
create policy "options_for_published_exercises"
  on public.exercise_options for select to anon, authenticated
  using (
    exists (
      select 1 from public.exercises e
      where e.id = exercise_id and e.is_published
    )
    or (select private.is_admin())
  );
drop policy if exists "admins_manage_options" on public.exercise_options;
create policy "admins_manage_options"
  on public.exercise_options for all to authenticated
  using ((select private.is_admin()))
  with check ((select private.is_admin()));

drop policy if exists "admins_read_answer_keys" on public.exercise_answer_keys;
create policy "admins_read_answer_keys"
  on public.exercise_answer_keys for select to authenticated
  using ((select private.is_admin()));
drop policy if exists "admins_manage_answer_keys" on public.exercise_answer_keys;
create policy "admins_manage_answer_keys"
  on public.exercise_answer_keys for all to authenticated
  using ((select private.is_admin()))
  with check ((select private.is_admin()));

drop policy if exists "learners_read_own_progress" on public.lesson_progress;
create policy "learners_read_own_progress"
  on public.lesson_progress for select to authenticated
  using (user_id = (select auth.uid()) or (select private.is_admin()));
drop policy if exists "learners_create_own_progress" on public.lesson_progress;
create policy "learners_create_own_progress"
  on public.lesson_progress for insert to authenticated
  with check (user_id = (select auth.uid()));
drop policy if exists "learners_update_own_progress" on public.lesson_progress;
create policy "learners_update_own_progress"
  on public.lesson_progress for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

grant select on public.learning_paths, public.learning_modules, public.lessons,
  public.exercises, public.exercise_options to anon, authenticated;
grant select, insert, update, delete on public.learning_paths, public.learning_modules,
  public.lessons, public.exercises, public.exercise_options, public.exercise_answer_keys
  to authenticated;
grant select, update on public.profiles to authenticated;
grant select, insert, update on public.lesson_progress to authenticated;

create or replace function private.check_exercise_answer(
  p_exercise_id uuid,
  p_option_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select
    (select auth.uid()) is not null
    and exists (
      select 1
      from public.exercise_answer_keys k
      join public.exercise_options o
        on o.id = k.correct_option_id
       and o.exercise_id = k.exercise_id
      where k.exercise_id = p_exercise_id
        and k.correct_option_id = p_option_id
    );
$$;

revoke all on function private.check_exercise_answer(uuid, uuid) from public;
grant execute on function private.check_exercise_answer(uuid, uuid) to authenticated;

commit;

-- ADMIN BOOTSTRAP (run manually in Supabase SQL Editor after creating your account):
-- update public.profiles set role = 'super_admin'
-- where id = '<YOUR_AUTH_USER_UUID>';
-- Never put this UUID or a service-role key in frontend source code.
