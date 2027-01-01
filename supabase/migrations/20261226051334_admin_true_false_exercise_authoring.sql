-- Phase 2: let learning editors author both multiple-choice and true/false exercises.
-- Keep answer keys behind SECURITY DEFINER RPCs; never expose them to learner queries.

drop function if exists public.admin_create_learning_exercise(uuid, text, jsonb, jsonb, text, integer);
drop function if exists public.admin_update_learning_exercise(uuid, text, jsonb, jsonb, text, integer);

create or replace function public.admin_create_learning_exercise(
  p_lesson_id uuid,
  p_exercise_type text,
  p_prompt text,
  p_options jsonb,
  p_correct_answer jsonb,
  p_explanation text default '',
  p_points integer default 1
)
returns uuid
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_is_demo boolean;
  v_next_order integer;
  v_exercise_id uuid;
  v_correct_id text;
begin
  if auth.uid() is null or not public.is_learning_editor() then
    raise exception 'Learning editor access required' using errcode = '42501';
  end if;
  if p_exercise_type is null or p_exercise_type not in ('multiple_choice', 'true_false') then
    raise exception 'Unsupported exercise type' using errcode = '22023';
  end if;
  if nullif(btrim(p_prompt), '') is null then
    raise exception 'Exercise prompt is required' using errcode = '22023';
  end if;
  if jsonb_typeof(p_options) is distinct from 'array' then
    raise exception 'Exercise options must be a JSON array' using errcode = '22023';
  end if;
  if jsonb_array_length(p_options) < 2 then
    raise exception 'At least two exercise options are required' using errcode = '22023';
  end if;
  if exists (
    select 1
    from jsonb_array_elements(p_options) option_row
    where jsonb_typeof(option_row) <> 'object'
       or nullif(btrim(option_row->>'id'), '') is null
       or nullif(btrim(option_row->>'label'), '') is null
  ) then
    raise exception 'Every option needs a non-empty ID and label' using errcode = '22023';
  end if;
  if p_exercise_type = 'true_false' and jsonb_array_length(p_options) <> 2 then
    raise exception 'True/false exercises require exactly two options' using errcode = '22023';
  end if;
  if jsonb_typeof(p_correct_answer) <> 'string' then
    raise exception 'Correct answer must be an option ID string' using errcode = '22023';
  end if;
  if p_points is null or p_points < 1 then
    raise exception 'Exercise points must be positive' using errcode = '22023';
  end if;

  v_correct_id := p_correct_answer #>> '{}';
  if not exists (
    select 1 from jsonb_array_elements(p_options) option_row
    where option_row->>'id' = v_correct_id
      and nullif(btrim(option_row->>'label'), '') is not null
  ) then
    raise exception 'Correct answer must match a labelled option' using errcode = '22023';
  end if;
  if exists (
    select 1
    from jsonb_array_elements(p_options) option_row
    group by option_row->>'id'
    having count(*) > 1
  ) then
    raise exception 'Exercise option IDs must be unique' using errcode = '22023';
  end if;
  if p_exercise_type = 'true_false' and not (
    p_options @> '[{"id":"true","label":"True"},{"id":"false","label":"False"}]'::jsonb
  ) then
    raise exception 'True/false options must use the canonical True and False values' using errcode = '22023';
  end if;

  select l.is_demo into v_is_demo
  from public.learning_lessons l
  where l.id = p_lesson_id
  for update;
  if not found then
    raise exception 'Lesson not found' using errcode = 'P0002';
  end if;
  if v_is_demo then
    raise exception 'Demo lessons are read-only' using errcode = '42501';
  end if;

  select coalesce(max(e.exercise_order), 0) + 1
    into v_next_order
    from public.learning_exercises e
   where e.lesson_id = p_lesson_id;

  insert into public.learning_exercises(
    lesson_id, exercise_order, exercise_type, prompt, options,
    explanation, points, is_demo
  )
  values (
    p_lesson_id, v_next_order, p_exercise_type, btrim(p_prompt), p_options,
    coalesce(p_explanation, ''), p_points, false
  )
  returning id into v_exercise_id;

  insert into public.learning_answer_keys(exercise_id, correct_answer)
  values (v_exercise_id, p_correct_answer);

  update public.learning_lessons
     set status = 'draft', published_at = null, review_status = 'pending'
   where id = p_lesson_id;

  return v_exercise_id;
end;
$function$;

create or replace function public.admin_update_learning_exercise(
  p_exercise_id uuid,
  p_exercise_type text,
  p_prompt text,
  p_options jsonb,
  p_correct_answer jsonb,
  p_explanation text default '',
  p_points integer default 1
)
returns uuid
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_lesson_id uuid;
  v_is_demo boolean;
  v_correct_id text;
