-- Text-answer authoring and server-side grading.
alter table public.learning_exercises drop constraint learning_exercises_exercise_type_check;
alter table public.learning_exercises add constraint learning_exercises_exercise_type_check
check (exercise_type in ('multiple_choice','true_false','translation','matching','fill_blank','short_answer','sentence_construction','listening'));
create or replace function public.admin_save_text_learning_exercise(
  p_lesson_id uuid, p_exercise_id uuid, p_exercise_type text,
  p_prompt text, p_answer text, p_explanation text default ''
) returns uuid language plpgsql security definer set search_path to ''
as $function$
declare v_demo boolean; v_id uuid; v_order integer;
begin
  if auth.uid() is null or not public.is_learning_editor() then
    raise exception 'Learning editor access required' using errcode = '42501';
  end if;
  if p_exercise_type is null or p_exercise_type not in ('fill_blank','short_answer') then
    raise exception 'Unsupported text exercise type' using errcode = '22023';
  end if;
  if nullif(btrim(p_prompt), '') is null or nullif(btrim(p_answer), '') is null then
    raise exception 'Question and answer are required' using errcode = '22023';
  end if;
  select is_demo into v_demo from public.learning_lessons where id = p_lesson_id for update;
  if not found then raise exception 'Lesson not found' using errcode = 'P0002'; end if;
  if v_demo then raise exception 'Demo lessons are read-only' using errcode = '42501'; end if;
  if p_exercise_id is null then
    select coalesce(max(exercise_order),0)+1 into v_order from public.learning_exercises where lesson_id=p_lesson_id;
    insert into public.learning_exercises(lesson_id,exercise_order,exercise_type,prompt,options,explanation,points,is_demo)
    values(p_lesson_id,v_order,p_exercise_type,btrim(p_prompt),'[]'::jsonb,coalesce(p_explanation,''),1,false)
    returning id into v_id;
  else
    update public.learning_exercises set exercise_type=p_exercise_type,prompt=btrim(p_prompt),
      options='[]'::jsonb,explanation=coalesce(p_explanation,'')
    where id=p_exercise_id and lesson_id=p_lesson_id and exercise_type in ('fill_blank','short_answer')
    returning id into v_id;
    if not found then raise exception 'Text exercise not found' using errcode = 'P0002'; end if;
  end if;
  insert into public.learning_answer_keys(exercise_id,correct_answer) values(v_id,to_jsonb(btrim(p_answer)))
  on conflict(exercise_id) do update set correct_answer=excluded.correct_answer;
  update public.learning_lessons set status='draft',published_at=null,review_status='pending' where id=p_lesson_id;
  return v_id;
end;
$function$;
revoke all on function public.admin_save_text_learning_exercise(uuid,uuid,text,text,text,text) from public,anon;
grant execute on function public.admin_save_text_learning_exercise(uuid,uuid,text,text,text,text) to authenticated;
CREATE OR REPLACE FUNCTION bakenye_learning_private.submit_learning_attempt(p_lesson_id uuid, p_answers jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  v_feedback jsonb := '{}'::jsonb;
  v_is_correct boolean;
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  if not private.is_age_assured(v_user_id) then
    raise exception 'Verified adult age assurance is required' using errcode = '42501';
  end if;

  if p_answers is null or jsonb_typeof(p_answers) <> 'object' then
    raise exception 'Answers must be a JSON object keyed by exercise ID' using errcode = '22023';
  end if;

  select l.*
    into v_lesson
    from public.learning_lessons l
    join public.learning_courses c on c.id = l.course_id
   where l.id = p_lesson_id
     and l.status = 'published'
     and c.status = 'published'
     and (
       (l.review_status = 'approved' and l.is_demo = false)
       or (l.review_status = 'demo' and l.is_demo = true)
     )
     and (
       (c.review_status = 'approved' and c.is_demo = false)
       or (c.review_status = 'demo' and c.is_demo = true)
     );

  if not found then
    raise exception 'Published, reviewed lesson not found' using errcode = 'P0002';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(v_user_id::text || ':' || v_lesson.course_id::text, 0)
  );

  if exists (
    select 1
      from public.learning_lessons previous_lesson
     where previous_lesson.course_id = v_lesson.course_id
       and previous_lesson.lesson_order < v_lesson.lesson_order
       and previous_lesson.status = 'published'
       and (
         (previous_lesson.review_status = 'approved' and previous_lesson.is_demo = false)
         or (previous_lesson.review_status = 'demo' and previous_lesson.is_demo = true)
       )
       and not exists (
         select 1
           from public.learning_progress progress
          where progress.user_id = v_user_id
            and progress.lesson_id = previous_lesson.id
            and progress.completed_at is not null
       )
  ) then
    raise exception 'Complete the previous lesson before starting this one'
      using errcode = '55000';
  end if;

  insert into public.learning_progress(user_id, lesson_id)
  values (v_user_id, p_lesson_id)
  on conflict do nothing;

  select *
    into v_progress
    from public.learning_progress
   where user_id = v_user_id
     and lesson_id = p_lesson_id
   for update;

  for v_exercise in
    select e.id, e.points, e.exercise_type, e.explanation, k.correct_answer
      from public.learning_exercises e
      left join public.learning_answer_keys k on k.exercise_id = e.id
     where e.lesson_id = p_lesson_id
     order by e.exercise_order
  loop
    if v_exercise.correct_answer is null then
      raise exception 'Lesson exercise is missing its answer key';
    end if;
    v_count := v_count + 1;
    v_total := v_total + v_exercise.points;
    v_answer := p_answers -> (v_exercise.id::text);
    v_is_correct := coalesce(v_answer is not null and (
      case when v_exercise.exercise_type in ('fill_blank', 'short_answer') then
        jsonb_typeof(v_answer) = 'string' and
        lower(regexp_replace(btrim(v_answer #>> '{}'), '[[:space:]]+', ' ', 'g')) =
        lower(regexp_replace(btrim(v_exercise.correct_answer #>> '{}'), '[[:space:]]+', ' ', 'g'))
      else v_answer = v_exercise.correct_answer end
    ), false);
    v_feedback := v_feedback || jsonb_build_object(v_exercise.id::text, jsonb_build_object(
      'correct', v_is_correct, 'explanation', coalesce(v_exercise.explanation, '')));
    if v_is_correct then
      v_correct := v_correct + 1;
      v_earned := v_earned + v_exercise.points;
    end if;
  end loop;

  if v_count = 0 or v_total = 0 then
    raise exception 'Lesson has no configured answer keys';
  end if;

  v_score := floor((v_earned::numeric / v_total::numeric) * 100)::integer;
  if v_score >= 70 and v_progress.completed_at is null then
    v_xp := v_lesson.xp_reward;
  end if;

  insert into public.learning_attempts(
    user_id, lesson_id, score, correct_count, question_count, xp_awarded
  )
  values (
    v_user_id, p_lesson_id, v_score, v_correct, v_count, v_xp
  )
  returning id into v_attempt_id;

  update public.learning_progress
     set best_score = greatest(best_score, v_score),
         attempts_count = attempts_count + 1,
         xp_earned = xp_earned + v_xp,
         completed_at = case when v_score >= 70 then coalesce(completed_at, now()) else completed_at end,
         last_attempt_at = now(),
         updated_at = now()
   where user_id = v_user_id
     and lesson_id = p_lesson_id;

  return jsonb_build_object(
    'feedback', v_feedback,
    'attempt_id', v_attempt_id,
    'score', v_score,
    'correct_count', v_correct,
    'question_count', v_count,
    'passed', v_score >= 70,
    'xp_awarded', v_xp
  );
end;
$function$
;
