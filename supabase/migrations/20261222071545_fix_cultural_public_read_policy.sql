-- Keep the public cultural archive policy independent of private-schema functions.
-- Admin access to restricted records is provided by cultural_records_admin_manage.
drop policy if exists cultural_records_read_published on public.cultural_records;
create policy cultural_records_read_published on public.cultural_records
for select to anon, authenticated
using (
  is_published = true
  and review_status = 'approved'
  and permission_confirmed = true
  and (access_level = 'public' or (access_level = 'community' and (select auth.uid()) is not null))
);