create or replace function public.can_use_adult_presence()
returns boolean language sql stable security invoker set search_path=''
as $$ select coalesce(private.current_member_age_band()='18_plus',false); $$;
create or replace function public.can_track_adult_presence()
returns boolean language sql stable security invoker set search_path=''
as $$
 select coalesce(
   private.current_member_age_band()='18_plus'
   and exists(select 1 from public.member_profiles mp where mp.user_id=auth.uid() and mp.show_online_status=true),
   false
 );
$$;
