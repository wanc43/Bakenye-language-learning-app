-- Phase 3: retain exercise prompts, options and protected answer keys before edits.
-- Restores always return lesson content to draft so historical content is never
-- silently republished. Revision records remain private and editor-gated.

begin;

create table if not exists bakenye_learning_private.exercise_revisions (
  revision_id bigint generated always as identity primary key,
  exercise_id uuid not null,
  lesson_id uuid not null,
  previous_snapshot jsonb not null,
  changed_by uuid,
  changed_at timestamptz not null default now()
);

create index if not exists exercise_revisions_exercise_time_idx
  on bakenye_learning_private.exercise_revisions(exercise_id, revision_id desc);
create index if not exists exercise_revisions_lesson_time_idx
  on bakenye_learning_private.exercise_revisions(lesson_id, revision_id desc);

alter table bakenye_learning_private.exercise_revisions enable row level security;
revoke all on bakenye_learning_private.exercise_revisions
  from public, anon, authenticated;

create or replace function bakenye_learning_private.capture_exercise_revision()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_answer_key jsonb;
begin
  if (to_jsonb(old) - 'created_at') is distinct from
     (to_jsonb(new) - 'created_at') then
    select to_jsonb(k) into v_answer_key
    from public.learning_answer_keys k
    where k.exercise_id = old.id;

    insert into bakenye_learning_private.exercise_revisions
      (exercise_id, lesson_id, previous_snapshot, changed_by)
    values (
      old.id,
      old.lesson_id,
      jsonb_build_object(
        'exercise', to_jsonb(old),
        'answer_key', v_answer_key
      ),
      auth.uid()
    );
  end if;
  return new;
end;
$$;

-- Answer-key edits are performed after the exercise row update by the
-- admin RPC. Capture key-only edits as well, including first-time key inserts
-- and key deletion, while retaining the exercise content at that point.
create or replace function bakenye_learning_private.capture_answer_key_revision()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_exercise public.learning_exercises%rowtype;
  v_old_key jsonb;
begin
  if tg_op = 'INSERT' then
    select * into v_exercise from public.learning_exercises
    where id = new.exercise_id;
    v_old_key := null;
  else
    select * into v_exercise from public.learning_exercises
    where id = old.exercise_id;
    v_old_key := to_jsonb(old);
  end if;

  if not found then
    if tg_op = 'DELETE' then return old; else return new; end if;
  end if;

  insert into bakenye_learning_private.exercise_revisions
    (exercise_id, lesson_id, previous_snapshot, changed_by)
  values (
    v_exercise.id,
    v_exercise.lesson_id,
    jsonb_build_object('exercise', to_jsonb(v_exercise), 'answer_key', v_old_key),
    auth.uid()
  );

  if tg_op = 'DELETE' then return old; else return new; end if;
end;
$$;

revoke all on function bakenye_learning_private.capture_exercise_revision()
  from public, anon, authenticated;
revoke all on function bakenye_learning_private.capture_answer_key_revision()
  from public, anon, authenticated;

drop trigger if exists capture_exercise_revision on public.learning_exercises;
create trigger capture_exercise_revision
  before update on public.learning_exercises
  for each row
  execute function bakenye_learning_private.capture_exercise_revision();

drop trigger if exists capture_answer_key_revision on public.learning_answer_keys;
create trigger capture_answer_key_revision
  before insert or update or delete on public.learning_answer_keys
  for each row
  execute function bakenye_learning_private.capture_answer_key_revision();

