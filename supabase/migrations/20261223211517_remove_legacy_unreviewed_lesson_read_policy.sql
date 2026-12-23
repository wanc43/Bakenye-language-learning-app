-- Replace the earlier lesson-read policy as well as the newer policy name.
-- PostgreSQL combines permissive policies with OR, so leaving the old policy would bypass review gating.
drop policy if exists "Published lessons are readable" on public.learning_lessons;
drop policy if exists "Published learning lessons are readable" on public.learning_lessons;

create policy "Published lessons are readable"
on public.learning_lessons
for select
to public
using (
  public.is_learning_editor()
  or (
    status = 'published'
    and (
      (review_status = 'approved' and is_demo = false)
      or (review_status = 'demo' and is_demo = true)
    )
    and exists (
      select 1
      from public.learning_courses c
      where c.id = learning_lessons.course_id
        and c.status = 'published'
        and (
          (c.review_status = 'approved' and c.is_demo = false)
          or (c.review_status = 'demo' and c.is_demo = true)
        )
    )
  )
);
