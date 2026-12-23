alter table public.learning_pronunciation_entries
  add constraint learning_pronunciation_audio_https_check
  check (audio_url is null or audio_url ~ '^https://[^[:space:]]+$');

alter table public.learning_pronunciation_entries
  add constraint learning_pronunciation_approved_complete_check
  check (
    review_status <> 'approved'
    or (
      is_demo = false
      and nullif(btrim(lukenye_text), '') is not null
      and nullif(btrim(english_gloss), '') is not null
      and nullif(btrim(speaker_name), '') is not null
      and audio_url is not null
    )
  );

alter table public.learning_media_assets
  add constraint learning_media_approved_https_check
  check (
    review_status <> 'approved'
    or (
      is_demo = false
      and media_url is not null
      and media_url ~ '^https://[^[:space:]]+$'
    )
  );