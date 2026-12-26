-- Phase 3: retain previous lesson content on edits.
-- This is a lesson-row audit, not a complete course/exercise backup.
begin;

create table if not exists bakenye_learning_private.lesson_revisions (
  revision_id bigint generated always as identity primary key,
  lesson_id uuid not null,
  previous_row jsonb not null,
  changed_by uuid,
  changed_at timestamptz not null default now()
);
create index if not exists lesson_revisions_lesson_time_idx
  on bakenye_learning_private.lesson_revisions(lesson_id, revision_id desc);
alter table bakenye_learning_private.lesson_revisions enable row level security;
revoke all on bakenye_learning_private.lesson_revisions from public, anon, authenticated;

create or replace function bakenye_learning_private.capture_lesson_revision()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  -- Ignore timestamp-only updates.
  if (to_jsonb(old) - 'updated_at') is distinct from
     (to_jsonb(new) - 'updated_at') then
    insert into bakenye_learning_private.lesson_revisions
      (lesson_id, previous_row, changed_by)
    values (old.id, to_jsonb(old), auth.uid());
  end if;
  return new;
end;
$$;
revoke all on function bakenye_learning_private.capture_lesson_revision()
  from public, anon, authenticated;
drop trigger if exists capture_lesson_revision on public.learning_lessons;
create trigger capture_lesson_revision after update on public.learning_lessons
  for each row execute function bakenye_learning_private.capture_lesson_revision();

-- Only active learning editors may inspect history; no direct table access.
create or replace function public.admin_get_lesson_revisions(p_lesson_id uuid)
returns table(revision_id bigint, previous_row jsonb, changed_by uuid, changed_at timestamptz)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if auth.uid() is null or not bakenye_learning_private.is_learning_editor() then
    raise exception 'Learning editor access required' using errcode = '42501';
  end if;
  return query
    select r.revision_id, r.previous_row, r.changed_by, r.changed_at
    from bakenye_learning_private.lesson_revisions r
    where r.lesson_id = p_lesson_id
    order by r.revision_id desc
    limit 100;
end;
$$;
revoke all on function public.admin_get_lesson_revisions(uuid) from public, anon, authenticated;
grant execute on function public.admin_get_lesson_revisions(uuid) to authenticated;
commit;
