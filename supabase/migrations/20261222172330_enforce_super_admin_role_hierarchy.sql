-- Enforce the role hierarchy in the database, not only in Flutter.
create or replace function private.guard_profile_privileged_fields()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor_role text := private.current_role();
begin
  if new.role is distinct from old.role
     and v_actor_role is distinct from 'super_admin' then
    raise exception 'Only a super admin can change account roles'
      using errcode = '42501';
  end if;

  if new.status is distinct from old.status
     and v_actor_role not in ('admin','super_admin') then
    raise exception 'Only administrators can change account status'
      using errcode = '42501';
  end if;

  if new.email is distinct from old.email
     and v_actor_role is distinct from 'super_admin' then
    raise exception 'Profile email is managed by account administration'
      using errcode = '42501';
  end if;

  return new;
end;
$$;

drop trigger if exists profiles_guard_privileged_fields on public.profiles;
create trigger profiles_guard_privileged_fields
before update on public.profiles
for each row execute function private.guard_profile_privileged_fields();

drop policy if exists app_news_admin_manage on public.app_news;
create policy app_news_super_admin_manage
on public.app_news for all to authenticated
using ((select private.current_role()) = 'super_admin')
with check ((select private.current_role()) = 'super_admin');
