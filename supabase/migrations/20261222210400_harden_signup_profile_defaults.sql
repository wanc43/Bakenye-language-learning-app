create or replace function private.consume_pre_signup_authorization()
returns trigger language plpgsql security definer set search_path=''
as $$
declare signup_token text; auth_row record; username_base text; profile_name text;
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
 username_base:=left(coalesce(nullif(username_base,''),'member'),15);
 profile_name:=coalesce(nullif(left(btrim(new.raw_user_meta_data->>'display_name'),40),''),'Bakenye learner');
 insert into public.member_profiles(user_id,username,display_name,bio,location_label,interests,is_discoverable,show_online_status)
 values(new.id,username_base||'_'||left(replace(new.id::text,'-',''),8),
  profile_name,'','',array[]::text[],false,false)
 on conflict(user_id) do nothing;
 update public.member_profiles set age_band=auth_row.age_band,is_discoverable=false,show_online_status=false where user_id=new.id;
 update auth.users set raw_user_meta_data=coalesce(raw_user_meta_data,'{}'::jsonb)-'bakenye_signup_authorization' where id=new.id;
 return new;
end;
$$;
revoke all on function private.consume_pre_signup_authorization() from public,anon,authenticated;
