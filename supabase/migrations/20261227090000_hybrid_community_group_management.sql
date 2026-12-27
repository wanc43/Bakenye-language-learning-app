-- Hybrid community group creation, moderation and lifecycle.
-- Official groups are created only by super admins. Member proposals require admin approval.
-- Group moderators receive narrowly scoped member-management permissions.

alter table public.community_groups
  add column if not exists group_type text not null default 'community';

alter table public.community_groups
  drop constraint if exists community_groups_group_type_check;

alter table public.community_groups
  add constraint community_groups_group_type_check
  check (group_type in ('official', 'community', 'private', 'study'));

create table if not exists public.community_group_proposals (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(btrim(name)) between 3 and 80),
  description text not null default '' check (char_length(description) <= 1000),
  group_type text not null check (group_type in ('community', 'private', 'study')),
  visibility text not null default 'listed' check (visibility in ('listed', 'private')),
  created_by uuid not null references auth.users(id) on delete cascade,
  status text not null default 'pending'
    check (status in ('pending', 'approved', 'rejected', 'cancelled')),
  review_note text not null default '' check (char_length(review_note) <= 500),
  reviewed_by uuid references auth.users(id),
  reviewed_at timestamptz,
  group_id uuid references public.community_groups(id) on delete set null,
  created_at timestamptz not null default now(),
  constraint private_group_visibility_check
    check (group_type <> 'private' or visibility = 'private')
);

create index if not exists community_group_proposals_status_created_idx
  on public.community_group_proposals(status, created_at desc);
create index if not exists community_group_proposals_creator_idx
  on public.community_group_proposals(created_by, created_at desc);

alter table public.community_group_proposals enable row level security;
revoke all on public.community_group_proposals from anon, authenticated;
grant select on public.community_group_proposals to authenticated;

drop policy if exists group_join_request_read on public.community_group_join_requests;
drop policy if exists group_join_request_insert_self on public.community_group_join_requests;
drop policy if exists group_join_request_admin_update on public.community_group_join_requests;

