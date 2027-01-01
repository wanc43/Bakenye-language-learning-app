-- Let contributors choose the visibility scope before editorial approval.
alter table public.cultural_submissions
  add column if not exists access_level text not null default 'community';

alter table public.cultural_submissions
  drop constraint if exists cultural_submissions_access_level_check;
alter table public.cultural_submissions
  add constraint cultural_submissions_access_level_check
  check (access_level in ('public','community','restricted'));
