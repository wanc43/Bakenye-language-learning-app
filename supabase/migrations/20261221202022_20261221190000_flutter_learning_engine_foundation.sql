-- Bakenye Flutter learning engine foundation, reconciled with the live project.
begin;

create schema if not exists bakenye_learning_private;
revoke all on schema bakenye_learning_private from public, anon, authenticated;
grant usage on schema bakenye_learning_private to anon, authenticated;

create or replace function bakenye_learning_private.is_learning_editor()
returns boolean
language sql stable security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.status = 'active'
      and p.role in ('super_admin', 'admin', 'historian')
  );
$$;
revoke all on function bakenye_learning_private.is_learning_editor() from public, anon, authenticated;
grant execute on function bakenye_learning_private.is_learning_editor() to anon, authenticated;

create or replace function public.is_learning_editor()
returns boolean
language sql stable security invoker
set search_path = ''
as $$ select bakenye_learning_private.is_learning_editor(); $$;
revoke all on function public.is_learning_editor() from public, anon, authenticated;
grant execute on function public.is_learning_editor() to anon, authenticated;

create table if not exists public.learning_courses (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique,
  title text not null,
  description text not null default '',
  language_code text not null default 'lukenye',
  level text not null default 'beginner' check (level in ('beginner','intermediate','advanced')),
  status text not null default 'draft' check (status in ('draft','published','archived')),
  sort_order integer not null default 0,
  created_by uuid references public.profiles(id) on delete set null,
  published_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.learning_lessons (
  id uuid primary key default gen_random_uuid(),
  course_id uuid not null references public.learning_courses(id) on delete cascade,
  slug text not null,
  title text not null,
  summary text not null default '',
  lesson_order integer not null,
  estimated_minutes integer not null default 5 check (estimated_minutes between 1 and 120),
  xp_reward integer not null default 10 check (xp_reward between 0 and 1000),
  content jsonb not null default '[]'::jsonb check (jsonb_typeof(content) = 'array'),
  status text not null default 'draft' check (status in ('draft','published','archived')),
  created_by uuid references public.profiles(id) on delete set null,
  published_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (course_id, slug),
  unique (course_id, lesson_order)
);

create table if not exists public.learning_exercises (
  id uuid primary key default gen_random_uuid(),
  lesson_id uuid not null references public.learning_lessons(id) on delete cascade,
  exercise_order integer not null,
  exercise_type text not null check (exercise_type in ('multiple_choice','true_false','translation','matching')),
  prompt text not null,
  options jsonb not null default '[]'::jsonb check (jsonb_typeof(options) = 'array'),
  explanation text not null default '',
  points integer not null default 1 check (points between 1 and 100),
  created_at timestamptz not null default now(),
  unique (lesson_id, exercise_order)
);

create table if not exists public.learning_answer_keys (
  exercise_id uuid primary key references public.learning_exercises(id) on delete cascade,
  correct_answer jsonb not null,
  updated_at timestamptz not null default now()
);

create table if not exists public.learning_progress (
  user_id uuid not null references public.profiles(id) on delete cascade,
  lesson_id uuid not null references public.learning_lessons(id) on delete cascade,
  best_score integer not null default 0 check (best_score between 0 and 100),
  attempts_count integer not null default 0 check (attempts_count >= 0),
  xp_earned integer not null default 0 check (xp_earned >= 0),
  completed_at timestamptz,
  last_attempt_at timestamptz,
  updated_at timestamptz not null default now(),
  primary key (user_id, lesson_id)
);

create table if not exists public.learning_attempts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  lesson_id uuid not null references public.learning_lessons(id) on delete cascade,
  score integer not null check (score between 0 and 100),
  correct_count integer not null check (correct_count >= 0),
  question_count integer not null check (question_count >= 0),
  xp_awarded integer not null default 0 check (xp_awarded >= 0),
  submitted_at timestamptz not null default now()
);

create index if not exists learning_lessons_course_order_idx on public.learning_lessons(course_id, lesson_order);
create index if not exists learning_exercises_lesson_order_idx on public.learning_exercises(lesson_id, exercise_order);
create index if not exists learning_attempts_user_submitted_idx on public.learning_attempts(user_id, submitted_at desc);

alter table public.learning_courses enable row level security;
alter table public.learning_lessons enable row level security;
alter table public.learning_exercises enable row level security;
alter table public.learning_answer_keys enable row level security;
alter table public.learning_progress enable row level security;
alter table public.learning_attempts enable row level security;

drop policy if exists "Published learning courses are readable" on public.learning_courses;
create policy "Published learning courses are readable" on public.learning_courses for select
using (status = 'published' or public.is_learning_editor());
drop policy if exists "Learning editors manage courses" on public.learning_courses;
create policy "Learning editors manage courses" on public.learning_courses for all
using (public.is_learning_editor()) with check (public.is_learning_editor());

drop policy if exists "Published lessons are readable" on public.learning_lessons;
create policy "Published lessons are readable" on public.learning_lessons for select
using (public.is_learning_editor() or (status = 'published' and exists (
  select 1 from public.learning_courses c where c.id = course_id and c.status = 'published'
)));
drop policy if exists "Learning editors manage lessons" on public.learning_lessons;
create policy "Learning editors manage lessons" on public.learning_lessons for all
using (public.is_learning_editor()) with check (public.is_learning_editor());

