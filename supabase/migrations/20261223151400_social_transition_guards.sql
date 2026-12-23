-- Restrict client-controlled social state transitions.
create or replace function private.guard_social_request()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if TG_OP = 'INSERT' then
    if NEW.status <> 'pending' then raise exception 'Requests must start pending'; end if;
  else
    if NEW.sender_id <> OLD.sender_id or NEW.recipient_id <> OLD.recipient_id
       or NEW.message <> OLD.message or NEW.id <> OLD.id then
      raise exception 'Request details are immutable';
    end if;
    if OLD.status <> 'pending' then raise exception 'Request is closed'; end if;
    if auth.uid() = OLD.recipient_id then
      if NEW.status not in ('accepted','declined') then raise exception 'Invalid response'; end if;
    elsif auth.uid() = OLD.sender_id then
      if NEW.status <> 'cancelled' then raise exception 'Invalid response'; end if;
    else raise exception 'Not a participant'; end if;
  end if;
  return NEW;
end; $$;
create trigger guard_social_request before insert or update on public.direct_message_requests
for each row execute function private.guard_social_request();

create or replace function private.guard_group_membership()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if TG_OP = 'INSERT' then
    if not private.is_group_owner(NEW.group_id, auth.uid()) and
       (NEW.user_id <> auth.uid() or NEW.role <> 'member') then
      raise exception 'Invalid membership';
    end if;
  elsif NEW.group_id <> OLD.group_id or NEW.user_id <> OLD.user_id then
    raise exception 'Membership identity is immutable';
  end if;
  return NEW;
end; $$;
create trigger guard_group_membership before insert or update on public.community_group_members
for each row execute function private.guard_group_membership();

create or replace function public.open_direct_conversation(p_other uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid(); result uuid;
begin
  if me is null or me = p_other or not private.is_age_assured(me)
     or not private.is_age_assured(p_other)
     or private.is_member_blocked(me,p_other) then raise exception 'Connection unavailable'; end if;
  if not exists (select 1 from public.direct_message_requests r where r.status='accepted'
    and ((r.sender_id=me and r.recipient_id=p_other) or (r.sender_id=p_other and r.recipient_id=me)))
    then raise exception 'Accepted request required'; end if;
  insert into public.direct_conversations(user_one,user_two)
  values (least(me,p_other),greatest(me,p_other))
  on conflict (user_one,user_two) do nothing;
  select id into result from public.direct_conversations
    where user_one=least(me,p_other) and user_two=greatest(me,p_other);
  return result;
end; $$;
revoke all on function public.open_direct_conversation(uuid) from public, anon;
grant execute on function public.open_direct_conversation(uuid) to authenticated;
