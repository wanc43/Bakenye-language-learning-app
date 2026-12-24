create or replace function public.set_community_document_contributor()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  metadata_name text;
  profile_name text;
begin
  select nullif(btrim(p.name), '')
    into profile_name
    from public.profiles p
    where p.id = (select auth.uid());

  metadata_name := nullif(btrim(((select auth.jwt()) -> 'user_metadata' ->> 'display_name')), '');

  new.uploaded_by := (select auth.uid());
  new.contributor_display_name := coalesce(profile_name, metadata_name, 'Bakenye member');
  return new;
end;
$$;
