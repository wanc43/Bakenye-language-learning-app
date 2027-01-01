create or replace function private.guard_direct_message()
returns trigger language plpgsql security definer set search_path=''
as $$
declare a uuid; b uuid;
begin
 select user_one,user_two into a,b from public.direct_conversations where id=new.conversation_id;
 if auth.uid() not in(a,b) then raise exception 'Not a conversation participant' using errcode='42501'; end if;
 if tg_op='INSERT' then
  if new.sender_id<>auth.uid() then raise exception 'Message sender must be the signed-in user' using errcode='42501'; end if;
  if not exists(select 1 from public.profiles p where p.id=auth.uid() and p.status='active') then raise exception 'This account is not currently eligible to send messages' using errcode='42501'; end if;
 else
  if new.body is distinct from old.body or new.sender_id is distinct from old.sender_id or new.conversation_id is distinct from old.conversation_id then raise exception 'Messages cannot be edited' using errcode='42501'; end if;
  if auth.uid()=old.sender_id then raise exception 'Only the recipient can mark a message as read' using errcode='42501'; end if;
 end if;
 if exists(select 1 from public.user_blocks where (blocker_id=a and blocked_id=b) or (blocker_id=b and blocked_id=a)) then raise exception 'Messaging is unavailable for this conversation' using errcode='42501'; end if;
 return new;
end $$;
