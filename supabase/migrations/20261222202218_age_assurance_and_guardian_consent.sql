-- Age assurance and guardian consent for Bakenye accounts.
-- The exact date of birth is evaluated in the Edge Function and is NOT stored.
create schema if not exists private;

create table if not exists private.age_assurance (
  user_id uuid primary key references auth.users(id) on delete cascade,
  age_band text not null check (age_band in ('13_15','16_17','18_plus')),
  status text not null check (status in ('pending_guardian','verified','blocked')),
  dob_asserted_at timestamptz not null default now(),
  guardian_email text,
  consent_token_hash text,
  consent_expires_at timestamptz,
  guardian_email_verified_at timestamptz,
  consented_at timestamptz,
  consent_version text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint age_assurance_guardian_state check (
    (age_band = '18_plus' and status = 'verified' and guardian_email is null
      and consent_token_hash is null and consented_at is null)
    or
    (age_band in ('13_15','16_17') and (
      (status = 'pending_guardian' and guardian_email is not null
        and consent_token_hash is not null and consent_expires_at is not null
        and consented_at is null)
      or
      (status = 'verified' and guardian_email is null
        and consent_token_hash is null and consent_expires_at is null
        and guardian_email_verified_at is not null and consented_at is not null
        and consent_version is not null)
    ))
  )
);

alter table private.age_assurance enable row level security;
revoke all on table private.age_assurance from public, anon, authenticated;
grant all on table private.age_assurance to service_role;

create or replace function private.is_age_assured(p_user_id uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $$
  select exists (
    select 1 from private.age_assurance aa
    where aa.user_id = p_user_id and aa.status = 'verified'
  );
$$;

create or replace function private.current_member_age_band()
returns text
language sql stable security definer
set search_path = ''
as $$
  select mp.age_band
  from public.member_profiles mp
  where mp.user_id = auth.uid()
    and private.is_age_assured(mp.user_id)
  limit 1;
$$;

create or replace function private.enforce_age_assurance_for_community()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
declare
  row_data jsonb := to_jsonb(new);
  participant_id uuid;
  conversation_row record;
begin
  if tg_table_name = 'direct_conversations' then
    if not private.is_age_assured((row_data->>'user_one')::uuid)
       or not private.is_age_assured((row_data->>'user_two')::uuid) then
      raise exception 'Age assurance and any required guardian consent must be complete before community messaging.' using errcode='42501';
    end if;
  elsif tg_table_name = 'direct_messages' then
    select user_one, user_two into conversation_row
    from public.direct_conversations
    where id = (row_data->>'conversation_id')::uuid;
    if conversation_row.user_one is null
       or not private.is_age_assured(conversation_row.user_one)
       or not private.is_age_assured(conversation_row.user_two) then
      raise exception 'Age assurance and any required guardian consent must be complete before community messaging.' using errcode='42501';
    end if;
  else
    participant_id := coalesce(
      nullif(row_data->>'user_id','')::uuid,
      nullif(row_data->>'sender_id','')::uuid
    );
    if participant_id is not null and not private.is_age_assured(participant_id) then
      raise exception 'Age assurance and any required guardian consent must be complete before community participation.' using errcode='42501';
    end if;
    if tg_table_name = 'direct_message_requests'
       and not private.is_age_assured((row_data->>'recipient_id')::uuid) then
      raise exception 'The recipient has not completed age assurance.' using errcode='42501';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists age_assurance_direct_message_requests on public.direct_message_requests;
create trigger age_assurance_direct_message_requests
before insert or update on public.direct_message_requests
for each row execute function private.enforce_age_assurance_for_community();

drop trigger if exists age_assurance_direct_conversations on public.direct_conversations;
create trigger age_assurance_direct_conversations
before insert on public.direct_conversations
for each row execute function private.enforce_age_assurance_for_community();

drop trigger if exists age_assurance_direct_messages on public.direct_messages;
create trigger age_assurance_direct_messages
before insert on public.direct_messages
for each row execute function private.enforce_age_assurance_for_community();

drop trigger if exists age_assurance_group_join_requests on public.community_group_join_requests;
create trigger age_assurance_group_join_requests
before insert or update on public.community_group_join_requests
for each row execute function private.enforce_age_assurance_for_community();

drop trigger if exists age_assurance_group_members on public.community_group_members;
create trigger age_assurance_group_members
before insert or update on public.community_group_members
for each row execute function private.enforce_age_assurance_for_community();

drop trigger if exists age_assurance_group_messages on public.community_group_messages;
create trigger age_assurance_group_messages
before insert or update on public.community_group_messages
for each row execute function private.enforce_age_assurance_for_community();

drop policy if exists group_join_request_insert_self on public.community_group_join_requests;
create policy group_join_request_insert_self on public.community_group_join_requests
for insert to authenticated
with check (
  user_id = auth.uid()
  and status = 'pending'
  and private.is_age_assured(auth.uid())
  and exists (
    select 1 from public.member_profiles mp
    where mp.user_id = auth.uid()
      and mp.age_band in ('13_15','16_17','18_plus')
  )
);

-- Age band and its timestamp are written only by the trusted age-assurance service.
revoke update (age_band, age_band_set_at) on public.member_profiles from authenticated;

comment on table private.age_assurance is
'Private age assurance and guardian-consent state. Exact DOB is intentionally not retained; guardian contact and one-time token are erased after consent.';
