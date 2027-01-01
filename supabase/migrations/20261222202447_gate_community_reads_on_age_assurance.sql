-- Hide pre-existing community data until every account has completed age assurance.
create or replace function private.is_group_member(p_group_id uuid)
returns boolean language sql stable security definer set search_path=''
as $$
 select private.is_age_assured(auth.uid()) and exists(
   select 1 from public.community_group_members m
   where m.group_id=p_group_id and m.user_id=auth.uid()
 );
$$;

drop policy if exists direct_conversations_read_participants on public.direct_conversations;
create policy direct_conversations_read_participants on public.direct_conversations
for select to authenticated
using (
  auth.uid() in (user_one,user_two)
  and private.is_age_assured(auth.uid())
  and private.is_age_assured(case when auth.uid()=user_one then user_two else user_one end)
  and not exists (
    select 1 from public.user_blocks b
    where (b.blocker_id=user_one and b.blocked_id=user_two)
       or (b.blocker_id=user_two and b.blocked_id=user_one)
  )
);

drop policy if exists direct_messages_read_participants on public.direct_messages;
create policy direct_messages_read_participants on public.direct_messages
for select to authenticated
using (
  private.is_age_assured(auth.uid())
  and exists (
    select 1 from public.direct_conversations c
    where c.id=direct_messages.conversation_id
      and auth.uid() in(c.user_one,c.user_two)
      and private.is_age_assured(case when auth.uid()=c.user_one then c.user_two else c.user_one end)
      and not exists (
        select 1 from public.user_blocks b
        where (b.blocker_id=c.user_one and b.blocked_id=c.user_two)
           or (b.blocker_id=c.user_two and b.blocked_id=c.user_one)
      )
  )
);

drop policy if exists dm_requests_read_participants on public.direct_message_requests;
create policy dm_requests_read_participants on public.direct_message_requests
for select to authenticated
using (
  auth.uid() in(sender_id,recipient_id)
  and private.is_age_assured(auth.uid())
  and private.is_age_assured(case when auth.uid()=sender_id then recipient_id else sender_id end)
);

drop policy if exists dm_requests_update_participants on public.direct_message_requests;
create policy dm_requests_update_participants on public.direct_message_requests
for update to authenticated
using (
  auth.uid() in(sender_id,recipient_id)
  and private.is_age_assured(auth.uid())
  and private.is_age_assured(case when auth.uid()=sender_id then recipient_id else sender_id end)
)
with check (
  auth.uid() in(sender_id,recipient_id)
  and private.is_age_assured(auth.uid())
  and private.is_age_assured(case when auth.uid()=sender_id then recipient_id else sender_id end)
);

drop policy if exists member_profiles_update_self on public.member_profiles;
create policy member_profiles_update_self on public.member_profiles
for update to authenticated
using(user_id=(select auth.uid()))
with check(user_id=(select auth.uid()) and private.is_age_assured(user_id)
  and ((is_discoverable=false) or age_band in('13_15','16_17','18_plus')));

drop policy if exists member_profiles_read_self_or_discoverable on public.member_profiles;
create policy member_profiles_read_self_or_discoverable on public.member_profiles
for select to authenticated
using (
  user_id=auth.uid()
  or (
    private.is_age_assured(auth.uid())
    and private.is_age_assured(member_profiles.user_id)
    and is_discoverable=true
    and age_band in('13_15','16_17','18_plus')
    and age_band=(select private.current_member_age_band())
  )
  or (
    private.is_age_assured(auth.uid())
    and private.is_age_assured(member_profiles.user_id)
    and exists (
      select 1 from public.direct_conversations c
      where auth.uid() in(c.user_one,c.user_two)
        and member_profiles.user_id in(c.user_one,c.user_two)
    )
  )
);