create or replace function private.is_group_moderator(p_group_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select exists (
    select 1
    from public.community_group_members m
    where m.group_id = p_group_id
      and m.user_id = (select auth.uid())
      and m.member_role in ('moderator', 'manager')
  );
$function$;

create policy group_proposals_read_own_or_admin
on public.community_group_proposals for select
to authenticated
using (created_by = (select auth.uid()) or (select private.is_admin()));

create policy group_join_request_read
on public.community_group_join_requests for select
to authenticated
using (
  user_id = (select auth.uid())
  or (select private.is_admin())
  or (select private.is_group_moderator(group_id))
);

create policy group_join_request_insert_self
on public.community_group_join_requests for insert
to authenticated
with check (
  user_id = (select auth.uid())
  and status = 'pending'
  and private.is_age_assured((select auth.uid()))
  and exists (
    select 1 from public.profiles p
    where p.id = (select auth.uid()) and p.status = 'active'
  )
  and exists (
    select 1 from public.community_groups g
    where g.id = group_id and g.is_active
  )
  and not exists (
    select 1 from public.community_group_members m
    where m.group_id = group_id and m.user_id = (select auth.uid())
  )
);

-- No direct updates to requests: decisions go through the checked RPC below.
revoke insert, update, delete on public.community_group_join_requests from authenticated;
grant select on public.community_group_join_requests to authenticated;

create or replace function public.submit_community_group_proposal(
  p_name text,
  p_description text,
  p_group_type text,
  p_visibility text default 'listed'
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user uuid := auth.uid();
  v_id uuid;
begin
  if v_user is null then raise exception 'Sign in to propose a group'; end if;
  if not private.is_age_assured(v_user) then
    raise exception 'Verified adult account required';
  end if;
  if not exists (select 1 from public.profiles p where p.id = v_user and p.status = 'active') then
    raise exception 'Active account required';
  end if;
  if p_group_type not in ('community', 'private', 'study') then
    raise exception 'Invalid community group type';
  end if;
  if p_visibility not in ('listed', 'private') then
    raise exception 'Invalid group visibility';
  end if;
  if p_group_type = 'private' and p_visibility <> 'private' then
    raise exception 'Private groups must use private visibility';
  end if;
  insert into public.community_group_proposals
    (name, description, group_type, visibility, created_by)
  values (btrim(p_name), coalesce(p_description, ''), p_group_type, p_visibility, v_user)
  returning id into v_id;
  return v_id;
end;
$function$;

create or replace function public.review_community_group_proposal(
  p_proposal_id uuid,
  p_approve boolean,
  p_review_note text default ''
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_proposal public.community_group_proposals%rowtype;
  v_group_id uuid;
  v_user uuid := auth.uid();
begin
  if v_user is null or not private.is_admin() then
    raise exception 'Administrator permission required';
  end if;
  select * into v_proposal
  from public.community_group_proposals
  where id = p_proposal_id and status = 'pending'
  for update;
  if not found then raise exception 'Pending group proposal not found'; end if;

  if p_approve then
    insert into public.community_groups
      (name, description, visibility, is_active, created_by, group_type)
    values
      (v_proposal.name, v_proposal.description, v_proposal.visibility,
       true, v_proposal.created_by, v_proposal.group_type)
    returning id into v_group_id;

    insert into public.community_group_members
      (group_id, user_id, member_role, added_by)
    values (v_group_id, v_proposal.created_by, 'moderator', v_user)
    on conflict (group_id, user_id) do update set member_role = 'moderator';
  end if;

  update public.community_group_proposals
  set status = case when p_approve then 'approved' else 'rejected' end,
      review_note = left(coalesce(p_review_note, ''), 500),
      reviewed_by = v_user,
      reviewed_at = now(),
      group_id = v_group_id
  where id = p_proposal_id;
  return v_group_id;
end;
$function$;

create or replace function public.create_official_community_group(
  p_name text,
  p_description text default '',
  p_visibility text default 'listed'
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user uuid := auth.uid();
  v_group_id uuid;
begin
  if v_user is null or private."current_role"() <> 'super_admin' then
    raise exception 'Super administrator permission required';
  end if;
  if p_visibility not in ('listed', 'private') then
    raise exception 'Invalid group visibility';
  end if;
  insert into public.community_groups
    (name, description, visibility, is_active, created_by, group_type)
  values (btrim(p_name), coalesce(p_description, ''), p_visibility,
          true, v_user, 'official')
  returning id into v_group_id;
  insert into public.community_group_members
    (group_id, user_id, member_role, added_by)
  values (v_group_id, v_user, 'moderator', v_user)
  on conflict (group_id, user_id) do update set member_role = 'moderator';
  return v_group_id;
end;
$function$;

create or replace function public.request_community_group_join(
  p_group_id uuid,
  p_message text default ''
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user uuid := auth.uid();
  v_request_id uuid;
begin
  if v_user is null then raise exception 'Sign in to request group membership'; end if;
  if not private.is_age_assured(v_user) then
    raise exception 'Verified adult account required';
  end if;
  if not exists (
    select 1 from public.profiles p where p.id = v_user and p.status = 'active'
  ) then raise exception 'Active account required'; end if;
  if not exists (
    select 1 from public.community_groups g
    where g.id = p_group_id and g.is_active
  ) then raise exception 'Active group not found'; end if;
  if exists (
    select 1 from public.community_group_members m
    where m.group_id = p_group_id and m.user_id = v_user
  ) then raise exception 'You are already a group member'; end if;
  if exists (
    select 1 from public.community_group_join_requests r
    where r.group_id = p_group_id and r.user_id = v_user and r.status = 'pending'
  ) then raise exception 'A join request is already pending'; end if;

  insert into public.community_group_join_requests(group_id, user_id, message)
  values (p_group_id, v_user, left(coalesce(p_message, ''), 500))
  returning id into v_request_id;
  return v_request_id;
end;
$function$;

create or replace function public.review_community_group_join_request(
  p_request_id uuid,
  p_approve boolean
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_request public.community_group_join_requests%rowtype;
  v_user uuid := auth.uid();
begin
  select * into v_request
  from public.community_group_join_requests
  where id = p_request_id and status = 'pending'
  for update;
  if not found then raise exception 'Pending join request not found'; end if;

  if v_user is null or not (
    private.is_admin() or private.is_group_moderator(v_request.group_id)
  ) then
    raise exception 'Group moderator permission required';
  end if;

  if p_approve then
    insert into public.community_group_members
      (group_id, user_id, member_role, added_by)
    values (v_request.group_id, v_request.user_id, 'member', v_user)
    on conflict (group_id, user_id) do nothing;
  end if;

  update public.community_group_join_requests
  set status = case when p_approve then 'approved' else 'declined' end,
      reviewed_by = v_user,
      reviewed_at = now()
  where id = p_request_id;
end;
$function$;

create or replace function public.remove_community_group_member(
  p_group_id uuid,
  p_member_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user uuid := auth.uid();
  v_target_role text;
begin
  if v_user is null then raise exception 'Sign in required'; end if;
  if not (private.is_admin() or private.is_group_moderator(p_group_id)) then
    raise exception 'Group moderator permission required';
  end if;

  select member_role into v_target_role
  from public.community_group_members
  where group_id = p_group_id and user_id = p_member_id;

  if not found then raise exception 'Group member not found'; end if;
  if not private.is_admin() and v_target_role in ('moderator', 'manager') then
    raise exception 'Only administrators can remove a group moderator';
  end if;
  delete from public.community_group_members
  where group_id = p_group_id and user_id = p_member_id;
end;
$function$;

create or replace function public.leave_community_group(p_group_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if auth.uid() is null then raise exception 'Sign in required'; end if;
  delete from public.community_group_members
  where group_id = p_group_id and user_id = auth.uid();
end;
$function$;

create or replace function public.archive_community_group(p_group_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if auth.uid() is null or not private.is_admin() then
    raise exception 'Administrator permission required';
  end if;
  update public.community_groups set is_active = false, updated_at = now()
  where id = p_group_id and is_active = true;
  if not found then raise exception 'Active group not found'; end if;
end;
$function$;

revoke all on function public.submit_community_group_proposal(text,text,text,text) from public, anon;
revoke all on function public.review_community_group_proposal(uuid,boolean,text) from public, anon;
revoke all on function public.request_community_group_join(uuid,text) from public, anon;
revoke all on function public.create_official_community_group(text,text,text) from public, anon;
revoke all on function public.review_community_group_join_request(uuid,boolean) from public, anon;
revoke all on function public.remove_community_group_member(uuid,uuid) from public, anon;
revoke all on function public.leave_community_group(uuid) from public, anon;
revoke all on function public.archive_community_group(uuid) from public, anon;

grant execute on function public.submit_community_group_proposal(text,text,text,text) to authenticated;
grant execute on function public.review_community_group_proposal(uuid,boolean,text) to authenticated;
grant execute on function public.request_community_group_join(uuid,text) to authenticated;
grant execute on function public.create_official_community_group(text,text,text) to authenticated;
grant execute on function public.review_community_group_join_request(uuid,boolean) to authenticated;
grant execute on function public.remove_community_group_member(uuid,uuid) to authenticated;
grant execute on function public.leave_community_group(uuid) to authenticated;
grant execute on function public.archive_community_group(uuid) to authenticated;
