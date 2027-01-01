drop policy if exists bakenye_private_chat_hub_read on realtime.messages;
create policy bakenye_private_chat_hub_read on realtime.messages for select to authenticated
using((select realtime.topic())='chat-hub:'||(select auth.uid())::text);

drop policy if exists bakenye_private_dm_read on realtime.messages;
create policy bakenye_private_dm_read on realtime.messages for select to authenticated
using(
 (select realtime.topic()) like 'dm:%'
 and exists(
  select 1 from public.direct_conversations c
  where c.id::text=split_part((select realtime.topic()),':',2)
    and auth.uid() in(c.user_one,c.user_two)
    and not exists(select 1 from public.user_blocks b where
      (b.blocker_id=c.user_one and b.blocked_id=c.user_two)
      or (b.blocker_id=c.user_two and b.blocked_id=c.user_one))
 )
);

drop policy if exists bakenye_private_group_read on realtime.messages;
create policy bakenye_private_group_read on realtime.messages for select to authenticated
using(
 (select realtime.topic()) like 'group:%'
 and private.is_group_member(split_part((select realtime.topic()),':',2)::uuid)
);

drop policy if exists bakenye_private_notifications_read on realtime.messages;
create policy bakenye_private_notifications_read on realtime.messages for select to authenticated
using((select realtime.topic())='notifications:'||(select auth.uid())::text);