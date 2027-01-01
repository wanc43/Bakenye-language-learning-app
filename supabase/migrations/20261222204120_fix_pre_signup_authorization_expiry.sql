alter table private.pre_signup_authorizations drop constraint if exists pre_signup_consent_state;
alter table private.pre_signup_authorizations add constraint pre_signup_consent_state check (
 (age_band='18_plus' and status in('authorized','consumed','expired','cancelled') and guardian_token_hash is null and consented_at is null and consent_version is null)
 or (age_band in('13_15','16_17') and (
  (status='pending_guardian' and guardian_token_hash is not null and consented_at is null and consent_version is null)
  or (status in('authorized','consumed') and guardian_token_hash is null and consented_at is not null and consent_version is not null)
  or status in('expired','cancelled')
 )));
create or replace function public._pre_signup_status(p_request_id uuid,p_signup_token_hash text)
returns table(age_band text,status text,expires_at timestamptz)
language plpgsql security definer set search_path=''
as $$
begin
 update private.pre_signup_authorizations set status='expired',guardian_token_hash=null,updated_at=now()
 where request_id=p_request_id and signup_token_hash=p_signup_token_hash and status in('pending_guardian','authorized') and expires_at<=now();
 return query select a.age_band,a.status,a.expires_at from private.pre_signup_authorizations a
 where a.request_id=p_request_id and a.signup_token_hash=p_signup_token_hash and a.status in('pending_guardian','authorized') and a.expires_at>now();
end;
$$;
revoke all on function public._pre_signup_status(uuid,text) from public,anon,authenticated;
grant execute on function public._pre_signup_status(uuid,text) to service_role;
