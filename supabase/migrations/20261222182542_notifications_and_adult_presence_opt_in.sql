create or replace function public.can_use_adult_presence()
returns boolean language sql stable security invoker set search_path=''
as $$
 select coalesce((select mp.age_band='18_plus' and mp.show_online_status
   from public.member_profiles mp where mp.user_id=auth.uid()),false);
$$;
revoke all on function public.can_use_adult_presence() from public,anon;
grant execute on function public.can_use_adult_presence() to authenticated;

create table if not exists public.app_notifications(
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id) on delete cascade,
 actor_id uuid references auth.users(id) on delete set null,
 notification_type text not null check(notification_type in ('message_request','direct_message','group_message','group_join_request')),
 title text not null check(char_length(title)<=120),
 body text not null default '' check(char_length(body)<=240),
 entity_id uuid,
 is_read boolean not null default false,
 created_at timestamptz not null default now()
);
create index if not exists app_notifications_user_created on public.app_notifications(user_id,created_at desc);
alter table public.app_notifications enable row level security;
create policy notifications_read_self on public.app_notifications for select to authenticated using(user_id=auth.uid());
create policy notifications_update_read_self on public.app_notifications for update to authenticated using(user_id=auth.uid()) with check(user_id=auth.uid());
grant select,update on public.app_notifications to authenticated;

create or replace function private.notify_direct_message_activity()
returns trigger language plpgsql security definer set search_path=''
as $$
declare recipient uuid; sender_name text;
begin
 if tg_table_name='direct_message_requests' then
   insert into public.app_notifications(user_id,actor_id,notification_type,title,body,entity_id)
   values(new.recipient_id,new.sender_id,'message_request','New message request',left(new.intro_message,180),new.id);
 elsif tg_table_name='direct_messages' then
   select case when c.user_one=new.sender_id then c.user_two else c.user_one end
   into recipient from public.direct_conversations c where c.id=new.conversation_id;
   insert into public.app_notifications(user_id,actor_id,notification_type,title,body,entity_id)
   values(recipient,new.sender_id,'direct_message','New private message',left(new.body,180),new.conversation_id);
 elsif tg_table_name='community_group_messages' then
   insert into public.app_notifications(user_id,actor_id,notification_type,title,body,entity_id)
   select m.user_id,new.sender_id,'group_message','New group message',left(new.body,180),new.group_id
   from public.community_group_members m
   where m.group_id=new.group_id and m.user_id<>new.sender_id;
 end if;
 return new;
end $$;
create trigger notify_new_message_request after insert on public.direct_message_requests
for each row execute function private.notify_direct_message_activity();
create trigger notify_new_direct_message after insert on public.direct_messages
for each row execute function private.notify_direct_message_activity();
create trigger notify_new_group_message after insert on public.community_group_messages
for each row execute function private.notify_direct_message_activity();
revoke all on function private.notify_direct_message_activity() from public,anon,authenticated;

alter publication supabase_realtime add table public.app_notifications;

create or replace function private.validate_safety_report_target()
returns trigger language plpgsql security definer set search_path=''
as $$
begin
 if new.reported_user_id is not null and new.reported_user_id=new.reporter_id then
   raise exception 'You cannot report your own account' using errcode='23514';
 end if;
 if new.message_id is not null then
   if not exists(select 1 from public.direct_messages dm
      join public.direct_conversations c on c.id=dm.conversation_id
      where dm.id=new.message_id
        and new.reporter_id in (c.user_one,c.user_two)
        and (new.reported_user_id is null or dm.sender_id=new.reported_user_id)) then
     raise exception 'You can report only a message from your conversation' using errcode='42501';
   end if;
 end if;
 return new;
end $$;
create trigger safety_report_target_guard before insert on public.user_safety_reports
for each row execute function private.validate_safety_report_target();
revoke all on function private.validate_safety_report_target() from public,anon,authenticated;

create policy bakenye_adult_presence_receive on realtime.messages
for select to authenticated
using (
 (select realtime.topic())='bakenye:presence:adults'
 and exists(select 1 from public.member_profiles mp where mp.user_id=auth.uid() and mp.age_band='18_plus' and mp.show_online_status=true)
);
