drop policy if exists group_join_request_insert_self on public.community_group_join_requests;

create policy group_join_request_insert_self
on public.community_group_join_requests
for insert
to authenticated
with check (
  user_id = (select auth.uid())
  and status = 'pending'
  and exists (
    select 1
    from public.member_profiles mp
    where mp.user_id = (select auth.uid())
      and mp.age_band = any (array['13_15','16_17','18_plus']::text[])
  )
  and exists (
    select 1
    from public.community_groups g
    where g.id = community_group_join_requests.group_id
      and g.is_active = true
      and g.visibility = 'listed'
  )
  and not exists (
    select 1
    from public.community_group_members m
    where m.group_id = community_group_join_requests.group_id
      and m.user_id = (select auth.uid())
  )
);
