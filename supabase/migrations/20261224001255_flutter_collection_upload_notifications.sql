-- Collection-aware multi-file submissions and publication notifications.
-- Existing records are assigned a safe collection before the new fields become required.

alter table public.cultural_submissions
  add column if not exists collection_key text not null default 'community_stories',
  add column if not exists media_paths text[] not null default '{}'::text[];

update public.cultural_submissions
set collection_key = case submission_type
  when 'oral_history' then 'oral_history'
  when 'clan_history' then 'history'
  when 'language_resource' then 'language'
  when 'audio_recording' then 'music'
  else 'community_stories'
end
where collection_key = 'community_stories';

update public.cultural_submissions
set media_paths = array[media_path]
where media_path is not null and cardinality(media_paths) = 0;

alter table public.cultural_submissions alter column collection_key drop default;

alter table public.cultural_records
  add column if not exists collection_key text not null default 'community_stories',
  add column if not exists media_paths text[] not null default '{}'::text[];

update public.cultural_records
set collection_key = case record_type
  when 'oral_history' then 'oral_history'
  when 'clan_history' then 'history'
  when 'language' then 'language'
  when 'music' then 'music'
  when 'photograph' then 'photographs'
  else 'community_stories'
end
where collection_key = 'community_stories';

update public.cultural_records
set media_paths = array[media_path]
where media_path is not null and cardinality(media_paths) = 0;

alter table public.cultural_records alter column collection_key drop default;

alter table public.community_documents
  add column if not exists collection_key text not null default 'documents';
alter table public.community_documents alter column collection_key drop default;

alter table public.video_clips
  add column if not exists collection_key text not null default 'community_stories';
alter table public.video_clips alter column collection_key drop default;

alter table public.cultural_submissions
  drop constraint if exists cultural_submissions_collection_key_check;
alter table public.cultural_submissions
  add constraint cultural_submissions_collection_key_check
  check (collection_key in ('history','traditions','oral_history','language','music','photographs','documents','community_stories','events'));

alter table public.cultural_records
  drop constraint if exists cultural_records_collection_key_check;
alter table public.cultural_records
  add constraint cultural_records_collection_key_check
  check (collection_key in ('history','traditions','oral_history','language','music','photographs','documents','community_stories','events'));

alter table public.community_documents
  drop constraint if exists community_documents_collection_key_check;
alter table public.community_documents
  add constraint community_documents_collection_key_check
  check (collection_key in ('history','traditions','oral_history','language','music','photographs','documents','community_stories','events'));

alter table public.video_clips
  drop constraint if exists video_clips_collection_key_check;
alter table public.video_clips
  add constraint video_clips_collection_key_check
  check (collection_key in ('history','traditions','oral_history','language','music','photographs','documents','community_stories','events'));

create index if not exists cultural_submissions_collection_created_idx
  on public.cultural_submissions (collection_key, created_at desc);
create index if not exists cultural_records_collection_published_idx
  on public.cultural_records (collection_key, published_at desc)
  where is_published = true and review_status = 'approved';
create index if not exists community_documents_collection_created_idx
  on public.community_documents (collection_key, created_at desc);
create index if not exists video_clips_collection_created_idx
  on public.video_clips (collection_key, created_at desc);

create unique index if not exists app_notifications_user_type_entity_uidx
  on public.app_notifications (user_id, notification_type, entity_id)
  where entity_id is not null;

create schema if not exists private;

create or replace function private.notify_published_content()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_new jsonb := to_jsonb(new);
  v_old jsonb;
  v_id uuid;
  v_title text;
  v_review_status text;
  v_is_published boolean;
begin
  v_id := (v_new ->> 'id')::uuid;
  v_title := coalesce(nullif(v_new ->> 'title', ''), 'New Bakenye content');
  v_review_status := coalesce(v_new ->> 'review_status', '');
  v_is_published := coalesce((v_new ->> 'is_published')::boolean, false);

  if v_review_status <> 'approved' or not v_is_published then
    return new;
  end if;

  if tg_op = 'UPDATE' then
    v_old := to_jsonb(old);
    if coalesce(v_old ->> 'review_status', '') = 'approved'
       and coalesce((v_old ->> 'is_published')::boolean, false) then
      return new;
    end if;
  end if;

  insert into public.app_notifications (
    user_id, actor_id, notification_type, title, body, entity_id
  )
  select
    p.id, auth.uid(), tg_argv[0], tg_argv[1],
    format('"%s" %s', v_title, tg_argv[2]), v_id
  from public.profiles p
  where p.status = 'active'
  on conflict (user_id, notification_type, entity_id)
    where entity_id is not null
    do nothing;

  return new;
end;
$$;

revoke all on function private.notify_published_content() from public, anon, authenticated;

drop trigger if exists notify_published_community_documents on public.community_documents;
create trigger notify_published_community_documents
after insert or update of review_status, is_published
on public.community_documents
for each row
execute function private.notify_published_content(
  'archive_published',
  'New archive document published',
  'is now available in the Bakenye community library.'
);

drop trigger if exists notify_published_cultural_records on public.cultural_records;
create trigger notify_published_cultural_records
after insert or update of review_status, is_published
on public.cultural_records
for each row
execute function private.notify_published_content(
  'archive_published',
  'New cultural archive item published',
  'is now available in the Bakenye heritage archive.'
);

drop trigger if exists notify_published_video_clips on public.video_clips;
create trigger notify_published_video_clips
after insert or update of review_status, is_published
on public.video_clips
for each row
execute function private.notify_published_content(
  'video_published',
  'New Bakenye clip published',
  'is now available in Bakenye Clips.'
);
