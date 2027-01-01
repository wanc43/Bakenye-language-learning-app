create or replace function private.is_group_member(p_group_id uuid)
returns boolean language sql stable security definer set search_path=''
as $$
 select exists(
   select 1 from public.community_group_members m
   where m.group_id=p_group_id and m.user_id=auth.uid()
 );
$$;
revoke all on function private.is_group_member(uuid) from public,anon;
grant execute on function private.is_group_member(uuid) to authenticated;

drop policy if exists group_members_read_members on public.community_group_members;
create policy group_members_read_members on public.community_group_members for select to authenticated
using (private.is_group_member(community_group_members.group_id) or (select private.is_admin()));

drop policy if exists group_messages_read_members on public.community_group_messages;
create policy group_messages_read_members on public.community_group_messages for select to authenticated
using (private.is_group_member(community_group_messages.group_id));

drop policy if exists group_messages_insert_members on public.community_group_messages;
create policy group_messages_insert_members on public.community_group_messages for insert to authenticated
with check (sender_id=auth.uid() and private.is_group_member(community_group_messages.group_id));