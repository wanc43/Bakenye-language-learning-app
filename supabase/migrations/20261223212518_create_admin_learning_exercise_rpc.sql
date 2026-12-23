create or replace function public.admin_create_learning_exercise(
  p_lesson_id uuid,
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

  if nullif(btrim(p_prompt), '') is null then
    raise exception 'Exercise prompt is required' using errcode = '22023';
  end if;
  if jsonb_typeof(p_options) <> 'array' or jsonb_array_length(p_options) < 2 then
    raise exception 'At least two exercise options are required' using errcode = '22023';
  end if;
  if jsonb_typeof(p_correct_answer) <> 'string' then
    raise exception 'Correct answer must be an option ID string' using errcode = '22023';
  end if;
  if p_points is null or p_points < 1 then
    raise exception 'Exercise points must be positive' using errcode = '22023';
  end if;

  v_correct_id := p_correct_answer #>> '{}';
  if not exists (
    select 1
    from jsonb_array_elements(p_options) option_row
    where option_row->>'id' = v_correct_id
      and nullif(btrim(option_row->>'label'), '') is not null
  ) then
    raise exception 'Correct answer must match a labelled option' using errcode = '22023';
  end if;

  select l.is_demo
    into v_is_demo
    from public.learning_lessons l
   where l.id = p_lesson_id
   for update;

  if not found then
    raise exception 'Lesson not found' using errcode = 'P0002';
  end if;
  if v_is_demo then
    raise exception 'Demo lessons are read-only; create an authentic lesson draft instead' using errcode = '42501';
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
    p_lesson_id, v_next_order, 'multiple_choice', btrim(p_prompt), p_options,
    coalesce(p_explanation, ''), p_points, false
  )
  returning id into v_exercise_id;

  insert into public.learning_answer_keys(exercise_id, correct_answer)
  values (v_exercise_id, p_correct_answer);

  update public.learning_lessons
     set status = 'draft',
         published_at = null,
         review_status = 'pending'
   where id = p_lesson_id;

  return v_exercise_id;
end;
$function$;

revoke all on function public.admin_create_learning_exercise(uuid,text,jsonb,jsonb,text,integer) from public, anon;
grant execute on function public.admin_create_learning_exercise(uuid,text,jsonb,jsonb,text,integer) to authenticated;