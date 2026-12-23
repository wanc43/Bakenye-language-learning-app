create or replace function public.admin_update_learning_exercise(
  p_exercise_id uuid,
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
    select 1 from jsonb_array_elements(p_options) option_row
    where option_row->>'id' = v_correct_id
      and nullif(btrim(option_row->>'label'), '') is not null
  ) then
    raise exception 'Correct answer must match a labelled option' using errcode = '22023';
  end if;

  select l.id, l.is_demo
    into v_lesson_id, v_is_demo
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
     set prompt = btrim(p_prompt),
         options = p_options,
         explanation = coalesce(p_explanation, ''),
         points = p_points
   where id = p_exercise_id;

  insert into public.learning_answer_keys(exercise_id, correct_answer)
  values (p_exercise_id, p_correct_answer)
  on conflict (exercise_id) do update
    set correct_answer = excluded.correct_answer;

  update public.learning_lessons
     set status = 'draft',
         published_at = null,
         review_status = 'pending'
   where id = v_lesson_id;

  return p_exercise_id;
end;
$function$;

create or replace function public.admin_delete_learning_exercise(p_exercise_id uuid)
returns void
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_lesson_id uuid;
  v_is_demo boolean;
begin
  if auth.uid() is null or not public.is_learning_editor() then
    raise exception 'Learning editor access required' using errcode = '42501';
  end if;

  select l.id, l.is_demo
    into v_lesson_id, v_is_demo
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

  delete from public.learning_exercises where id = p_exercise_id;

  update public.learning_lessons
     set status = 'draft',
         published_at = null,
         review_status = 'pending'
   where id = v_lesson_id;
end;
$function$;

revoke all on function public.admin_update_learning_exercise(uuid,text,jsonb,jsonb,text,integer) from public, anon;
grant execute on function public.admin_update_learning_exercise(uuid,text,jsonb,jsonb,text,integer) to authenticated;
revoke all on function public.admin_delete_learning_exercise(uuid) from public, anon;
grant execute on function public.admin_delete_learning_exercise(uuid) to authenticated;