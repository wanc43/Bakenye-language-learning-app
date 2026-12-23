-- Create private profiles for existing adult-attested accounts.
insert into public.member_profiles(user_id,username,display_name)
select a.user_id, 'm_' || left(replace(a.user_id::text,'-',''),22),
  coalesce(nullif(left(btrim(p.name),40),''),'Bakenye learner')
from private.age_assurance a
join public.profiles p on p.id=a.user_id
where private.is_age_assured(a.user_id)
on conflict (user_id) do nothing;

update public.member_profiles m
set age_band='18_plus', is_discoverable=false, show_online_status=false
where m.age_band is null and private.is_age_assured(m.user_id);
