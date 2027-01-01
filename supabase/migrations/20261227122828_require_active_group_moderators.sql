create or replace function private.is_group_moderator(p_group_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select
    private.is_age_assured((select auth.uid()))
    and exists (
      select 1 from public.profiles p
      where p.id = (select auth.uid()) and p.status = 'active'
    )
    and exists (
      select 1
      from public.community_group_members m
      where m.group_id = p_group_id
        and m.user_id = (select auth.uid())
        and m.member_role in ('moderator', 'manager')
    );
$function$;
