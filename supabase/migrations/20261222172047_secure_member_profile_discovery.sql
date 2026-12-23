-- Harden profile discovery without SECURITY DEFINER views or client-callable definer RPCs.
-- Age bands remain unreadable; RLS enforces the age filter on the underlying table.

create or replace function public.guard_member_profile_safety()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    if new.age_band is not null or new.age_band_set_at is not null then
      raise exception 'Age band must be set after profile creation' using errcode = '22023';
    end if;
  else
    if old.age_band is not null and new.age_band is distinct from old.age_band then
      raise exception 'Age band cannot be changed after it is set' using errcode = '23514';
    end if;
    if old.age_band is null and new.age_band is not null then
      if new.age_band not in ('under_13','13_15','16_17','18_plus') then
        raise exception 'Invalid age band' using errcode = '22023';
      end if;
      new.age_band_set_at := now();
      if new.age_band = 'under_13' then
        new.is_discoverable := false;
      end if;
    end if;
  end if;

  if new.is_discoverable and new.age_band not in ('13_15','16_17','18_plus') then
    raise exception 'An eligible age band is required for discovery' using errcode = '23514';
  end if;

  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists member_profiles_guard_safety on public.member_profiles;
create trigger member_profiles_guard_safety
before insert or update on public.member_profiles
for each row execute function public.guard_member_profile_safety();

grant update (age_band) on public.member_profiles to authenticated;

create or replace view public.discoverable_profiles
with (security_invoker = true)
as
select user_id, username, display_name, bio, location_label, interests,
       show_online_status, created_at
from public.member_profiles
where is_discoverable = true;

drop function if exists public.set_my_age_band(text);
