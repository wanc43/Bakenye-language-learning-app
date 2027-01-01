-- Force all group lifecycle and membership changes through authorization-checked RPCs.
revoke insert, update, delete on public.community_groups from anon, authenticated;
grant select on public.community_groups to authenticated;

revoke insert, update, delete on public.community_group_members from anon, authenticated;
grant select on public.community_group_members to authenticated;
