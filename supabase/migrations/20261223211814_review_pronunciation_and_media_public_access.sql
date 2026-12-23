-- Expose only approved authentic pronunciation entries or explicitly labelled demo entries.
drop policy if exists "Published pronunciation entries are readable" on public.learning_pronunciation_entries;
create policy "Published pronunciation entries are readable"
on public.learning_pronunciation_entries
for select
to anon, authenticated
using (
  (
    review_status = 'approved'
    and is_demo = false
    and (
      lesson_id is null
      or exists (
        select 1
        from public.learning_lessons l
        join public.learning_courses c on c.id = l.course_id
        where l.id = learning_pronunciation_entries.lesson_id
          and l.status = 'published'
          and c.status = 'published'
          and l.review_status = 'approved'
          and c.review_status = 'approved'
          and l.is_demo = false
          and c.is_demo = false
      )
    )
  )
  or (
    review_status = 'demo'
    and is_demo = true
    and (
      lesson_id is null
      or exists (
        select 1
        from public.learning_lessons l
        join public.learning_courses c on c.id = l.course_id
        where l.id = learning_pronunciation_entries.lesson_id
          and l.status = 'published'
          and c.status = 'published'
          and l.review_status = 'demo'
          and c.review_status = 'demo'
          and l.is_demo = true
          and c.is_demo = true
      )
    )
  )
);

-- Placeholder media remains visible only when explicitly marked demo; real media must be approved.
drop policy if exists "Published lesson media is readable" on public.learning_media_assets;
create policy "Published lesson media is readable"
on public.learning_media_assets
for select
to anon, authenticated
using (
  is_published
  and (
    (review_status = 'approved' and is_demo = false)
    or (review_status = 'placeholder' and is_demo = true)
  )
  and (
    collection_key = 'music'
    or exists (
      select 1
      from public.learning_lessons l
      join public.learning_courses c on c.id = l.course_id
      where l.id = learning_media_assets.lesson_id
        and l.status = 'published'
        and c.status = 'published'
        and l.is_demo = learning_media_assets.is_demo
        and c.is_demo = learning_media_assets.is_demo
        and (
          (l.review_status = 'approved' and l.is_demo = false)
          or (l.review_status = 'demo' and l.is_demo = true)
        )
        and (
          (c.review_status = 'approved' and c.is_demo = false)
          or (c.review_status = 'demo' and c.is_demo = true)
        )
    )
  )
);