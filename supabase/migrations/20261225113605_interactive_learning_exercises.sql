
alter table public.learning_exercises drop constraint learning_exercises_exercise_type_check;
alter table public.learning_exercises add constraint learning_exercises_exercise_type_check check (exercise_type in ('multiple_choice','true_false','translation','matching','fill_blank','sentence_construction','listening'));
alter table public.learning_exercises add column audio_storage_path text;
create function bakenye_learning_private.check_learning_exercise(p_exercise_id uuid,p_answer jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); e record; k jsonb;
begin
 if u is null or not private.is_age_assured(u) then raise exception 'Verified adult authentication required' using errcode='42501'; end if;
 select x.id,x.explanation,l.id as lesson_id,l.course_id,l.lesson_order into e
 from public.learning_exercises x join public.learning_lessons l on l.id=x.lesson_id join public.learning_courses c on c.id=l.course_id
 where x.id=p_exercise_id and l.status='published' and c.status='published'
 and ((l.review_status='approved' and not l.is_demo) or (l.review_status='demo' and l.is_demo))
 and ((c.review_status='approved' and not c.is_demo) or (c.review_status='demo' and c.is_demo));
 if not found then raise exception 'Exercise unavailable' using errcode='P0002'; end if;
 if exists(select 1 from public.learning_lessons l where l.course_id=e.course_id and l.lesson_order<e.lesson_order and l.status='published' and ((l.review_status='approved' and not l.is_demo) or (l.review_status='demo' and l.is_demo)) and not exists(select 1 from public.learning_progress p where p.user_id=u and p.lesson_id=l.id and p.completed_at is not null)) then raise exception 'Complete previous lessons first' using errcode='42501'; end if;
 if p_answer is null or jsonb_typeof(p_answer)<>'string' then raise exception 'Answer must be a string' using errcode='22023'; end if;
 select correct_answer into k from public.learning_answer_keys where exercise_id=e.id;
 if k is null then raise exception 'Missing answer key'; end if;
 return jsonb_build_object('correct',p_answer=k,'explanation',coalesce(e.explanation,''));
end $$;
revoke all on function bakenye_learning_private.check_learning_exercise(uuid,jsonb) from public,anon;
grant execute on function bakenye_learning_private.check_learning_exercise(uuid,jsonb) to authenticated;
create function public.check_learning_exercise(p_exercise_id uuid,p_answer jsonb) returns jsonb language sql security invoker set search_path='' as $$ select bakenye_learning_private.check_learning_exercise(p_exercise_id,p_answer); $$;
revoke all on function public.check_learning_exercise(uuid,jsonb) from public,anon;
grant execute on function public.check_learning_exercise(uuid,jsonb) to authenticated;
