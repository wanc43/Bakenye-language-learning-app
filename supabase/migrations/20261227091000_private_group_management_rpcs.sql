-- Keep privileged group operations in the private schema.
-- Public RPC endpoints are invoker wrappers; the private functions perform authorization.

alter function public.submit_community_group_proposal(text,text,text,text) set schema private;
alter function public.review_community_group_proposal(uuid,boolean,text) set schema private;
alter function public.create_official_community_group(text,text,text) set schema private;
alter function public.request_community_group_join(uuid,text) set schema private;
alter function public.review_community_group_join_request(uuid,boolean) set schema private;
alter function public.remove_community_group_member(uuid,uuid) set schema private;
alter function public.leave_community_group(uuid) set schema private;
alter function public.archive_community_group(uuid) set schema private;

revoke all on function private.submit_community_group_proposal(text,text,text,text) from public, anon;
revoke all on function private.review_community_group_proposal(uuid,boolean,text) from public, anon;
revoke all on function private.create_official_community_group(text,text,text) from public, anon;
revoke all on function private.request_community_group_join(uuid,text) from public, anon;
revoke all on function private.review_community_group_join_request(uuid,boolean) from public, anon;
revoke all on function private.remove_community_group_member(uuid,uuid) from public, anon;
revoke all on function private.leave_community_group(uuid) from public, anon;
revoke all on function private.archive_community_group(uuid) from public, anon;

grant usage on schema private to authenticated;
grant execute on function private.submit_community_group_proposal(text,text,text,text) to authenticated;
grant execute on function private.review_community_group_proposal(uuid,boolean,text) to authenticated;
grant execute on function private.create_official_community_group(text,text,text) to authenticated;
grant execute on function private.request_community_group_join(uuid,text) to authenticated;
grant execute on function private.review_community_group_join_request(uuid,boolean) to authenticated;
grant execute on function private.remove_community_group_member(uuid,uuid) to authenticated;
grant execute on function private.leave_community_group(uuid) to authenticated;
grant execute on function private.archive_community_group(uuid) to authenticated;

create or replace function public.submit_community_group_proposal(
  p_name text, p_description text, p_group_type text, p_visibility text default 'listed'
)
returns uuid language sql security invoker set search_path = ''
as $function$
  select private.submit_community_group_proposal(p_name, p_description, p_group_type, p_visibility);
$function$;

create or replace function public.review_community_group_proposal(
  p_proposal_id uuid, p_approve boolean, p_review_note text default ''
)
returns uuid language sql security invoker set search_path = ''
as $function$
  select private.review_community_group_proposal(p_proposal_id, p_approve, p_review_note);
$function$;

create or replace function public.create_official_community_group(
  p_name text, p_description text default '', p_visibility text default 'listed'
)
returns uuid language sql security invoker set search_path = ''
as $function$
  select private.create_official_community_group(p_name, p_description, p_visibility);
$function$;

create or replace function public.request_community_group_join(
  p_group_id uuid, p_message text default ''
)
returns uuid language sql security invoker set search_path = ''
as $function$
  select private.request_community_group_join(p_group_id, p_message);
$function$;

create or replace function public.review_community_group_join_request(
  p_request_id uuid, p_approve boolean
)
returns void language sql security invoker set search_path = ''
as $function$
  select private.review_community_group_join_request(p_request_id, p_approve);
$function$;

create or replace function public.remove_community_group_member(
  p_group_id uuid, p_member_id uuid
)
returns void language sql security invoker set search_path = ''
as $function$
  select private.remove_community_group_member(p_group_id, p_member_id);
$function$;

create or replace function public.leave_community_group(p_group_id uuid)
returns void language sql security invoker set search_path = ''
as $function$
  select private.leave_community_group(p_group_id);
$function$;

create or replace function public.archive_community_group(p_group_id uuid)
returns void language sql security invoker set search_path = ''
as $function$
  select private.archive_community_group(p_group_id);
$function$;

revoke all on function public.submit_community_group_proposal(text,text,text,text) from public, anon;
revoke all on function public.review_community_group_proposal(uuid,boolean,text) from public, anon;
revoke all on function public.create_official_community_group(text,text,text) from public, anon;
revoke all on function public.request_community_group_join(uuid,text) from public, anon;
revoke all on function public.review_community_group_join_request(uuid,boolean) from public, anon;
revoke all on function public.remove_community_group_member(uuid,uuid) from public, anon;
revoke all on function public.leave_community_group(uuid) from public, anon;
revoke all on function public.archive_community_group(uuid) from public, anon;

grant execute on function public.submit_community_group_proposal(text,text,text,text) to authenticated;
grant execute on function public.review_community_group_proposal(uuid,boolean,text) to authenticated;
grant execute on function public.create_official_community_group(text,text,text) to authenticated;
grant execute on function public.request_community_group_join(uuid,text) to authenticated;
grant execute on function public.review_community_group_join_request(uuid,boolean) to authenticated;
grant execute on function public.remove_community_group_member(uuid,uuid) to authenticated;
grant execute on function public.leave_community_group(uuid) to authenticated;
grant execute on function public.archive_community_group(uuid) to authenticated;
