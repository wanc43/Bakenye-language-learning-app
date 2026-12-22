-- Make cultural-submission approval atomic and safe to retry.
-- Existing archive rows are left untouched; new approvals link to their source submission.

alter table public.cultural_records
  add column if not exists source_submission_id uuid
  references public.cultural_submissions(id) on delete restrict;

create unique index if not exists cultural_records_source_submission_uidx
  on public.cultural_records(source_submission_id)
  where source_submission_id is not null;

create or replace function public.admin_approve_cultural_submission(
  p_submission_id uuid,
  p_reviewer_note text default null
)
returns uuid
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  v_submission public.cultural_submissions%rowtype;
  v_record_id uuid;
  v_now timestamptz := pg_catalog.now();
  v_note text := pg_catalog.left(pg_catalog.btrim(coalesce(p_reviewer_note, '')), 1000);
begin
  if not coalesce(private.is_admin(), false) then
    raise exception 'Administrator access required'
      using errcode = '42501';
  end if;

  select *
    into v_submission
    from public.cultural_submissions
   where id = p_submission_id
   for update;

  if not found then
    raise exception 'Cultural submission not found or not accessible'
      using errcode = 'P0002';
  end if;

  -- A successful earlier call is safe to repeat and returns the same archive ID.
  if v_submission.review_status = 'approved' then
    select id
      into v_record_id
      from public.cultural_records
     where source_submission_id = v_submission.id;

    if v_record_id is not null then
      return v_record_id;
    end if;

    raise exception 'Submission is approved but has no linked archive record; manual reconciliation required'
      using errcode = '23514';
  end if;

  if v_submission.review_status <> 'pending' then
    raise exception 'Only pending submissions can be approved'
      using errcode = '23514';
  end if;

  if not v_submission.permission_confirmed then
    raise exception 'Permission must be confirmed before publication'
      using errcode = '23514';
  end if;

  insert into public.cultural_records (
    source_submission_id,
    record_type,
    title,
    summary,
    body,
    language_code,
    contributor_display_name,
    contributor_role,
    source_attribution,
    source_reference,
    permission_confirmed,
    access_level,
    review_status,
    is_published,
    audio_url,
    media_url,
    created_by,
    published_by,
    published_at,
    updated_at
  ) values (
    v_submission.id,
    case when v_submission.submission_type = 'audio_recording'
      then 'archive_item'
      else v_submission.submission_type
    end,
    v_submission.title,
    '',
    v_submission.content,
    'und',
    v_submission.contributor_display_name,
    v_submission.contributor_role,
    v_submission.source_attribution,
    '',
    true,
    'public',
    'approved',
    true,
    v_submission.audio_url,
    v_submission.media_url,
    v_submission.submitted_by,
    auth.uid(),
    v_now,
    v_now
  )
  returning id into v_record_id;

  update public.cultural_submissions
     set review_status = 'approved',
         reviewer_note = v_note,
         reviewed_by = auth.uid(),
         reviewed_at = v_now
   where id = v_submission.id
     and review_status = 'pending';

  if not found then
    raise exception 'Submission status changed during approval'
      using errcode = '40001';
  end if;

  return v_record_id;
end;
$function$;

-- SECURITY INVOKER preserves the caller's RLS and table privileges.
-- Explicitly restrict the RPC to authenticated callers; the function also
-- verifies the administrator role before reading or changing any row.
revoke all on function public.admin_approve_cultural_submission(uuid, text)
  from public, anon, authenticated;
grant execute on function public.admin_approve_cultural_submission(uuid, text)
  to authenticated;
