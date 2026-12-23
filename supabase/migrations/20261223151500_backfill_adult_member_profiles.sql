-- Existing adult-attested users predate member profiles. Keep discovery opt-in.
insert into public.member_profiles(user_id,username,display_name,age_band,age_band_set_at,is_discoverable,show_online_status)
select a.user_id, 'member_' || left(replace(a.user_id::text,'-',''), 17),
  coalesce(nullif(left(btrim(p.name),40),''),'Bakenye learner'),
  '18_plus', coalesce(a.adult_attested_at,now()), false, false
from private.age_assurance a
join public.profiles p on p.id=a.user_id
where private.is_age_assured(a.user_id)
on conflict (user_id) do nothing;
