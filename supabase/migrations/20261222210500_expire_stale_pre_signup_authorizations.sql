create or replace function public._pre_signup_create(p_request_id uuid,p_age_band text,p_status text,p_signup_token_hash text,p_guardian_token_hash text,p_expires_at timestamptz)
returns void language plpgsql security definer set search_path=''
as $$
begin
 if p_age_band not in ('13_15','16_17','18_plus') then raise exception 'Invalid age band'; end if;
 if p_status not in ('pending_guardian','authorized') then raise exception 'Invalid authorization state'; end if;
 if p_signup_token_hash is null or length(p_signup_token_hash)<>64 then raise exception 'Invalid signup authorization'; end if;
 if p_expires_at is null or p_expires_at<=now() or p_expires_at>now()+interval '73 hours' then raise exception 'Invalid authorization expiry'; end if;
 if p_age_band='18_plus' and (p_status<>'authorized' or p_guardian_token_hash is not null) then raise exception 'Adult authorization is invalid'; end if;
 if p_age_band in ('13_15','16_17') and (p_status<>'pending_guardian' or p_guardian_token_hash is null or length(p_guardian_token_hash)<>64) then raise exception 'Guardian consent is required'; end if;
 delete from private.pre_signup_authorizations where expires_at<now()-interval '7 days' and status in('expired','cancelled','authorized','pending_guardian');
 insert into private.pre_signup_authorizations(request_id,age_band,status,signup_token_hash,guardian_token_hash,expires_at)
 values(p_request_id,p_age_band,p_status,p_signup_token_hash,p_guardian_token_hash,p_expires_at);
end;
$$;
revoke all on function public._pre_signup_create(uuid,text,text,text,text,timestamptz) from public,anon,authenticated;
grant execute on function public._pre_signup_create(uuid,text,text,text,text,timestamptz) to service_role;
