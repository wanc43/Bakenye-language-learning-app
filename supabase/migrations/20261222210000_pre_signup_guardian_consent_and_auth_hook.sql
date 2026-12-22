
create table if not exists private.pre_signup_authorizations (
  request_id uuid primary key,
  age_band text not null check (age_band in ('13_15','16_17','18_plus')),
  status text not null check (status in ('pending_guardian','authorized','consumed','expired','cancelled')),
  signup_token_hash text not null unique,
  guardian_token_hash text unique,
  expires_at timestamptz not null,
  consented_at timestamptz,
  consent_version text,
  consumed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint pre_signup_consent_state check (
    (age_band = '18_plus' and status in ('authorized','consumed') and guardian_token_hash is null and consented_at is null and consent_version is null)
    or
    (age_band in ('13_15','16_17') and (
      (status = 'pending_guardian' and guardian_token_hash is not null and consented_at is null and consent_version is null)
      or (status in ('authorized','consumed') and guardian_token_hash is null and consented_at is not null and consent_version is not null)
      or status in ('expired','cancelled')
    ))
  )
);
alter table private.pre_signup_authorizations enable row level security;
revoke all on table private.pre_signup_authorizations from public, anon, authenticated;
grant all on table private.pre_signup_authorizations to service_role;

create or replace function public._pre_signup_create(p_request_id uuid,p_age_band text,p_status text,p_signup_token_hash text,p_guardian_token_hash text,p_expires_at timestamptz)
returns void language plpgsql security definer set search_path=''
as $$
begin
 if p_age_band not in ('13_15','16_17','18_plus') then raise exception 'Invalid age band'; end if;
 if p_status not in ('pending_guardian','authorized') then raise exception 'Invalid authorization state'; end if;
 if p_signup_token_hash is null or length(p_signup_token_hash)<>64 then raise exception 'Invalid signup authorization'; end if;
 if p_age_band='18_plus' and (p_status<>'authorized' or p_guardian_token_hash is not null) then raise exception 'Adult authorization is invalid'; end if;
 if p_age_band in ('13_15','16_17') and (p_status<>'pending_guardian' or p_guardian_token_hash is null or length(p_guardian_token_hash)<>64) then raise exception 'Guardian consent is required'; end if;
 insert into private.pre_signup_authorizations(request_id,age_band,status,signup_token_hash,guardian_token_hash,expires_at)
 values(p_request_id,p_age_band,p_status,p_signup_token_hash,p_guardian_token_hash,p_expires_at);
end;
$$;

create or replace function public._pre_signup_confirm(p_guardian_token_hash text,p_consent_version text)
returns boolean language plpgsql security definer set search_path=''
as $$
declare changed integer;
begin
 if p_consent_version is null or length(p_consent_version)>40 then return false; end if;
 update private.pre_signup_authorizations set status='authorized',guardian_token_hash=null,consented_at=now(),consent_version=p_consent_version,updated_at=now()
 where guardian_token_hash=p_guardian_token_hash and status='pending_guardian' and expires_at>now();
 get diagnostics changed=row_count;
 return changed=1;
end;
$$;

create or replace function public._pre_signup_status(p_request_id uuid,p_signup_token_hash text)
returns table(age_band text,status text,expires_at timestamptz)
language plpgsql security definer set search_path=''
as $$
begin
 update private.pre_signup_authorizations set status='expired',guardian_token_hash=null,updated_at=now()
 where request_id=p_request_id and signup_token_hash=p_signup_token_hash and status='pending_guardian' and expires_at<=now();
 return query select a.age_band,a.status,a.expires_at from private.pre_signup_authorizations a
 where a.request_id=p_request_id and a.signup_token_hash=p_signup_token_hash and a.status in ('pending_guardian','authorized') and a.expires_at>now();
end;
$$;

create or replace function public._pre_signup_cancel(p_request_id uuid,p_signup_token_hash text)
returns void language sql security definer set search_path=''
as $$
 update private.pre_signup_authorizations set status='cancelled',guardian_token_hash=null,updated_at=now()
 where request_id=p_request_id and signup_token_hash=p_signup_token_hash and status in ('pending_guardian','authorized');
$$;

