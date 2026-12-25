-- Require verified adult age assurance inside the SECURITY DEFINER scoring function.
-- RLS does not protect writes performed by this function, so enforce the same
-- 18_plus verification gate explicitly before any learning record is written.

create or replace function bakenye_learning_private.submit_learning_attempt(p_lesson_id uuid, p_answers jsonb)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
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

  -- Serialize this learner's submissions within the course before checking prerequisites.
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
    select e.id, e.points, k.correct_answer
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
    if v_answer is not null and v_answer = v_exercise.correct_answer then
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
    'attempt_id', v_attempt_id,
    'score', v_score,
    'correct_count', v_correct,
    'question_count', v_count,
    'passed', v_score >= 70,
    'xp_awarded', v_xp
  );
end;
$function$;