begin
  if auth.uid() is null or not public.is_learning_editor() then
    raise exception 'Learning editor access required' using errcode = '42501';
  end if;
  if p_exercise_type is null or p_exercise_type not in ('multiple_choice', 'true_false') then
    raise exception 'Unsupported exercise type' using errcode = '22023';
  end if;
  if nullif(btrim(p_prompt), '') is null then
    raise exception 'Exercise prompt is required' using errcode = '22023';
  end if;
  if jsonb_typeof(p_options) is distinct from 'array' then
    raise exception 'Exercise options must be a JSON array' using errcode = '22023';
  end if;
  if jsonb_array_length(p_options) < 2 then
    raise exception 'At least two exercise options are required' using errcode = '22023';
  end if;
  if exists (
    select 1
    from jsonb_array_elements(p_options) option_row
    where jsonb_typeof(option_row) <> 'object'
       or nullif(btrim(option_row->>'id'), '') is null
       or nullif(btrim(option_row->>'label'), '') is null
  ) then
    raise exception 'Every option needs a non-empty ID and label' using errcode = '22023';
  end if;
  if p_exercise_type = 'true_false' and jsonb_array_length(p_options) <> 2 then
    raise exception 'True/false exercises require exactly two options' using errcode = '22023';
  end if;
  if jsonb_typeof(p_correct_answer) <> 'string' then
    raise exception 'Correct answer must be an option ID string' using errcode = '22023';
  end if;
  if p_points is null or p_points < 1 then
    raise exception 'Exercise points must be positive' using errcode = '22023';
  end if;

  v_correct_id := p_correct_answer #>> '{}';
  if not exists (
    select 1 from jsonb_array_elements(p_options) option_row
    where option_row->>'id' = v_correct_id
      and nullif(btrim(option_row->>'label'), '') is not null
  ) then
    raise exception 'Correct answer must match a labelled option' using errcode = '22023';
  end if;
  if exists (
    select 1 from jsonb_array_elements(p_options) option_row
    group by option_row->>'id'
    having count(*) > 1
  ) then
    raise exception 'Exercise option IDs must be unique' using errcode = '22023';
  end if;
  if p_exercise_type = 'true_false' and not (
    p_options @> '[{"id":"true","label":"True"},{"id":"false","label":"False"}]'::jsonb
  ) then
    raise exception 'True/false options must use the canonical True and False values' using errcode = '22023';
  end if;

  select l.id, l.is_demo into v_lesson_id, v_is_demo
  from public.learning_exercises e
  join public.learning_lessons l on l.id = e.lesson_id
  where e.id = p_exercise_id
  for update of l;
  if not found then
    raise exception 'Exercise not found' using errcode = 'P0002';
  end if;
  if v_is_demo then
    raise exception 'Demo lessons are read-only' using errcode = '42501';
  end if;

  update public.learning_exercises
     set exercise_type = p_exercise_type,
         prompt = btrim(p_prompt),
         options = p_options,
         explanation = coalesce(p_explanation, ''),
         points = p_points
   where id = p_exercise_id;

  insert into public.learning_answer_keys(exercise_id, correct_answer)
  values (p_exercise_id, p_correct_answer)
  on conflict (exercise_id) do update
    set correct_answer = excluded.correct_answer;

  update public.learning_lessons
     set status = 'draft', published_at = null, review_status = 'pending'
   where id = v_lesson_id;

  return p_exercise_id;
end;
$function$;

revoke all on function public.admin_create_learning_exercise(uuid, text, text, jsonb, jsonb, text, integer) from public, anon;
grant execute on function public.admin_create_learning_exercise(uuid, text, text, jsonb, jsonb, text, integer) to authenticated;
revoke all on function public.admin_update_learning_exercise(uuid, text, text, jsonb, jsonb, text, integer) from public, anon;
grant execute on function public.admin_update_learning_exercise(uuid, text, text, jsonb, jsonb, text, integer) to authenticated;

-- Backward-compatible overloads for older installed admin clients.
-- Legacy calls continue to create/update multiple-choice exercises.
create or replace function public.admin_create_learning_exercise(
  p_lesson_id uuid,
  p_prompt text,
  p_options jsonb,
  p_correct_answer jsonb,
  p_explanation text default '',
  p_points integer default 1
)
returns uuid
language sql
set search_path to ''
as $function$
  select public.admin_create_learning_exercise(
    p_lesson_id, 'multiple_choice', p_prompt, p_options,
    p_correct_answer, p_explanation, p_points
  );
$function$;

create or replace function public.admin_update_learning_exercise(
  p_exercise_id uuid,
  p_prompt text,
  p_options jsonb,
  p_correct_answer jsonb,
  p_explanation text default '',
  p_points integer default 1
)
returns uuid
language sql
set search_path to ''
as $function$
  select public.admin_update_learning_exercise(
    p_exercise_id, 'multiple_choice', p_prompt, p_options,
    p_correct_answer, p_explanation, p_points
  );
$function$;

revoke all on function public.admin_create_learning_exercise(uuid, text, jsonb, jsonb, text, integer) from public, anon;
grant execute on function public.admin_create_learning_exercise(uuid, text, jsonb, jsonb, text, integer) to authenticated;
revoke all on function public.admin_update_learning_exercise(uuid, text, jsonb, jsonb, text, integer) from public, anon;
grant execute on function public.admin_update_learning_exercise(uuid, text, jsonb, jsonb, text, integer) to authenticated;

