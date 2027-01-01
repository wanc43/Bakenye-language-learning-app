create table if not exists public.user_blocks (
  blocker_id uuid not null references auth.users(id) on delete cascade,
  blocked_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  constraint user_blocks_not_self check (blocker_id <> blocked_id)
);
create table if not exists public.direct_message_requests (
  id uuid primary key default gen_random_uuid(),
  sender_id uuid not null references auth.users(id) on delete cascade,
  recipient_id uuid not null references auth.users(id) on delete cascade,
  intro_message text not null check (char_length(trim(intro_message)) between 1 and 500),
  status text not null default 'pending' check (status in ('pending','accepted','declined','cancelled')),
  created_at timestamptz not null default now(),
  responded_at timestamptz,
  constraint dm_request_not_self check(sender_id <> recipient_id)
);
create unique index if not exists dm_one_pending_request_per_pair
  on public.direct_message_requests(sender_id,recipient_id) where status='pending';
create index if not exists dm_requests_recipient_pending on public.direct_message_requests(recipient_id,created_at desc) where status='pending';

create table if not exists public.direct_conversations (
  id uuid primary key default gen_random_uuid(),
  user_one uuid not null references auth.users(id) on delete cascade,
  user_two uuid not null references auth.users(id) on delete cascade,
  created_from_request uuid not null unique references public.direct_message_requests(id) on delete restrict,
  created_at timestamptz not null default now(),
  constraint direct_conversation_sorted_pair check(user_one < user_two),
  unique(user_one,user_two)
);
create table if not exists public.direct_messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.direct_conversations(id) on delete cascade,
  sender_id uuid not null references auth.users(id) on delete cascade,
  body text not null check(char_length(trim(body)) between 1 and 4000),
  created_at timestamptz not null default now(),
  read_at timestamptz
);
create index if not exists direct_messages_conversation_created on public.direct_messages(conversation_id,created_at desc);

create table if not exists public.user_safety_reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references auth.users(id) on delete cascade,
  reported_user_id uuid references auth.users(id) on delete set null,
  message_id uuid references public.direct_messages(id) on delete set null,
  reason text not null check(reason in ('harassment','bullying','hate','sexual_content','spam','scam','self_harm','privacy','underage_safety','other')),
  details text not null default '' check(char_length(details)<=2000),
  status text not null default 'open' check(status in ('open','under_review','resolved','dismissed')),
  reviewed_by uuid references auth.users(id) on delete set null,
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  constraint safety_report_target check(reported_user_id is not null or message_id is not null),
  constraint safety_report_not_self check(reported_user_id is null or reported_user_id <> reporter_id)
);

