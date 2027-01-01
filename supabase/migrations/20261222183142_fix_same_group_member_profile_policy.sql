drop policy if exists member_profiles_read_same_group on public.member_profiles;
create policy member_profiles_read_same_group on public.member_profiles for select to authenticated
using (
 exists(
  select 1
  from public.community_group_members mine
  join public.community_group_members theirs on theirs.group_id=mine.group_id
  where mine.user_id=auth.uid()
    and theirs.user_id=member_profiles.user_id
    and (
      ((select private.current_member_age_band())='18_plus' and member_profiles.age_band='18_plus')
      or ((select private.current_member_age_band()) in('13_15','16_17') and member_profiles.age_band in('13_15','16_17'))
    )
 )
);