create or replace function public.admin_get_exercise_revisions(p_exercise_id uuid)
returns table(
  revision_id bigint,
  previous_snapshot jsonb,
  changed_by uuid,
  changed_at timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null or not public.is_learning_editor() then
    raise exception 'Learning editor access required' using errcode = '42501';
  end if;

  return query
    select r.revision_id, r.previous_snapshot, r.changed_by, r.changed_at
    from bakenye_learning_private.exercise_revisions r
    where r.exercise_id = p_exercise_id
    order by r.revision_id desc
    limit 100;
end;
$$;

create or replace function public.admin_restore_exercise_revision(p_revision_id bigint)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_revision bakenye_learning_private.exercise_revisions%rowtype;
  v_exercise jsonb;
  v_answer_key jsonb;
  v_exercise_id uuid;
  v_lesson_id uuid;
  v_is_demo boolean;
begin
  if auth.uid() is null or not public.is_learning_editor() then
    raise exception 'Learning editor access required' using errcode = '42501';
  end if;

  select * into v_revision
  from bakenye_learning_private.exercise_revisions
  where revision_id = p_revision_id;

  if not found then
    raise exception 'Exercise revision not found' using errcode = 'P0002';
  end if;

  v_exercise := v_revision.previous_snapshot->'exercise';
  v_answer_key := v_revision.previous_snapshot->'answer_key';
  v_exercise_id := (v_exercise->>'id')::uuid;
  v_lesson_id := (v_exercise->>'lesson_id')::uuid;

  select l.is_demo into v_is_demo
  from public.learning_lessons l
  where l.id = v_lesson_id
  for update;

  if not found then
    raise exception 'Lesson no longer exists' using errcode = 'P0002';
  end if;
  if v_is_demo then
    raise exception 'Demo lessons are read-only' using errcode = '42501';
  end if;

  update public.learning_exercises
  set exercise_order = (v_exercise->>'exercise_order')::integer,
      exercise_type = v_exercise->>'exercise_type',
      prompt = v_exercise->>'prompt',
      options = coalesce(v_exercise->'options', '[]'::jsonb),
      explanation = coalesce(v_exercise->>'explanation', ''),
      points = coalesce((v_exercise->>'points')::integer, 1)
  where id = v_exercise_id and lesson_id = v_lesson_id;

  if not found then
    raise exception 'Exercise no longer exists in its original lesson' using errcode = 'P0002';
  end if;

  if v_answer_key is null or v_answer_key = 'null'::jsonb then
    delete from public.learning_answer_keys where exercise_id = v_exercise_id;
  else
    insert into public.learning_answer_keys(exercise_id, correct_answer)
    values (v_exercise_id, v_answer_key->'correct_answer')
    on conflict (exercise_id) do update
      set correct_answer = excluded.correct_answer,
          updated_at = now();
  end if;

  update public.learning_lessons
  set status = 'draft',
      review_status = 'pending',
      published_at = null,
      updated_at = now()
  where id = v_lesson_id;

  return v_exercise_id;
end;
$$;

create or replace function public.admin_restore_lesson_revision(p_revision_id bigint)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_revision bakenye_learning_private.lesson_revisions%rowtype;
  v_lesson_id uuid;
  v_is_demo boolean;
begin
  if auth.uid() is null or not public.is_learning_editor() then
    raise exception 'Learning editor access required' using errcode = '42501';
  end if;

  select * into v_revision
  from bakenye_learning_private.lesson_revisions
  where revision_id = p_revision_id;

  if not found then
    raise exception 'Lesson revision not found' using errcode = 'P0002';
  end if;

  v_lesson_id := (v_revision.previous_row->>'id')::uuid;

  select l.is_demo into v_is_demo
  from public.learning_lessons l
  where l.id = v_lesson_id
  for update;

  if not found then
    raise exception 'Lesson no longer exists' using errcode = 'P0002';
  end if;
  if v_is_demo then
    raise exception 'Demo lessons are read-only' using errcode = '42501';
  end if;

  update public.learning_lessons
  set slug = v_revision.previous_row->>'slug',
      title = v_revision.previous_row->>'title',
      summary = coalesce(v_revision.previous_row->>'summary', ''),
      lesson_order = (v_revision.previous_row->>'lesson_order')::integer,
      estimated_minutes = coalesce((v_revision.previous_row->>'estimated_minutes')::integer, 5),
      xp_reward = coalesce((v_revision.previous_row->>'xp_reward')::integer, 10),
      content = coalesce(v_revision.previous_row->'content', '[]'::jsonb),
      status = 'draft',
      review_status = 'pending',
      published_at = null,
      updated_at = now()
  where id = v_lesson_id;

  return v_lesson_id;
end;
$$;

revoke all on function public.admin_get_exercise_revisions(uuid)
  from public, anon, authenticated;
grant execute on function public.admin_get_exercise_revisions(uuid)
  to authenticated;

revoke all on function public.admin_restore_exercise_revision(bigint)
  from public, anon, authenticated;
grant execute on function public.admin_restore_exercise_revision(bigint)
  to authenticated;

revoke all on function public.admin_restore_lesson_revision(bigint)
  from public, anon, authenticated;
grant execute on function public.admin_restore_lesson_revision(bigint)
  to authenticated;

commit;
