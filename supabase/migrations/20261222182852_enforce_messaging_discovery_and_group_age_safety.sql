create or replace function private.validate_direct_message_request()
returns trigger language plpgsql security definer set search_path=''
as $$
declare sender_band text; recipient_band text; recipient_discoverable boolean;
begin
 if tg_op='INSERT' then
  if new.sender_id<>auth.uid() then raise exception 'Request sender must be the signed-in user' using errcode='42501'; end if;
  select age_band into sender_band from public.member_profiles where user_id=new.sender_id;
  select age_band,is_discoverable into recipient_band,recipient_discoverable
    from public.member_profiles where user_id=new.recipient_id;
  if sender_band not in ('13_15','16_17','18_plus') or recipient_band not in ('13_15','16_17','18_plus') then
   raise exception 'Both members must have an eligible community age group' using errcode='23514'; end if;
  if recipient_discoverable is distinct from true then
   raise exception 'This member is not accepting new message requests' using errcode='42501'; end if;
  if (sender_band='18_plus')<>(recipient_band='18_plus') then
   raise exception 'Messaging between adults and minors is not allowed' using errcode='23514'; end if;
  if not exists(select 1 from public.profiles p where p.id=new.sender_id and p.status='active')
     or not exists(select 1 from public.profiles p where p.id=new.recipient_id and p.status='active') then
   raise exception 'An account is not currently eligible for messaging' using errcode='42501'; end if;
  if exists(select 1 from public.user_blocks b where (b.blocker_id=new.sender_id and b.blocked_id=new.recipient_id) or (b.blocker_id=new.recipient_id and b.blocked_id=new.sender_id)) then
   raise exception 'This member cannot receive a message request' using errcode='42501'; end if;
  if (select count(*) from public.direct_message_requests r where r.sender_id=new.sender_id and r.created_at>now()-interval '24 hours')>=10 then
   raise exception 'Daily message request limit reached' using errcode='23514'; end if;
  if (select count(*) from public.direct_message_requests r where r.sender_id=new.sender_id and r.status='pending')>=5 then
   raise exception 'Resolve existing requests before sending more' using errcode='23514'; end if;
 else
  if new.sender_id<>old.sender_id or new.recipient_id<>old.recipient_id or new.intro_message<>old.intro_message then
   raise exception 'Request details cannot be edited' using errcode='42501'; end if;
  if new.status is distinct from old.status then
   if old.status<>'pending' then raise exception 'This request is no longer pending' using errcode='23514'; end if;
   if auth.uid()=old.recipient_id and new.status in ('accepted','declined') then
    if new.status='accepted' and exists(select 1 from public.user_blocks b where (b.blocker_id=old.sender_id and b.blocked_id=old.recipient_id) or (b.blocker_id=old.recipient_id and b.blocked_id=old.sender_id)) then
     raise exception 'This request cannot be accepted' using errcode='42501'; end if;
   elsif auth.uid()=old.sender_id and new.status='cancelled' then null;
   else raise exception 'Only the recipient can accept or decline; the sender can cancel' using errcode='42501'; end if;
   new.responded_at=now();
  end if;
 end if;
 return new;
end $$;

create or replace function private.guard_direct_message()
returns trigger language plpgsql security definer set search_path=''
as $$
declare a uuid; b uuid;
begin
 select user_one,user_two into a,b from public.direct_conversations where id=new.conversation_id;
 if new.sender_id<>auth.uid() or auth.uid() not in(a,b) then raise exception 'Not a conversation participant' using errcode='42501'; end if;
 if not exists(select 1 from public.profiles p where p.id=auth.uid() and p.status='active') then
  raise exception 'This account is not currently eligible to send messages' using errcode='42501'; end if;
 if exists(select 1 from public.user_blocks where (blocker_id=a and blocked_id=b) or (blocker_id=b and blocked_id=a)) then
  raise exception 'Messaging is unavailable for this conversation' using errcode='42501'; end if;
 if tg_op='UPDATE' then
  if new.body is distinct from old.body or new.sender_id is distinct from old.sender_id or new.conversation_id is distinct from old.conversation_id then
   raise exception 'Messages cannot be edited' using errcode='42501'; end if;
  if new.read_at is distinct from old.read_at and auth.uid()=old.sender_id then
   raise exception 'Only the recipient can mark a message as read' using errcode='42501'; end if;
 end if;
 return new;
end $$;

create or replace function private.guard_group_membership()
returns trigger language plpgsql security definer set search_path=''
as $$
declare target_band text; existing_band text;
begin
 if not (select private.is_admin()) then
  raise exception 'Only administrators can manage group membership' using errcode='42501';
 end if;
 if tg_op='DELETE' then return old; end if;
 select age_band into target_band from public.member_profiles where user_id=new.user_id;
 if target_band not in ('13_15','16_17','18_plus') then
  raise exception 'Only eligible members can join community groups' using errcode='23514';
 end if;
 select mp.age_band into existing_band
 from public.community_group_members gm
 join public.member_profiles mp on mp.user_id=gm.user_id
 where gm.group_id=new.group_id and gm.user_id<>new.user_id
 limit 1;
 if existing_band is not null and ((existing_band='18_plus')<>(target_band='18_plus')) then
  raise exception 'Youth and adult members must be in separate groups' using errcode='23514';
 end if;
 return new;
end $$;

drop policy if exists group_join_request_insert_self on public.community_group_join_requests;
create policy group_join_request_insert_self on public.community_group_join_requests for insert to authenticated
with check(user_id=auth.uid() and status='pending' and exists(
 select 1 from public.member_profiles mp where mp.user_id=auth.uid() and mp.age_band in('13_15','16_17','18_plus')
));
drop policy if exists group_messages_insert_members on public.community_group_messages;
create policy group_messages_insert_members on public.community_group_messages for insert to authenticated
with check(sender_id=auth.uid() and private.is_group_member(community_group_messages.group_id)
 and exists(select 1 from public.profiles p where p.id=auth.uid() and p.status='active'));
