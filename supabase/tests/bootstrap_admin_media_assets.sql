-- Test-only project baseline reconstructed from the live public.admin_media_assets
-- catalog before production migration 20261225162415_admin_media_notifications.
-- The original table DDL was applied outside the 101 tracked migration records.
-- target_record_type and its paired constraints are added by production migration
-- 20261225194852_media_record_linking. target_record_id already existed in the
-- pre-migration production table and is part of this test-only baseline.

-- This private bucket was also created outside the recorded migration history.
INSERT INTO storage.buckets (
  id, name, public, file_size_limit, allowed_mime_types
) VALUES (
  'admin-media',
  'admin-media',
  false,
  52428800,
  ARRAY[
    'image/jpeg','image/png','image/webp',
    'audio/mpeg','audio/mp4','audio/wav','audio/x-wav','audio/ogg',
    'video/mp4','video/webm','video/quicktime'
  ]
)
ON CONFLICT (id) DO UPDATE SET
  name = EXCLUDED.name,
  public = EXCLUDED.public,
  file_size_limit = EXCLUDED.file_size_limit,
  allowed_mime_types = EXCLUDED.allowed_mime_types;

CREATE TABLE public.admin_media_assets (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  title text NOT NULL,
  description text NOT NULL DEFAULT '',
  target_area text NOT NULL,
  target_record_id uuid,
  media_type text NOT NULL,
  mime_type text NOT NULL,
  file_size_bytes bigint NOT NULL,
  bucket_id text NOT NULL DEFAULT 'admin-media',
  storage_path text NOT NULL,
  thumbnail_path text,
  duration_seconds integer,
  review_status text NOT NULL DEFAULT 'pending',
  is_published boolean NOT NULL DEFAULT false,
  created_by uuid NOT NULL DEFAULT auth.uid(),
  reviewed_by uuid,
  reviewed_at timestamptz,
  published_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT admin_media_assets_bucket_id_check
    CHECK (bucket_id = 'admin-media'),
  CONSTRAINT admin_media_assets_created_by_fkey
    FOREIGN KEY (created_by) REFERENCES auth.users(id),
  CONSTRAINT admin_media_assets_duration_seconds_check
    CHECK (duration_seconds IS NULL OR duration_seconds >= 0),
  CONSTRAINT admin_media_assets_file_size_bytes_check
    CHECK (file_size_bytes > 0 AND file_size_bytes <= 52428800),
  CONSTRAINT admin_media_assets_media_type_check
    CHECK (media_type IN ('image','audio','video')),
  CONSTRAINT admin_media_assets_review_status_check
    CHECK (review_status IN ('pending','verified','approved','rejected')),
  CONSTRAINT admin_media_assets_reviewed_by_fkey
    FOREIGN KEY (reviewed_by) REFERENCES auth.users(id),
  CONSTRAINT admin_media_assets_storage_path_key UNIQUE (storage_path),
  CONSTRAINT admin_media_assets_target_area_check
    CHECK (target_area IN ('learn','explore','news')),
  CONSTRAINT admin_media_assets_title_check
    CHECK (length(TRIM(BOTH FROM title)) >= 2 AND length(TRIM(BOTH FROM title)) <= 160),
  CONSTRAINT admin_media_mime_type_matches_kind
    CHECK (
      (media_type = 'image' AND mime_type IN ('image/jpeg','image/png','image/webp'))
      OR (media_type = 'audio' AND mime_type IN ('audio/mpeg','audio/mp4','audio/wav','audio/x-wav','audio/ogg'))
      OR (media_type = 'video' AND mime_type IN ('video/mp4','video/webm','video/quicktime'))
    ),
  CONSTRAINT admin_media_publish_requires_approval
    CHECK (is_published = false OR review_status = 'approved')
);

CREATE INDEX admin_media_area_status_created_idx
  ON public.admin_media_assets (target_area, review_status, created_at DESC);

-- This pre-existing lookup index is also absent from the recorded migration history.
CREATE INDEX admin_media_target_record_idx
  ON public.admin_media_assets (target_record_id)
  WHERE target_record_id IS NOT NULL;

ALTER TABLE public.admin_media_assets ENABLE ROW LEVEL SECURITY;

CREATE POLICY admin_media_public_read_published
  ON public.admin_media_assets
  FOR SELECT TO anon, authenticated
  USING (review_status = 'approved' AND is_published = true);

CREATE POLICY admin_media_super_admin_manage
  ON public.admin_media_assets
  FOR ALL TO authenticated
  USING ((SELECT private.current_role()) = 'super_admin')
  WITH CHECK ((SELECT private.current_role()) = 'super_admin');

GRANT ALL PRIVILEGES ON TABLE public.admin_media_assets TO anon, authenticated, service_role;

-- These four admin-media object policies were configured directly in the
-- production project and are absent from the 101 recorded migrations.
CREATE POLICY admin_media_storage_read_authorized
  ON storage.objects
  FOR SELECT TO anon, authenticated
  USING (
    bucket_id = 'admin-media'
    AND (
      (auth.uid() IS NOT NULL AND (SELECT private.current_role()) = 'super_admin')
      OR EXISTS (
        SELECT 1
        FROM public.admin_media_assets a
        WHERE a.bucket_id = objects.bucket_id
          AND a.storage_path = objects.name
          AND a.review_status = 'approved'
          AND a.is_published = true
      )
    )
  );

CREATE POLICY admin_media_storage_super_admin_delete
  ON storage.objects
  FOR DELETE TO authenticated
  USING (
    bucket_id = 'admin-media'
    AND (SELECT private.current_role()) = 'super_admin'
    AND (storage.foldername(name))[1] = (SELECT auth.uid())::text
  );

CREATE POLICY admin_media_storage_super_admin_insert
  ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'admin-media'
    AND (SELECT private.current_role()) = 'super_admin'
    AND (storage.foldername(name))[1] = (SELECT auth.uid())::text
  );

CREATE POLICY admin_media_storage_super_admin_update
  ON storage.objects
  FOR UPDATE TO authenticated
  USING (
    bucket_id = 'admin-media'
    AND (SELECT private.current_role()) = 'super_admin'
    AND (storage.foldername(name))[1] = (SELECT auth.uid())::text
  )
  WITH CHECK (
    bucket_id = 'admin-media'
    AND (SELECT private.current_role()) = 'super_admin'
    AND (storage.foldername(name))[1] = (SELECT auth.uid())::text
  );

-- The two historical policies above are removed by the post-replay
-- production-catalog reconciliation script, not at baseline creation time.
