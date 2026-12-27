drop index if exists public.member_profiles_online_status_idx;
alter table public.member_profiles drop column if exists last_seen_at;

create table if not exists public.member_presence (
  user_id uuid primary key references public.member_profiles(user_id) on delete cascade,
  last_seen_at timestamptz not null default now()
);

alter table public.member_presence enable row level security;
grant select, insert, update on public.member_presence to authenticated;

drop policy if exists member_presence_read_self_or_visible_opt_in on public.member_presence;
create policy member_presence_read_self_or_visible_opt_in
on public.member_presence for select
to authenticated
using (
  user_id = (select auth.uid())
  or exists (
    select 1
    from public.member_profiles mp
    where mp.user_id = member_presence.user_id
      and mp.is_discoverable = true
      and mp.show_online_status = true
  )
);

drop policy if exists member_presence_insert_self on public.member_presence;
create policy member_presence_insert_self
on public.member_presence for insert
to authenticated
with check (user_id = (select auth.uid()));

drop policy if exists member_presence_update_self on public.member_presence;
create policy member_presence_update_self
on public.member_presence for update
to authenticated
using (user_id = (select auth.uid()))
with check (user_id = (select auth.uid()));

create index if not exists member_presence_last_seen_idx
  on public.member_presence (last_seen_at desc);