drop policy if exists "Published exercises are readable" on public.learning_exercises;
create policy "Published exercises are readable" on public.learning_exercises for select
using (public.is_learning_editor() or exists (
  select 1 from public.learning_lessons l join public.learning_courses c on c.id = l.course_id
  where l.id = lesson_id and l.status = 'published' and c.status = 'published'
));
drop policy if exists "Learning editors manage exercises" on public.learning_exercises;
create policy "Learning editors manage exercises" on public.learning_exercises for all
using (public.is_learning_editor()) with check (public.is_learning_editor());

drop policy if exists "Learning editors manage answer keys" on public.learning_answer_keys;
create policy "Learning editors manage answer keys" on public.learning_answer_keys for all
using (public.is_learning_editor()) with check (public.is_learning_editor());

drop policy if exists "Learners read their own progress" on public.learning_progress;
create policy "Learners read their own progress" on public.learning_progress for select using (auth.uid() = user_id);
drop policy if exists "Learners read their own attempts" on public.learning_attempts;
create policy "Learners read their own attempts" on public.learning_attempts for select using (auth.uid() = user_id);

revoke all privileges on table public.learning_courses, public.learning_lessons, public.learning_exercises,
 public.learning_answer_keys, public.learning_progress, public.learning_attempts from public, anon, authenticated;
grant select on public.learning_courses, public.learning_lessons, public.learning_exercises to anon, authenticated;
grant insert, update, delete on public.learning_courses, public.learning_lessons, public.learning_exercises to authenticated;
grant select, insert, update, delete on public.learning_answer_keys to authenticated;
grant select on public.learning_progress, public.learning_attempts to authenticated;

create or replace function bakenye_learning_private.submit_learning_attempt(p_lesson_id uuid,p_answers jsonb)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
 v_user_id uuid := auth.uid();
 v_lesson public.learning_lessons%rowtype;
 v_exercise record;
 v_total integer := 0;
 v_earned integer := 0;
 v_correct integer := 0;
 v_count integer := 0;
 v_score integer := 0;
 v_xp integer := 0;
 v_attempt_id uuid;
 v_progress public.learning_progress%rowtype;
 v_answer jsonb;
begin
 if v_user_id is null then raise exception 'Authentication required' using errcode='42501'; end if;
 if p_answers is null or jsonb_typeof(p_answers) <> 'object' then raise exception 'Answers must be a JSON object keyed by exercise ID' using errcode='22023'; end if;
 select l.* into v_lesson from public.learning_lessons l join public.learning_courses c on c.id=l.course_id
 where l.id=p_lesson_id and l.status='published' and c.status='published';
 if not found then raise exception 'Published lesson not found' using errcode='P0002'; end if;
 insert into public.learning_progress(user_id,lesson_id) values(v_user_id,p_lesson_id) on conflict do nothing;
 select * into v_progress from public.learning_progress where user_id=v_user_id and lesson_id=p_lesson_id for update;
 for v_exercise in
  select e.id,e.points,k.correct_answer from public.learning_exercises e
  left join public.learning_answer_keys k on k.exercise_id=e.id
  where e.lesson_id=p_lesson_id order by e.exercise_order
 loop
  if v_exercise.correct_answer is null then raise exception 'Lesson exercise is missing its answer key'; end if;
  v_count:=v_count+1; v_total:=v_total+v_exercise.points;
  v_answer:=p_answers->(v_exercise.id::text);
  if v_answer is not null and v_answer=v_exercise.correct_answer then
   v_correct:=v_correct+1; v_earned:=v_earned+v_exercise.points;
  end if;
 end loop;
 if v_count=0 or v_total=0 then raise exception 'Lesson has no configured answer keys'; end if;
 v_score:=floor((v_earned::numeric/v_total::numeric)*100)::integer;
 if v_score>=70 and v_progress.completed_at is null then v_xp:=v_lesson.xp_reward; end if;
 insert into public.learning_attempts(user_id,lesson_id,score,correct_count,question_count,xp_awarded)
 values(v_user_id,p_lesson_id,v_score,v_correct,v_count,v_xp) returning id into v_attempt_id;
 update public.learning_progress set best_score=greatest(best_score,v_score),attempts_count=attempts_count+1,
 xp_earned=xp_earned+v_xp,completed_at=case when v_score>=70 then coalesce(completed_at,now()) else completed_at end,
 last_attempt_at=now(),updated_at=now() where user_id=v_user_id and lesson_id=p_lesson_id;
 return jsonb_build_object('attempt_id',v_attempt_id,'score',v_score,'correct_count',v_correct,
 'question_count',v_count,'passed',v_score>=70,'xp_awarded',v_xp);
end; $$;
revoke all on function bakenye_learning_private.submit_learning_attempt(uuid,jsonb) from public,anon,authenticated;
grant execute on function bakenye_learning_private.submit_learning_attempt(uuid,jsonb) to authenticated;
create or replace function public.submit_learning_attempt(p_lesson_id uuid,p_answers jsonb)
returns jsonb language sql security invoker set search_path=''
as $$ select bakenye_learning_private.submit_learning_attempt(p_lesson_id,p_answers); $$;
revoke all on function public.submit_learning_attempt(uuid,jsonb) from public,anon,authenticated;
grant execute on function public.submit_learning_attempt(uuid,jsonb) to authenticated;

-- Lock down the event-trigger function's accidental PostgREST execution grants.
revoke all on function public.rls_auto_enable() from public, anon, authenticated;

commit;
