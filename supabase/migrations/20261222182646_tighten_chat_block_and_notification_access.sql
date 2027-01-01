drop policy if exists direct_conversations_read_participants on public.direct_conversations;
create policy direct_conversations_read_participants on public.direct_conversations for select to authenticated
using (
 auth.uid() in (user_one,user_two)
 and not exists(select 1 from public.user_blocks b
   where (b.blocker_id=direct_conversations.user_one and b.blocked_id=direct_conversations.user_two)
      or (b.blocker_id=direct_conversations.user_two and b.blocked_id=direct_conversations.user_one))
);

revoke update on public.app_notifications from authenticated;
grant update(is_read) on public.app_notifications to authenticated;

create or replace function private.notify_group_join_request()
returns trigger language plpgsql security definer set search_path=''
as $$
begin
 insert into public.app_notifications(user_id,actor_id,notification_type,title,body,entity_id)
 select p.id,new.user_id,'group_join_request','New group join request',left(new.message,180),new.group_id
 from public.profiles p
 where p.role in ('admin','super_admin') and p.status='active' and p.id<>new.user_id;
 return new;
end $$;
create trigger notify_group_join_request after insert on public.community_group_join_requests
for each row execute function private.notify_group_join_request();
revoke all on function private.notify_group_join_request() from public,anon,authenticated;