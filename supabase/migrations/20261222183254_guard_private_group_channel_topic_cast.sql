drop policy if exists bakenye_private_group_read on realtime.messages;
create policy bakenye_private_group_read on realtime.messages for select to authenticated
using(
 (select realtime.topic()) like 'group:%'
 and private.is_group_member(
   case when (select realtime.topic()) like 'group:%'
     then split_part((select realtime.topic()),':',2)::uuid
     else null end
 )
);