create or replace function private.guard_direct_message()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  a uuid;
  b uuid;
begin
  select user_one, user_two
    into a, b
    from public.direct_conversations
   where id = new.conversation_id;

  if auth.uid() not in (a, b) then
    raise exception 'Not a conversation participant' using errcode = '42501';
  end if;

  if tg_op = 'INSERT' then
    if new.sender_id <> auth.uid() then
      raise exception 'Message sender must be the signed-in user' using errcode = '42501';
    end if;
    if not exists (
      select 1 from public.profiles p
       where p.id = auth.uid() and p.status = 'active'
    ) then
      raise exception 'This account is not currently eligible to send messages' using errcode = '42501';
    end if;
  else
    if new.body is distinct from old.body
       or new.sender_id is distinct from old.sender_id
       or new.conversation_id is distinct from old.conversation_id
       or new.audio_path is distinct from old.audio_path
       or new.audio_duration_ms is distinct from old.audio_duration_ms then
      raise exception 'Messages cannot be edited' using errcode = '42501';
    end if;
    if auth.uid() = old.sender_id then
      raise exception 'Only the recipient can mark a message as read' using errcode = '42501';
    end if;
  end if;

  if exists (
    select 1 from public.user_blocks
     where (blocker_id = a and blocked_id = b)
        or (blocker_id = b and blocked_id = a)
  ) then
    raise exception 'Messaging is unavailable for this conversation' using errcode = '42501';
  end if;

  return new;
end
$function$;

create or replace function private.notify_direct_message_activity()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  recipient uuid;
  sender_name text;
begin
  if tg_table_name = 'direct_message_requests' then
    insert into public.app_notifications(
      user_id, actor_id, notification_type, title, body, entity_id
    )
    values (
      new.recipient_id, new.sender_id, 'message_request',
      'New message request', left(new.intro_message, 180), new.id
    );
  elsif tg_table_name = 'direct_messages' then
    select case
      when c.user_one = new.sender_id then c.user_two
      else c.user_one
    end
      into recipient
      from public.direct_conversations c
     where c.id = new.conversation_id;

    insert into public.app_notifications(
      user_id, actor_id, notification_type, title, body, entity_id
    )
    values (
      recipient,
      new.sender_id,
      'direct_message',
      case when new.audio_path is not null
        then 'New private voice note'
        else 'New private message'
      end,
      case when new.audio_path is not null
        then 'Voice note'
        else left(new.body, 180)
      end,
      new.conversation_id
    );
  elsif tg_table_name = 'community_group_messages' then
    insert into public.app_notifications(
      user_id, actor_id, notification_type, title, body, entity_id
    )
    select
      m.user_id,
      new.sender_id,
      'group_message',
      case when new.audio_path is not null
        then 'New group voice note'
        else 'New group message'
      end,
      case when new.audio_path is not null
        then 'Voice note'
        else left(new.body, 180)
      end,
      new.group_id
    from public.community_group_members m
    where m.group_id = new.group_id
      and m.user_id <> new.sender_id;
  end if;

  return new;
end
$function$;
