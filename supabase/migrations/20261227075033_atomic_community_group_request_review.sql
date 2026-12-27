-- Review a group join request and add membership as one transaction.
-- SECURITY INVOKER keeps the caller's RLS policies in force.
create or replace function public.admin_review_community_group_join_request(
  p_request_id uuid,
  p_approve boolean
)
returns void
language plpgsql
security invoker
set search_path = public, pg_temp
as $function$
declare
  v_group_id uuid;
  v_user_id uuid;
  v_status text;
begin
  if auth.uid() is null or not private.is_admin() then
    raise insufficient_privilege using message = 'Administrator access required.';
  end if;

  select group_id, user_id, status
    into v_group_id, v_user_id, v_status
    from public.community_group_join_requests
   where id = p_request_id
   for update;

  if not found then
    raise exception 'Group join request not found.';
  end if;

  if v_status <> 'pending' then
    raise exception 'Group join request has already been reviewed.';
  end if;

  if p_approve then
    insert into public.community_group_members (
      group_id, user_id, member_role, added_by
    )
    values (
      v_group_id, v_user_id, 'member', auth.uid()
    )
    on conflict (group_id, user_id) do nothing;
  end if;

  update public.community_group_join_requests
     set status = case when p_approve then 'approved' else 'declined' end,
         reviewed_by = auth.uid(),
         reviewed_at = now()
   where id = p_request_id
     and status = 'pending';

  if not found then
    raise exception 'Group join request changed while it was being reviewed.';
  end if;
end;
$function$;

revoke all on function public.admin_review_community_group_join_request(uuid, boolean) from public;
revoke all on function public.admin_review_community_group_join_request(uuid, boolean) from anon;
grant execute on function public.admin_review_community_group_join_request(uuid, boolean) to authenticated;
