-- Enforce adult age assurance for every social interaction.
drop trigger if exists enforce_age_assurance_direct_conversations on public.direct_conversations;
create trigger enforce_age_assurance_direct_conversations
before insert or update on public.direct_conversations
for each row execute function private.enforce_age_assurance_for_community();

drop trigger if exists enforce_age_assurance_direct_messages on public.direct_messages;
create trigger enforce_age_assurance_direct_messages
before insert or update on public.direct_messages
for each row execute function private.enforce_age_assurance_for_community();

drop trigger if exists enforce_age_assurance_dm_requests on public.direct_message_requests;
create trigger enforce_age_assurance_dm_requests
before insert or update on public.direct_message_requests
for each row execute function private.enforce_age_assurance_for_community();

drop trigger if exists enforce_age_assurance_group_members on public.community_group_members;
create trigger enforce_age_assurance_group_members
before insert or update on public.community_group_members
for each row execute function private.enforce_age_assurance_for_community();

drop trigger if exists enforce_age_assurance_group_messages on public.community_group_messages;
create trigger enforce_age_assurance_group_messages
before insert or update on public.community_group_messages
for each row execute function private.enforce_age_assurance_for_community();

drop trigger if exists enforce_age_assurance_member_statuses on public.member_statuses;
create trigger enforce_age_assurance_member_statuses
before insert or update on public.member_statuses
for each row execute function private.enforce_age_assurance_for_community();
