create table if not exists private.pre_signup_rate_limits(
 scope text not null check(scope in('ip','guardian_email')),
 fingerprint text not null,
 request_count integer not null default 0 check(request_count>=0),
 expires_at timestamptz not null,
 updated_at timestamptz not null default now(),
 primary key(scope,fingerprint)
);
alter table private.pre_signup_rate_limits enable row level security;
revoke all on table private.pre_signup_rate_limits from public,anon,authenticated;
grant all on table private.pre_signup_rate_limits to service_role;
create or replace function public._pre_signup_allow_request(p_ip_fingerprint text,p_email_fingerprint text)
returns boolean language plpgsql security definer set search_path=''
as $$
declare current_count integer;
begin
 delete from private.pre_signup_rate_limits where expires_at < now();
 if p_ip_fingerprint is not null then
  insert into private.pre_signup_rate_limits(scope,fingerprint,request_count,expires_at)
  values('ip',p_ip_fingerprint,1,now()+interval '1 hour')
  on conflict(scope,fingerprint) do update
   set request_count=case when private.pre_signup_rate_limits.expires_at<=now() then 1 else private.pre_signup_rate_limits.request_count+1 end,
       expires_at=now()+interval '1 hour',updated_at=now()
  returning request_count into current_count;
  if current_count>5 then return false; end if;
 end if;
 if p_email_fingerprint is not null then
  insert into private.pre_signup_rate_limits(scope,fingerprint,request_count,expires_at)
  values('guardian_email',p_email_fingerprint,1,now()+interval '1 hour')
  on conflict(scope,fingerprint) do update
   set request_count=case when private.pre_signup_rate_limits.expires_at<=now() then 1 else private.pre_signup_rate_limits.request_count+1 end,
       expires_at=now()+interval '1 hour',updated_at=now()
  returning request_count into current_count;
  if current_count>3 then return false; end if;
 end if;
 return true;
end;
$$;
revoke all on function public._pre_signup_allow_request(text,text) from public,anon,authenticated;
grant execute on function public._pre_signup_allow_request(text,text) to service_role;
