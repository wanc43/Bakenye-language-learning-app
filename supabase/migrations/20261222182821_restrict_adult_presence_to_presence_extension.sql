drop policy if exists bakenye_adult_presence_read on realtime.messages;
drop policy if exists bakenye_adult_presence_receive on realtime.messages;
drop policy if exists bakenye_adult_presence_track on realtime.messages;
create policy bakenye_adult_presence_receive on realtime.messages for select to authenticated
using (
 (select realtime.topic())='bakenye:presence:adults'
 and realtime.messages.extension='presence'
 and exists(select 1 from public.member_profiles mp where mp.user_id=auth.uid() and mp.age_band='18_plus' and mp.show_online_status=true)
);
create policy bakenye_adult_presence_track on realtime.messages for insert to authenticated
with check (
 (select realtime.topic())='bakenye:presence:adults'
 and realtime.messages.extension='presence'
 and exists(select 1 from public.member_profiles mp where mp.user_id=auth.uid() and mp.age_band='18_plus' and mp.show_online_status=true)
);