create or replace function public.bakenye_before_user_created(event jsonb)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare signup_token text; valid_ticket boolean;
begin
 signup_token:=event->'user'->'user_metadata'->>'bakenye_signup_authorization';
 if signup_token is null or length(signup_token)<40 or length(signup_token)>50 then
  return jsonb_build_object('error',jsonb_build_object('http_code',403,'message','Complete Bakenye age assurance and any required guardian consent before creating an account.'));
 end if;
 select exists(select 1 from private.pre_signup_authorizations a
  where a.signup_token_hash=encode(extensions.digest(signup_token,'sha256'),'hex')
   and a.status='authorized' and a.expires_at>now()) into valid_ticket;
 if not valid_ticket then
  return jsonb_build_object('error',jsonb_build_object('http_code',403,'message','This registration authorization is invalid, expired or already used. Complete age assurance again.'));
 end if;
 return '{}'::jsonb;
end;
$$;

create or replace function private.consume_pre_signup_authorization()
returns trigger language plpgsql security definer set search_path=''
as $$
declare signup_token text; auth_row record; username_base text;
begin
 signup_token:=new.raw_user_meta_data->>'bakenye_signup_authorization';
 if signup_token is null then raise exception 'Bakenye registration authorization is required' using errcode='42501'; end if;
 update private.pre_signup_authorizations set status='consumed',consumed_at=now(),updated_at=now()
 where signup_token_hash=encode(extensions.digest(signup_token,'sha256'),'hex')
  and status='authorized' and expires_at>now()
 returning age_band,consented_at,consent_version into auth_row;
 if not found then raise exception 'Bakenye registration authorization is invalid, expired or already used' using errcode='42501'; end if;

 insert into private.age_assurance(user_id,age_band,status,dob_asserted_at,guardian_email,consent_token_hash,consent_expires_at,guardian_email_verified_at,consented_at,consent_version,updated_at)
 values(new.id,auth_row.age_band,'verified',now(),null,null,null,
  case when auth_row.age_band='18_plus' then null else auth_row.consented_at end,
  auth_row.consented_at,auth_row.consent_version,now());

 username_base:=lower(regexp_replace(split_part(coalesce(new.email,'member'),'@',1),'[^a-z0-9_]','','g'));
 username_base:=left(coalesce(nullif(username_base,''),'member'),18);
 insert into public.member_profiles(user_id,username,display_name,bio,location_label,interests,age_band,age_band_set_at,is_discoverable,show_online_status)
 values(new.id,username_base||'_'||left(replace(new.id::text,'-',''),6),
  coalesce(nullif(new.raw_user_meta_data->>'display_name',''),'Bakenye learner'),
  '','',array[]::text[],auth_row.age_band,now(),false,false)
 on conflict(user_id) do update set age_band=excluded.age_band,age_band_set_at=excluded.age_band_set_at,is_discoverable=false,show_online_status=false;

 update auth.users set raw_user_meta_data=coalesce(raw_user_meta_data,'{}'::jsonb)-'bakenye_signup_authorization' where id=new.id;
 return new;
end;
$$;

drop trigger if exists bakenye_consume_pre_signup_authorization on auth.users;
create trigger bakenye_consume_pre_signup_authorization after insert on auth.users
for each row execute function private.consume_pre_signup_authorization();

grant usage on schema public to supabase_auth_admin;
grant execute on function public.bakenye_before_user_created(jsonb) to supabase_auth_admin;
revoke execute on function public.bakenye_before_user_created(jsonb) from public,anon,authenticated;
revoke all on table private.pre_signup_authorizations from public,anon,authenticated;
comment on table private.pre_signup_authorizations is 'One-time pre-account age and guardian authorization tickets. Stores only age band and hashed one-time tokens; no child email or date of birth.';

revoke all on function public._pre_signup_create(uuid,text,text,text,text,timestamptz) from public,anon,authenticated;
revoke all on function public._pre_signup_confirm(text,text) from public,anon,authenticated;
revoke all on function public._pre_signup_status(uuid,text) from public,anon,authenticated;
revoke all on function public._pre_signup_cancel(uuid,text) from public,anon,authenticated;
grant execute on function public._pre_signup_create(uuid,text,text,text,text,timestamptz) to service_role;
grant execute on function public._pre_signup_confirm(text,text) to service_role;
grant execute on function public._pre_signup_status(uuid,text) to service_role;
grant execute on function public._pre_signup_cancel(uuid,text) to service_role;
revoke all on function private.consume_pre_signup_authorization() from public,anon,authenticated;
