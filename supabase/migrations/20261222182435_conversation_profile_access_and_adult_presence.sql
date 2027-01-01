drop policy if exists member_profiles_read_self_or_discoverable on public.member_profiles;
create policy member_profiles_read_self_or_discoverable on public.member_profiles for select to authenticated
using (
 user_id=auth.uid()
 or (
  is_discoverable=true
  and age_band in ('13_15','16_17','18_plus')
  and (
   ((select private.current_member_age_band()) in ('13_15','16_17') and age_band in ('13_15','16_17'))
   or ((select private.current_member_age_band())='18_plus' and age_band='18_plus')
  )
 )
 or exists(
  select 1 from public.direct_conversations c
  where auth.uid() in (c.user_one,c.user_two)
    and user_id in (c.user_one,c.user_two)
 )
);

create policy bakenye_adult_presence_read on realtime.messages
for select to authenticated
using (
 (select realtime.topic())='bakenye:presence:adults'
 and exists(select 1 from public.member_profiles mp where mp.user_id=auth.uid() and mp.age_band='18_plus' and mp.show_online_status=true)
);
create policy bakenye_adult_presence_track on realtime.messages
for insert to authenticated
with check (
 (select realtime.topic())='bakenye:presence:adults'
 and exists(select 1 from public.member_profiles mp where mp.user_id=auth.uid() and mp.age_band='18_plus' and mp.show_online_status=true)
);