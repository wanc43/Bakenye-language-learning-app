-- Task 5: privacy-first social foundation for Bakenye community.
-- This migration intentionally runs before adult_attestation_cleanup_and_community_guard,
-- which creates member_profiles rows during new-user registration.

create table if not exists public.member_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  username text not null unique check (username ~ '^[a-z0-9_]{3,24}$'),
  display_name text not null check (char_length(btrim(display_name)) between 1 and 40),
  bio text not null default '' check (char_length(bio) <= 240),
  location_label text not null default '' check (char_length(location_label) <= 80),
  interests text[] not null default '{}',
  avatar_url text check (avatar_url is null or avatar_url ~ '^https://'),
  age_band text check (age_band is null or age_band = '18_plus'),
  age_band_set_at timestamptz,
  is_discoverable boolean not null default false,
  show_online_status boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.member_blocks (
  blocker_id uuid not null references auth.users(id) on delete cascade,
  blocked_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  constraint member_blocks_not_self check (blocker_id <> blocked_id)
);

create table if not exists public.direct_message_requests (
  id uuid primary key default gen_random_uuid(),
  sender_id uuid not null references auth.users(id) on delete cascade,
  recipient_id uuid not null references auth.users(id) on delete cascade,
  message text not null default '' check (char_length(message) <= 500),
  status text not null default 'pending' check (status in ('pending','accepted','declined','cancelled')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint dm_request_not_self check (sender_id <> recipient_id),
  constraint dm_request_unique_pair unique (sender_id, recipient_id)
);

create table if not exists public.direct_conversations (
  id uuid primary key default gen_random_uuid(),
  user_one uuid not null references auth.users(id) on delete cascade,
  user_two uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  last_message_at timestamptz not null default now(),
  constraint direct_conversations_ordered_pair check (user_one < user_two),
  constraint direct_conversations_unique_pair unique (user_one, user_two)
);

create table if not exists public.direct_messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.direct_conversations(id) on delete cascade,
  sender_id uuid not null references auth.users(id) on delete cascade,
  body text not null check (char_length(btrim(body)) between 1 and 2000),
  created_at timestamptz not null default now(),
  read_at timestamptz
);

