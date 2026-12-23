alter table public.community_group_join_requests drop constraint if exists community_group_join_requests_group_id_user_id_key;
create unique index if not exists community_group_join_requests_one_pending
 on public.community_group_join_requests(group_id,user_id) where status='pending';
drop policy if exists group_join_request_insert_self on public.community_group_join_requests;
create policy group_join_request_insert_self on public.community_group_join_requests for insert to authenticated
with check(
 user_id=auth.uid() and status='pending'
 and exists(select 1 from public.member_profiles mp where mp.user_id=auth.uid() and mp.age_band in('13_15','16_17','18_plus'))
 and exists(select 1 from public.community_groups g where g.id=group_id and g.is_active=true and g.visibility='listed')
 and not exists(select 1 from public.community_group_members m where m.group_id=group_id and m.user_id=auth.uid())
);
