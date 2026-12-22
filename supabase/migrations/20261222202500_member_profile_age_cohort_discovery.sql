-- Separate youth and adult discovery cohorts; keep age-band values private.
create or replace function private.current_member_age_band()
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select mp.age_band
  from public.member_profiles as mp
  where mp.user_id = auth.uid()
  limit 1;
$$;

revoke all on function private.current_member_age_band() from public, anon;
grant usage on schema private to authenticated;
grant execute on function private.current_member_age_band() to authenticated;

drop policy if exists member_profiles_read_self_or_discoverable on public.member_profiles;
create policy member_profiles_read_self_or_discoverable
on public.member_profiles for select to authenticated
using (
  user_id = (select auth.uid())
  or (
    is_discoverable = true
    and age_band in ('13_15','16_17','18_plus')
    and (
      (
        (select private.current_member_age_band()) in ('13_15','16_17')
        and age_band in ('13_15','16_17')
      )
      or (
        (select private.current_member_age_band()) = '18_plus'
        and age_band = '18_plus'
      )
    )
  )
);

-- Users can see that their age band is set, but cannot read the value itself.
grant select (age_band_set_at) on public.member_profiles to authenticated;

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
      if new.age_band in ('under_13','13_15','16_17') then
        new.is_discoverable := case when new.age_band = 'under_13' then false else new.is_discoverable end;
        new.show_online_status := false;
      end if;
    end if;
  end if;

  if new.is_discoverable and new.age_band not in ('13_15','16_17','18_plus') then
    raise exception 'An eligible age band is required for discovery' using errcode = '23514';
  end if;
  if new.age_band in ('under_13','13_15','16_17') then
    new.show_online_status := false;
  end if;

  new.updated_at := now();
  return new;
end;
$$;
