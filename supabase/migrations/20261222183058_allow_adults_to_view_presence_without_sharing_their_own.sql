create or replace function public.can_use_adult_presence()
returns boolean language sql stable security invoker set search_path=''
as $$ select coalesce((select mp.age_band='18_plus' from public.member_profiles mp where mp.user_id=auth.uid()),false); $$;
create or replace function public.can_track_adult_presence()
returns boolean language sql stable security invoker set search_path=''
as $$ select coalesce((select mp.age_band='18_plus' and mp.show_online_status from public.member_profiles mp where mp.user_id=auth.uid()),false); $$;
revoke all on function public.can_use_adult_presence() from public,anon;
revoke all on function public.can_track_adult_presence() from public,anon;
grant execute on function public.can_use_adult_presence() to authenticated;
grant execute on function public.can_track_adult_presence() to authenticated;
drop policy if exists bakenye_adult_presence_receive on realtime.messages;
drop policy if exists bakenye_adult_presence_track on realtime.messages;
create policy bakenye_adult_presence_receive on realtime.messages for select to authenticated
using((select realtime.topic())='bakenye:presence:adults' and realtime.messages.extension='presence'
 and exists(select 1 from public.member_profiles mp where mp.user_id=auth.uid() and mp.age_band='18_plus'));
create policy bakenye_adult_presence_track on realtime.messages for insert to authenticated
with check((select realtime.topic())='bakenye:presence:adults' and realtime.messages.extension='presence'
 and exists(select 1 from public.member_profiles mp where mp.user_id=auth.uid() and mp.age_band='18_plus' and mp.show_online_status=true));
