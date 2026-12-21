begin;

create table if not exists bakenye_learning_private.learning_attempt_requests (
 user_id uuid not null references public.profiles(id) on delete cascade,
 request_id uuid not null,
 lesson_id uuid not null references public.learning_lessons(id) on delete cascade,
 answers jsonb not null,
 result jsonb,
 created_at timestamptz not null default now(),
 primary key(user_id,request_id)
);
revoke all on table bakenye_learning_private.learning_attempt_requests from public,anon,authenticated;

create or replace function bakenye_learning_private.submit_learning_attempt_idempotent(
 p_lesson_id uuid,p_answers jsonb,p_request_id uuid
) returns jsonb language plpgsql security definer set search_path=''
as $$
declare
 v_user_id uuid:=auth.uid();
 v_old_lesson uuid;
 v_old_answers jsonb;
 v_result jsonb;
begin
 if v_user_id is null then raise exception 'Authentication required' using errcode='42501'; end if;
 if p_request_id is null then raise exception 'A request ID is required' using errcode='22023'; end if;
 if p_answers is null or jsonb_typeof(p_answers)<>'object' then raise exception 'Answers must be a JSON object' using errcode='22023'; end if;
 insert into bakenye_learning_private.learning_attempt_requests(user_id,request_id,lesson_id,answers)
 values(v_user_id,p_request_id,p_lesson_id,p_answers) on conflict(user_id,request_id) do nothing;
 select lesson_id,answers,result into v_old_lesson,v_old_answers,v_result
 from bakenye_learning_private.learning_attempt_requests
 where user_id=v_user_id and request_id=p_request_id for update;
 if v_old_lesson<>p_lesson_id or v_old_answers<>p_answers then
  raise exception 'Request ID was already used for a different submission' using errcode='22023';
 end if;
 if v_result is not null then return v_result; end if;
 v_result:=bakenye_learning_private.submit_learning_attempt(p_lesson_id,p_answers);
 update bakenye_learning_private.learning_attempt_requests set result=v_result
 where user_id=v_user_id and request_id=p_request_id;
 return v_result;
end; $$;
revoke all on function bakenye_learning_private.submit_learning_attempt_idempotent(uuid,jsonb,uuid) from public,anon,authenticated;
grant execute on function bakenye_learning_private.submit_learning_attempt_idempotent(uuid,jsonb,uuid) to authenticated;

create or replace function public.submit_learning_attempt_idempotent(p_lesson_id uuid,p_answers jsonb,p_request_id uuid)
returns jsonb language sql security invoker set search_path=''
as $$ select bakenye_learning_private.submit_learning_attempt_idempotent(p_lesson_id,p_answers,p_request_id); $$;
revoke all on function public.submit_learning_attempt_idempotent(uuid,jsonb,uuid) from public,anon,authenticated;
grant execute on function public.submit_learning_attempt_idempotent(uuid,jsonb,uuid) to authenticated;

create or replace function public.get_my_learning_streak()
returns jsonb language plpgsql stable security invoker set search_path=''
as $$
declare
 v_user_id uuid:=auth.uid();
 v_today date:=(now() at time zone 'Africa/Kampala')::date;
 v_last_active date;
 v_current integer:=0;
 v_longest integer:=0;
begin
 if v_user_id is null then raise exception 'Authentication required' using errcode='42501'; end if;
 with activity_days as (
  select distinct (a.submitted_at at time zone 'Africa/Kampala')::date as activity_date
  from public.learning_attempts a where a.user_id=v_user_id
 ), numbered_days as (
  select activity_date,activity_date-row_number() over(order by activity_date)::integer as streak_group
  from activity_days
 ), streak_groups as (
  select streak_group,count(*)::integer as streak_length from numbered_days group by streak_group
 ), latest_activity as (
  select max(activity_date) as last_active from activity_days
 ), latest_group as (
  select streak_group from numbered_days order by activity_date desc limit 1
 )
 select coalesce((select max(streak_length) from streak_groups),0),
 coalesce((select sg.streak_length from streak_groups sg where sg.streak_group=(select streak_group from latest_group)),0),
 (select last_active from latest_activity)
 into v_longest,v_current,v_last_active;
 if v_last_active is null or v_last_active<v_today-1 then v_current:=0; end if;
 return jsonb_build_object('current_streak',v_current,'longest_streak',v_longest,
 'active_today',coalesce(v_last_active=v_today,false),'last_active_date',v_last_active);
end; $$;
revoke all on function public.get_my_learning_streak() from public,anon,authenticated;
grant execute on function public.get_my_learning_streak() to authenticated;

commit;
