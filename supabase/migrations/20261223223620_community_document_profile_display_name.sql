create or replace function public.set_community_document_contributor()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  metadata_name text;
  profile_name text;
begin
  metadata_name := nullif(btrim(((select auth.jwt()) -> 'user_metadata' ->> 'display_name')), '');
  select nullif(btrim(p.name), '')
    into profile_name
    from public.profiles p
    where p.id = (select auth.uid());

  new.uploaded_by := (select auth.uid());
  new.contributor_display_name := coalesce(metadata_name, profile_name, 'Bakenye member');
  return new;
end;
$$;
