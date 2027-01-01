create or replace function public._age_assurance_set(
  p_user_id uuid,
  p_age_band text,
  p_status text,
  p_guardian_email text default null,
  p_token_hash text default null,
  p_expires_at timestamptz default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_age_band not in ('13_15','16_17','18_plus') then
    raise exception 'Unsupported age band';
  end if;
  if p_age_band = '18_plus' and p_status <> 'verified' then
    raise exception 'Adult age assurance must be verified';
  end if;
  if p_age_band in ('13_15','16_17') and
     (p_status <> 'pending_guardian' or p_guardian_email is null
      or p_token_hash is null or p_expires_at is null) then
    raise exception 'Minor accounts require a guardian consent request';
  end if;
  insert into private.age_assurance(
    user_id, age_band, status, guardian_email, consent_token_hash,
    consent_expires_at, guardian_email_verified_at, consented_at,
    consent_version, updated_at
  ) values (
    p_user_id, p_age_band, p_status, p_guardian_email, p_token_hash,
    p_expires_at, null, null, null, now()
  )
  on conflict (user_id) do update set
    age_band = excluded.age_band,
    status = excluded.status,
    guardian_email = excluded.guardian_email,
    consent_token_hash = excluded.consent_token_hash,
    consent_expires_at = excluded.consent_expires_at,
    guardian_email_verified_at = null,
    consented_at = null,
    consent_version = null,
    dob_asserted_at = now(),
    updated_at = now();
end;
$$;

create or replace function public._age_assurance_confirm(
  p_token_hash text,
  p_consent_version text
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare changed integer;
begin
  if p_consent_version is null or length(p_consent_version) > 40 then
    return false;
  end if;
  update private.age_assurance
  set status = 'verified',
      guardian_email = null,
      consent_token_hash = null,
      consent_expires_at = null,
      guardian_email_verified_at = now(),
      consented_at = now(),
      consent_version = p_consent_version,
      updated_at = now()
  where consent_token_hash = p_token_hash
    and status = 'pending_guardian'
    and consent_expires_at > now();
  get diagnostics changed = row_count;
  return changed = 1;
end;
$$;

create or replace function public._age_assurance_status(p_user_id uuid)
returns table(age_band text, status text, consented_at timestamptz)
language sql
stable
security definer
set search_path = ''
as $$
  select aa.age_band, aa.status, aa.consented_at
  from private.age_assurance aa
  where aa.user_id = p_user_id;
$$;

revoke all on function public._age_assurance_set(uuid,text,text,text,text,timestamptz) from public, anon, authenticated;
revoke all on function public._age_assurance_confirm(text,text) from public, anon, authenticated;
revoke all on function public._age_assurance_status(uuid) from public, anon, authenticated;
grant execute on function public._age_assurance_set(uuid,text,text,text,text,timestamptz) to service_role;
grant execute on function public._age_assurance_confirm(text,text) to service_role;
grant execute on function public._age_assurance_status(uuid) to service_role;
