-- Prevent duplicate pending join requests under concurrent submissions.
create unique index if not exists community_group_join_requests_one_pending_per_user
  on public.community_group_join_requests(group_id, user_id)
  where status = 'pending';
