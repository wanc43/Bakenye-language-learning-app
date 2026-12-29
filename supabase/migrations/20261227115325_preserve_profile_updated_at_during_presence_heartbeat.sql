create or replace function public.guard_member_profile_safety()
returns trigger
language plpgsql
set search_path = ''
as $function$
begin
  if tg_op = 'INSERT' then
    if new.age_band is not null or new.age_band_set_at is not null then
      raise exception 'Age band must be set after profile creation' using errcode = '22023';
    end if;
  else
    if old.age_band is not null and new.age_band is distinct from old.age_band
       and not (new.age_band = '18_plus' and old.age_band in ('under_13','13_15','16_17')) then
      raise exception 'Age band cannot be changed after it is set' using errcode = '23514';
    end if;
    if old.age_band is null and new.age_band is not null then
      if new.age_band <> '18_plus' then
        raise exception 'Bakenye is for adults aged 18 and over' using errcode = '22023';
      end if;
      new.age_band_set_at := now();
    end if;
  end if;

  if new.is_discoverable and new.age_band <> '18_plus' then
    raise exception 'Adult age band is required for discovery' using errcode = '23514';
  end if;

  if tg_op = 'INSERT' then
    new.updated_at := now();
  elsif (pg_catalog.to_jsonb(new) - 'last_seen_at' - 'updated_at')
        is distinct from
        (pg_catalog.to_jsonb(old) - 'last_seen_at' - 'updated_at') then
    new.updated_at := now();
  end if;
  return new;
end;
$function$;

create or replace function public.set_member_profile_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $function$
begin
  if (pg_catalog.to_jsonb(new) - 'last_seen_at' - 'updated_at')
     is distinct from
     (pg_catalog.to_jsonb(old) - 'last_seen_at' - 'updated_at') then
    new.updated_at := now();
  end if;
  return new;
end;
$function$;
