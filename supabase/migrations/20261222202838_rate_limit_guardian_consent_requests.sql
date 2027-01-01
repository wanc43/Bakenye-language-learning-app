create or replace function public._age_assurance_set(
 p_user_id uuid,p_age_band text,p_status text,p_guardian_email text default null,
 p_token_hash text default null,p_expires_at timestamptz default null
)
returns void language plpgsql security definer set search_path=''
as $$
declare prior private.age_assurance%rowtype;
begin
 if p_age_band not in('13_15','16_17','18_plus') then raise exception 'Unsupported age band'; end if;
 select * into prior from private.age_assurance where user_id=p_user_id for update;
 if found and prior.status='verified' then
  if prior.age_band=p_age_band then return; end if;
  raise exception 'A verified age group cannot be changed through self-service. Contact support for a review.';
 end if;
 if found and prior.status='pending_guardian' and prior.updated_at > now()-interval '5 minutes' then
  raise exception 'A guardian consent email was recently requested. Wait five minutes before requesting another.';
 end if;
 if p_age_band='18_plus' and p_status<>'verified' then raise exception 'Adult age assurance must be verified'; end if;
 if p_age_band in('13_15','16_17') and (p_status<>'pending_guardian' or p_token_hash is null or p_expires_at is null) then
  raise exception 'Minor accounts require a guardian consent request';
 end if;
 insert into private.age_assurance(user_id,age_band,status,guardian_email,consent_token_hash,consent_expires_at,guardian_email_verified_at,consented_at,consent_version,updated_at)
 values(p_user_id,p_age_band,p_status,p_guardian_email,p_token_hash,p_expires_at,null,null,null,now())
 on conflict(user_id) do update set age_band=excluded.age_band,status=excluded.status,
 guardian_email=excluded.guardian_email,consent_token_hash=excluded.consent_token_hash,
 consent_expires_at=excluded.consent_expires_at,guardian_email_verified_at=null,
 consented_at=null,consent_version=null,dob_asserted_at=now(),updated_at=now();
end; $$;
revoke all on function public._age_assurance_set(uuid,text,text,text,text,timestamptz) from public,anon,authenticated;
grant execute on function public._age_assurance_set(uuid,text,text,text,text,timestamptz) to service_role;