create table if not exists public.community_groups (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(btrim(name)) between 3 and 80),
  description text not null default '' check (char_length(description) <= 500),
  visibility text not null default 'public' check (visibility in ('public','private')),
  created_by uuid not null references auth.users(id) on delete cascade,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.community_group_members (
  group_id uuid not null references public.community_groups(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null default 'member' check (role in ('owner','moderator','member')),
  status text not null default 'active' check (status in ('pending','active','left','removed')),
  joined_at timestamptz not null default now(),
  primary key (group_id, user_id)
);

create table if not exists public.community_group_messages (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null references public.community_groups(id) on delete cascade,
  sender_id uuid not null references auth.users(id) on delete cascade,
  body text not null check (char_length(btrim(body)) between 1 and 2000),
  created_at timestamptz not null default now()
);

create table if not exists public.member_statuses (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  body text not null check (char_length(btrim(body)) between 1 and 500),
  expires_at timestamptz not null default (now() + interval '24 hours'),
  created_at timestamptz not null default now(),
  constraint member_status_expiry_window check (
    expires_at > created_at and expires_at <= created_at + interval '24 hours'
  )
);

create index if not exists member_profiles_discovery_idx
  on public.member_profiles (display_name) where is_discoverable;
create index if not exists direct_messages_conversation_idx
  on public.direct_messages (conversation_id, created_at desc);
create index if not exists dm_requests_recipient_idx
  on public.direct_message_requests (recipient_id, status, created_at desc);
create index if not exists group_members_user_idx
  on public.community_group_members (user_id, status);
create index if not exists group_messages_feed_idx
  on public.community_group_messages (group_id, created_at desc);
create index if not exists member_statuses_expiry_idx
  on public.member_statuses (expires_at desc);

create or replace function private.is_member_blocked(p_one uuid, p_two uuid)
returns boolean language sql stable security definer set search_path = ''
as $
  select exists (
    select 1 from public.member_blocks b
    where (b.blocker_id = p_one and b.blocked_id = p_two)
       or (b.blocker_id = p_two and b.blocked_id = p_one)
  );
$;
create or replace function private.is_group_member(p_group_id uuid, p_user_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $
  select exists (select 1 from public.community_group_members m
    where m.group_id = p_group_id and m.user_id = p_user_id and m.status = 'active');
$;
create or replace function private.is_group_owner(p_group_id uuid, p_user_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $
  select exists (select 1 from public.community_groups g
    where g.id = p_group_id and g.created_by = p_user_id);
$;
revoke all on function private.is_member_blocked(uuid, uuid) from public;
revoke all on function private.is_group_member(uuid, uuid) from public;
revoke all on function private.is_group_owner(uuid, uuid) from public;
grant execute on function private.is_member_blocked(uuid, uuid) to authenticated;
grant execute on function private.is_group_member(uuid, uuid) to authenticated;
grant execute on function private.is_group_owner(uuid, uuid) to authenticated;

alter table public.member_profiles enable row level security;
alter table public.member_blocks enable row level security;
alter table public.direct_message_requests enable row level security;
alter table public.direct_conversations enable row level security;
alter table public.direct_messages enable row level security;
alter table public.community_groups enable row level security;
alter table public.community_group_members enable row level security;
alter table public.community_group_messages enable row level security;
alter table public.member_statuses enable row level security;

grant select, insert, update on public.member_profiles to authenticated;
grant select, insert, delete on public.member_blocks to authenticated;
grant select, insert, update on public.direct_message_requests to authenticated;
grant select, insert on public.direct_conversations to authenticated;
grant select, insert on public.direct_messages to authenticated;
grant select, insert, update on public.community_groups to authenticated;
grant select, insert, update, delete on public.community_group_members to authenticated;
grant select, insert on public.community_group_messages to authenticated;
grant select, insert, delete on public.member_statuses to authenticated;

create policy member_profiles_read_self_or_discoverable
  on public.member_profiles for select to authenticated
  using (
    user_id = (select auth.uid())
    or (is_discoverable and not (select private.is_member_blocked(user_id, (select auth.uid()))))
    or (select private.is_admin())
  );
create policy member_profiles_insert_own
  on public.member_profiles for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy member_profiles_update_own
  on public.member_profiles for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

create policy member_blocks_read_own
  on public.member_blocks for select to authenticated
  using (blocker_id = (select auth.uid()));
create policy member_blocks_insert_own
  on public.member_blocks for insert to authenticated
  with check (blocker_id = (select auth.uid()));
create policy member_blocks_delete_own
  on public.member_blocks for delete to authenticated
  using (blocker_id = (select auth.uid()));

create policy dm_requests_read_participants
  on public.direct_message_requests for select to authenticated
  using (sender_id = (select auth.uid()) or recipient_id = (select auth.uid()));
create policy dm_requests_insert_sender
  on public.direct_message_requests for insert to authenticated
  with check (
    sender_id = (select auth.uid())
    and exists (select 1 from public.member_profiles p where p.user_id = recipient_id and p.is_discoverable)
    and not (select private.is_member_blocked(sender_id, recipient_id))
  );
create policy dm_requests_update_recipient_or_sender
  on public.direct_message_requests for update to authenticated
  using (sender_id = (select auth.uid()) or recipient_id = (select auth.uid()))
  with check (
    (sender_id = (select auth.uid()) and status in ('cancelled','pending'))
    or (recipient_id = (select auth.uid()) and status in ('accepted','declined'))
  );

create policy conversations_read_participants
  on public.direct_conversations for select to authenticated
  using (user_one = (select auth.uid()) or user_two = (select auth.uid()));
create policy conversations_insert_request_accepted
  on public.direct_conversations for insert to authenticated
  with check (
    (user_one = (select auth.uid()) or user_two = (select auth.uid()))
    and exists (
      select 1 from public.direct_message_requests r
      where r.status = 'accepted'
        and ((r.sender_id = user_one and r.recipient_id = user_two)
          or (r.sender_id = user_two and r.recipient_id = user_one))
    )
    and not exists (select 1 from public.member_blocks b
      where (b.blocker_id = user_one and b.blocked_id = user_two)
         or (b.blocker_id = user_two and b.blocked_id = user_one))
  );

create policy direct_messages_read_participants
  on public.direct_messages for select to authenticated
  using (exists (select 1 from public.direct_conversations c
    where c.id = conversation_id and (c.user_one = (select auth.uid()) or c.user_two = (select auth.uid()))));
create policy direct_messages_insert_participant
  on public.direct_messages for insert to authenticated
  with check (
    sender_id = (select auth.uid())
    and exists (select 1 from public.direct_conversations c
      where c.id = conversation_id
        and (c.user_one = sender_id or c.user_two = sender_id)
        and not (select private.is_member_blocked(c.user_one, c.user_two)))
  );
create policy groups_read_active_public_or_member
  on public.community_groups for select to authenticated
  using (is_active and (visibility = 'public' or (select private.is_group_member(id, (select auth.uid())))));
create policy groups_insert_own
  on public.community_groups for insert to authenticated
  with check (created_by = (select auth.uid()) and (select private.is_age_assured((select auth.uid()))));
create policy groups_update_owner
  on public.community_groups for update to authenticated
  using (created_by = (select auth.uid()))
  with check (created_by = (select auth.uid()));

create policy group_members_read_visible
  on public.community_group_members for select to authenticated
  using (user_id = (select auth.uid()) or exists (
    select 1 from public.community_groups g
    where g.id = group_id and g.visibility = 'public' and g.is_active
  ));
create policy group_members_insert_self
  on public.community_group_members for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and status in ('active','pending')
    and exists (select 1 from public.community_groups g
      where g.id = group_id and g.is_active and (g.visibility = 'public' or status = 'pending'))
  );
create policy group_members_update_self_or_owner
  on public.community_group_members for update to authenticated
  using (user_id = (select auth.uid()) or (select private.is_group_owner(group_id, (select auth.uid()))))
  with check ((user_id = (select auth.uid()) and role = 'member' and status = 'left') or (select private.is_group_owner(group_id, (select auth.uid()))));
create policy group_members_delete_self_or_owner
  on public.community_group_members for delete to authenticated
  using (user_id = (select auth.uid()) or (select private.is_group_owner(group_id, (select auth.uid()))));

create policy group_messages_read_members
  on public.community_group_messages for select to authenticated
  using ((select private.is_group_member(group_id, (select auth.uid()))));
create policy group_messages_insert_members
  on public.community_group_messages for insert to authenticated
  with check (sender_id = (select auth.uid()) and exists (
    select 1 from public.community_group_members m
    where m.group_id = group_id and m.user_id = sender_id and m.status = 'active'
  ));

create policy member_statuses_read_discoverable
  on public.member_statuses for select to authenticated
  using (
    user_id = (select auth.uid())
    or (expires_at > now() and exists (select 1 from public.member_profiles p
      where p.user_id = user_id and p.is_discoverable)
      and not (select private.is_member_blocked(user_id, (select auth.uid()))))
  );
create policy member_statuses_insert_own
  on public.member_statuses for insert to authenticated
  with check (user_id = (select auth.uid()) and expires_at > now()
    and expires_at <= now() + interval '24 hours');
create policy member_statuses_delete_own
  on public.member_statuses for delete to authenticated
  using (user_id = (select auth.uid()));

