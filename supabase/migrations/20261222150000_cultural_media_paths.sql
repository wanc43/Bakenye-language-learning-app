-- Store private Storage object paths, never temporary signed URLs.
alter table public.cultural_submissions
  add column if not exists media_path text;
alter table public.cultural_records
  add column if not exists media_path text;

alter table public.cultural_submissions
  drop constraint if exists cultural_submissions_media_path_check;
alter table public.cultural_submissions
  add constraint cultural_submissions_media_path_check
  check (media_path is null or (length(media_path) <= 512 and media_path !~ '(^/|\.\.|//)'));

alter table public.cultural_records
  drop constraint if exists cultural_records_media_path_check;
alter table public.cultural_records
  add constraint cultural_records_media_path_check
  check (media_path is null or (length(media_path) <= 512 and media_path !~ '(^/|\.\.|//)'));
