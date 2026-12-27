-- Private groups are discoverable only through a shared invite code.
alter table public.community_groups
  add column if not exists invite_code text
  not null default upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 10));

create unique index if not exists community_groups_invite_code_uidx
  on public.community_groups(invite_code);

create or replace function private.get_community_group_invite_code(p_group_id uuid)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  v_code text;
begin
  if auth.uid() is null or not (
    private.is_admin() or private.is_group_member(p_group_id)
  ) then
    raise exception 'Group membership required to view the invite code';
  end if;
  select invite_code into v_code
  from public.community_groups
  where id = p_group_id and is_active;
  if v_code is null then raise exception 'Active group not found'; end if;
  return v_code;
end;
$function$;

create or replace function private.request_community_group_join_by_code(
  p_invite_code text,
  p_message text default ''
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user uuid := auth.uid();
  v_group_id uuid;
  v_request_id uuid;
begin
  if v_user is null then raise exception 'Sign in to request group membership'; end if;
  if not private.is_age_assured(v_user) then
    raise exception 'Verified adult account required';
  end if;
  if not exists (
    select 1 from public.profiles p where p.id = v_user and p.status = 'active'
  ) then raise exception 'Active account required'; end if;

  select id into v_group_id
  from public.community_groups
  where invite_code = upper(btrim(p_invite_code)) and is_active;
  if v_group_id is null then raise exception 'Invalid or expired group invite code'; end if;
  if exists (
    select 1 from public.community_group_members m
    where m.group_id = v_group_id and m.user_id = v_user
  ) then raise exception 'You are already a group member'; end if;
  if exists (
    select 1 from public.community_group_join_requests r
    where r.group_id = v_group_id and r.user_id = v_user and r.status = 'pending'
  ) then raise exception 'A join request is already pending'; end if;

  insert into public.community_group_join_requests(group_id, user_id, message)
  values (v_group_id, v_user, left(coalesce(p_message, ''), 500))
  returning id into v_request_id;
  return v_request_id;
end;
$function$;

revoke all on function private.get_community_group_invite_code(uuid) from public, anon;
revoke all on function private.request_community_group_join_by_code(text,text) from public, anon;
grant execute on function private.get_community_group_invite_code(uuid) to authenticated;
grant execute on function private.request_community_group_join_by_code(text,text) to authenticated;

create or replace function public.get_community_group_invite_code(p_group_id uuid)
returns text language sql security invoker set search_path = ''
as $function$
  select private.get_community_group_invite_code(p_group_id);
$function$;

create or replace function public.request_community_group_join_by_code(
  p_invite_code text, p_message text default ''
)
returns uuid language sql security invoker set search_path = ''
as $function$
  select private.request_community_group_join_by_code(p_invite_code, p_message);
$function$;

revoke all on function public.get_community_group_invite_code(uuid) from public, anon;
revoke all on function public.request_community_group_join_by_code(text,text) from public, anon;
grant execute on function public.get_community_group_invite_code(uuid) to authenticated;
grant execute on function public.request_community_group_join_by_code(text,text) to authenticated;
