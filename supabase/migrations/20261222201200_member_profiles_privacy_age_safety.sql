-- Private member profiles and age-aware discovery foundation.
-- Public identity is separate from authentication and role administration data.

create table public.member_profiles (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  username text not null unique
    check (username = lower(username) and username ~ '^[a-z0-9_]{3,24}$'),
  display_name text not null
    check (char_length(btrim(display_name)) between 1 and 40),
  bio text not null default '' check (char_length(bio) <= 240),
  location_label text not null default '' check (char_length(location_label) <= 80),
  interests text[] not null default '{}' check (cardinality(interests) <= 10),
  age_band text check (age_band is null or age_band in ('under_13','13_15','16_17','18_plus')),
  age_band_set_at timestamptz,
  is_discoverable boolean not null default false,
  show_online_status boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint member_profiles_age_band_timestamp_check
    check ((age_band is null and age_band_set_at is null)
        or (age_band is not null and age_band_set_at is not null))
);

create index member_profiles_discovery_idx
  on public.member_profiles (username)
  where is_discoverable = true and age_band in ('13_15','16_17','18_plus');

create or replace function public.set_member_profile_updated_at()
returns trigger language plpgsql set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

create trigger member_profiles_set_updated_at
before update on public.member_profiles
for each row execute function public.set_member_profile_updated_at();

alter table public.member_profiles enable row level security;

create policy member_profiles_read_self_or_discoverable
on public.member_profiles for select to authenticated
using (
  user_id = (select auth.uid())
  or (is_discoverable = true and age_band in ('13_15','16_17','18_plus'))
);

create policy member_profiles_insert_self
on public.member_profiles for insert to authenticated
with check (
  user_id = (select auth.uid())
  and age_band is null and age_band_set_at is null
  and is_discoverable = false
);

create policy member_profiles_update_self
on public.member_profiles for update to authenticated
using (user_id = (select auth.uid()))
with check (
  user_id = (select auth.uid())
  and (is_discoverable = false or age_band in ('13_15','16_17','18_plus'))
);

-- Age-band fields are not selectable through the Data API.
revoke all on public.member_profiles from anon, authenticated;
grant select (
  user_id, username, display_name, bio, location_label, interests,
  is_discoverable, show_online_status, created_at, updated_at
) on public.member_profiles to authenticated;
grant insert (
  user_id, username, display_name, bio, location_label, interests,
  is_discoverable, show_online_status
) on public.member_profiles to authenticated;
grant update (
  username, display_name, bio, location_label, interests,
  is_discoverable, show_online_status
) on public.member_profiles to authenticated;

-- This view intentionally runs with its owner's privileges so its age-band
-- filter can be applied without granting clients access to the age_band column.
create view public.discoverable_profiles
with (security_barrier = true)
as
select user_id, username, display_name, bio, location_label, interests,
       show_online_status, created_at
from public.member_profiles
where is_discoverable = true
  and age_band in ('13_15','16_17','18_plus');

grant select on public.discoverable_profiles to authenticated;

-- Self-declared safety band is write-once and never returned in discovery.
create or replace function public.set_my_age_band(p_age_band text)
returns text language plpgsql security definer set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  if p_age_band not in ('under_13','13_15','16_17','18_plus') then
    raise exception 'Invalid age band' using errcode = '22023';
  end if;

  update public.member_profiles
  set age_band = p_age_band,
      age_band_set_at = now(),
      is_discoverable = case when p_age_band = 'under_13' then false else is_discoverable end,
      updated_at = now()
  where user_id = v_user_id and age_band is null;

  if not found then
    raise exception 'Age band is already set or profile is missing' using errcode = '23514';
  end if;
  return p_age_band;
end;
$$;

revoke all on function public.set_my_age_band(text) from public, anon;
grant execute on function public.set_my_age_band(text) to authenticated;
