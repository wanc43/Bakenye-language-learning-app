drop policy if exists group_members_read_members on public.community_group_members;
create policy group_members_read_members on public.community_group_members for select to authenticated
using (exists(select 1 from public.community_group_members mine where mine.group_id=community_group_members.group_id and mine.user_id=auth.uid()) or (select private.is_admin()));

drop policy if exists group_messages_read_members on public.community_group_messages;
create policy group_messages_read_members on public.community_group_messages for select to authenticated
using (exists(select 1 from public.community_group_members m where m.group_id=community_group_messages.group_id and m.user_id=auth.uid()));

drop policy if exists group_messages_insert_members on public.community_group_messages;
create policy group_messages_insert_members on public.community_group_messages for insert to authenticated
with check (sender_id=auth.uid() and exists(select 1 from public.community_group_members m where m.group_id=community_group_messages.group_id and m.user_id=auth.uid()));

create or replace function private.guard_group_membership()
returns trigger language plpgsql security definer set search_path=''
as $$
begin
 if not (select private.is_admin()) then
   raise exception 'Only administrators can manage group membership' using errcode='42501';
 end if;
 return coalesce(new,old);
end $$;
create trigger community_group_members_admin_guard
before insert or update or delete on public.community_group_members
for each row execute function private.guard_group_membership();
revoke all on function private.guard_group_membership() from public,anon,authenticated;