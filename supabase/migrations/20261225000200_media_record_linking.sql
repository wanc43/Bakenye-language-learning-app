-- Link admin media to an exact published learning lesson or news article.
-- A NULL target_record_id keeps the existing section-wide behavior.

alter table public.admin_media_assets
  add column if not exists target_record_id uuid,
  add column if not exists target_record_type text;

alter table public.admin_media_assets
  drop constraint if exists admin_media_target_record_pair_check;

alter table public.admin_media_assets
  add constraint admin_media_target_record_pair_check
  check (
    (target_record_id is null and target_record_type is null)
    or
    (target_record_id is not null and target_record_type is not null)
  );

alter table public.admin_media_assets
  drop constraint if exists admin_media_target_area_type_check;

alter table public.admin_media_assets
  add constraint admin_media_target_area_type_check
  check (
    (target_area = 'learn' and (target_record_type is null or target_record_type = 'learning_lesson'))
    or (target_area = 'news' and (target_record_type is null or target_record_type = 'news_article'))
    or (target_area = 'explore' and target_record_type is null)
  );

create or replace function private.validate_admin_media_target()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if new.target_record_id is null then
    return new;
  end if;

  if new.target_area = 'learn'
     and new.target_record_type = 'learning_lesson' then
    if not exists (
      select 1
      from public.learning_lessons lesson
      join public.learning_courses course on course.id = lesson.course_id
      where lesson.id = new.target_record_id
        and lesson.status = 'published'
        and course.status = 'published'
        and (
          (lesson.review_status = 'approved' and lesson.is_demo = false)
          or (lesson.review_status = 'demo' and lesson.is_demo = true)
        )
        and (
          (course.review_status = 'approved' and course.is_demo = false)
          or (course.review_status = 'demo' and course.is_demo = true)
        )
    ) then
      raise exception 'The selected learning lesson does not exist or is not published.';
    end if;
    return new;
  end if;

  if new.target_area = 'news'
     and new.target_record_type = 'news_article' then
    if not exists (
      select 1
      from public.app_news article
      where article.id = new.target_record_id
        and article.is_published = true
        and article.published_at <= now()
    ) then
      raise exception 'The selected news article does not exist or is not published.';
    end if;
    return new;
  end if;

  raise exception 'The selected media destination type is not supported.';
end;
$$;

revoke all on function private.validate_admin_media_target() from public, anon, authenticated;

drop trigger if exists validate_admin_media_target on public.admin_media_assets;
create trigger validate_admin_media_target
before insert or update of target_area, target_record_type, target_record_id
on public.admin_media_assets
for each row execute function private.validate_admin_media_target();

create index if not exists admin_media_assets_record_publication_idx
  on public.admin_media_assets (target_area, target_record_type, target_record_id, published_at desc)
  where review_status = 'approved' and is_published = true;