create table if not exists public.community_groups (
  id uuid primary key default gen_random_uuid(),
  name text not null check(char_length(trim(name)) between 3 and 80),
  description text not null default '' check(char_length(description)<=1000),
  image_path text,
  visibility text not null default 'private' check(visibility in ('private','listed')),
  is_active boolean not null default true,
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table if not exists public.community_group_members (
  group_id uuid not null references public.community_groups(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  member_role text not null default 'member' check(member_role in ('member','moderator','manager')),
  added_by uuid not null references auth.users(id),
  joined_at timestamptz not null default now(),
  primary key(group_id,user_id)
);
create table if not exists public.community_group_join_requests (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null references public.community_groups(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  message text not null default '' check(char_length(message)<=500),
  status text not null default 'pending' check(status in ('pending','approved','declined','cancelled')),
  created_at timestamptz not null default now(),
  reviewed_by uuid references auth.users(id),
  reviewed_at timestamptz,
  unique(group_id,user_id)
);
create table if not exists public.community_group_messages (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null references public.community_groups(id) on delete cascade,
  sender_id uuid not null references auth.users(id) on delete cascade,
  body text not null check(char_length(trim(body)) between 1 and 4000),
  created_at timestamptz not null default now()
);
create index if not exists group_messages_created on public.community_group_messages(group_id,created_at desc);

create or replace function private.validate_direct_message_request()
returns trigger language plpgsql security definer set search_path=''
as $$
declare sender_band text; recipient_band text;
begin
  if tg_op='INSERT' then
    if new.sender_id <> auth.uid() then raise exception 'Request sender must be the signed-in user' using errcode='42501'; end if;
    select age_band into sender_band from public.member_profiles where user_id=new.sender_id;
    select age_band into recipient_band from public.member_profiles where user_id=new.recipient_id;
    if sender_band not in ('13_15','16_17','18_plus') or recipient_band not in ('13_15','16_17','18_plus') then
      raise exception 'Both members must have an eligible community age group' using errcode='23514';
    end if;
    if (sender_band='18_plus') <> (recipient_band='18_plus') then
      raise exception 'Messaging between adults and minors is not allowed' using errcode='23514';
    end if;
    if exists(select 1 from public.user_blocks b where (b.blocker_id=new.sender_id and b.blocked_id=new.recipient_id) or (b.blocker_id=new.recipient_id and b.blocked_id=new.sender_id)) then
      raise exception 'This member cannot receive a message request' using errcode='42501';
    end if;
    if (select count(*) from public.direct_message_requests r where r.sender_id=new.sender_id and r.created_at > now()-interval '24 hours') >= 10 then
      raise exception 'Daily message request limit reached' using errcode='23514';
    end if;
    if (select count(*) from public.direct_message_requests r where r.sender_id=new.sender_id and r.status='pending') >= 5 then
      raise exception 'Resolve existing requests before sending more' using errcode='23514';
    end if;
  else
    if new.sender_id <> old.sender_id or new.recipient_id <> old.recipient_id or new.intro_message <> old.intro_message then
      raise exception 'Request details cannot be edited' using errcode='42501';
    end if;
    if new.status is distinct from old.status then
      if old.status <> 'pending' then raise exception 'This request is no longer pending' using errcode='23514'; end if;
      if auth.uid()=old.recipient_id and new.status in ('accepted','declined') then
        if new.status='accepted' and exists(select 1 from public.user_blocks b where (b.blocker_id=old.sender_id and b.blocked_id=old.recipient_id) or (b.blocker_id=old.recipient_id and b.blocked_id=old.sender_id)) then
          raise exception 'This request cannot be accepted' using errcode='42501';
        end if;
      elsif auth.uid()=old.sender_id and new.status='cancelled' then
        null;
      else
        raise exception 'Only the recipient can accept or decline; the sender can cancel' using errcode='42501';
      end if;
      new.responded_at=now();
    end if;
  end if;
  return new;
end $$;
create trigger direct_message_request_guard before insert or update on public.direct_message_requests
for each row execute function private.validate_direct_message_request();

create or replace function private.create_conversation_after_accept()
returns trigger language plpgsql security definer set search_path=''
as $$
begin
 if old.status='pending' and new.status='accepted' then
   insert into public.direct_conversations(user_one,user_two,created_from_request)
   values (least(new.sender_id,new.recipient_id),greatest(new.sender_id,new.recipient_id),new.id)
   on conflict(user_one,user_two) do nothing;
 end if;
 return new;
end $$;
create trigger direct_message_request_accept after update of status on public.direct_message_requests
for each row execute function private.create_conversation_after_accept();

create or replace function private.guard_direct_message()
returns trigger language plpgsql security definer set search_path=''
as $$
declare a uuid; b uuid;
begin
 select user_one,user_two into a,b from public.direct_conversations where id=new.conversation_id;
 if new.sender_id<>auth.uid() or auth.uid() not in (a,b) then raise exception 'Not a conversation participant' using errcode='42501'; end if;
 if exists(select 1 from public.user_blocks where (blocker_id=a and blocked_id=b) or (blocker_id=b and blocked_id=a)) then raise exception 'Messaging is unavailable for this conversation' using errcode='42501'; end if;
 if tg_op='UPDATE' then
   if new.body is distinct from old.body or new.sender_id is distinct from old.sender_id or new.conversation_id is distinct from old.conversation_id then
     raise exception 'Messages cannot be edited' using errcode='42501';
   end if;
   if new.read_at is distinct from old.read_at and auth.uid()=old.sender_id then
     raise exception 'Only the recipient can mark a message as read' using errcode='42501';
   end if;
 end if;
 return new;
end $$;
create trigger direct_message_guard before insert or update on public.direct_messages
for each row execute function private.guard_direct_message();

alter table public.user_blocks enable row level security;
alter table public.direct_message_requests enable row level security;
alter table public.direct_conversations enable row level security;
alter table public.direct_messages enable row level security;
alter table public.user_safety_reports enable row level security;
alter table public.community_groups enable row level security;
alter table public.community_group_members enable row level security;
alter table public.community_group_join_requests enable row level security;
alter table public.community_group_messages enable row level security;

create policy blocks_read_involved on public.user_blocks for select to authenticated using(blocker_id=auth.uid() or blocked_id=auth.uid());
create policy blocks_insert_self on public.user_blocks for insert to authenticated with check(blocker_id=auth.uid());
create policy blocks_delete_self on public.user_blocks for delete to authenticated using(blocker_id=auth.uid());

create policy dm_requests_read_participants on public.direct_message_requests for select to authenticated using(sender_id=auth.uid() or recipient_id=auth.uid());
create policy dm_requests_insert_sender on public.direct_message_requests for insert to authenticated with check(sender_id=auth.uid());
create policy dm_requests_update_participants on public.direct_message_requests for update to authenticated using(sender_id=auth.uid() or recipient_id=auth.uid()) with check(sender_id=auth.uid() or recipient_id=auth.uid());

create policy direct_conversations_read_participants on public.direct_conversations for select to authenticated using(auth.uid() in (user_one,user_two));
create policy direct_messages_read_participants on public.direct_messages for select to authenticated using(exists(select 1 from public.direct_conversations c where c.id=conversation_id and auth.uid() in (c.user_one,c.user_two)) and not exists(select 1 from public.user_blocks b where (b.blocker_id=(select c.user_one from public.direct_conversations c where c.id=conversation_id) and b.blocked_id=(select c.user_two from public.direct_conversations c where c.id=conversation_id)) or (b.blocker_id=(select c.user_two from public.direct_conversations c where c.id=conversation_id) and b.blocked_id=(select c.user_one from public.direct_conversations c where c.id=conversation_id))));
create policy direct_messages_insert_sender on public.direct_messages for insert to authenticated with check(sender_id=auth.uid() and exists(select 1 from public.direct_conversations c where c.id=conversation_id and auth.uid() in (c.user_one,c.user_two)));
create policy direct_messages_update_recipient_read on public.direct_messages for update to authenticated using(sender_id<>auth.uid() and exists(select 1 from public.direct_conversations c where c.id=conversation_id and auth.uid() in (c.user_one,c.user_two))) with check(sender_id<>auth.uid());

create policy safety_reports_insert_self on public.user_safety_reports for insert to authenticated with check(reporter_id=auth.uid());
create policy safety_reports_read_reporter_or_admin on public.user_safety_reports for select to authenticated using(reporter_id=auth.uid() or (select private.is_admin()));
create policy safety_reports_admin_update on public.user_safety_reports for update to authenticated using((select private.is_admin())) with check((select private.is_admin()));

create policy groups_read_listed_or_member on public.community_groups for select to authenticated using((is_active and visibility='listed') or exists(select 1 from public.community_group_members m where m.group_id=id and m.user_id=auth.uid()) or (select private.is_admin()));
create policy groups_admin_manage on public.community_groups for all to authenticated using((select private.is_admin())) with check((select private.is_admin()));
create policy group_members_read_members on public.community_group_members for select to authenticated using(exists(select 1 from public.community_group_members mine where mine.group_id=group_id and mine.user_id=auth.uid()) or (select private.is_admin()));
create policy group_members_admin_manage on public.community_group_members for all to authenticated using((select private.is_admin())) with check((select private.is_admin()));
create policy group_join_request_read on public.community_group_join_requests for select to authenticated using(user_id=auth.uid() or (select private.is_admin()));
create policy group_join_request_insert_self on public.community_group_join_requests for insert to authenticated with check(user_id=auth.uid() and status='pending');
create policy group_join_request_admin_update on public.community_group_join_requests for update to authenticated using((select private.is_admin())) with check((select private.is_admin()));
create policy group_messages_read_members on public.community_group_messages for select to authenticated using(exists(select 1 from public.community_group_members m where m.group_id=group_id and m.user_id=auth.uid()));
create policy group_messages_insert_members on public.community_group_messages for insert to authenticated with check(sender_id=auth.uid() and exists(select 1 from public.community_group_members m where m.group_id=group_id and m.user_id=auth.uid()));

grant select,insert,update,delete on public.user_blocks to authenticated;
grant select,insert,update on public.direct_message_requests to authenticated;
grant select on public.direct_conversations to authenticated;
grant select,insert,update on public.direct_messages to authenticated;
grant select,insert,update on public.user_safety_reports to authenticated;
grant select,insert,update,delete on public.community_groups to authenticated;
grant select,insert,update,delete on public.community_group_members to authenticated;
grant select,insert,update on public.community_group_join_requests to authenticated;
grant select,insert on public.community_group_messages to authenticated;

alter publication supabase_realtime add table public.direct_message_requests;
alter publication supabase_realtime add table public.direct_messages;
alter publication supabase_realtime add table public.community_group_messages;
alter publication supabase_realtime add table public.community_groups;

revoke all on function private.validate_direct_message_request() from public,anon,authenticated;
revoke all on function private.create_conversation_after_accept() from public,anon,authenticated;
revoke all on function private.guard_direct_message() from public,anon,authenticated;
