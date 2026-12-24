-- Allow every approved attachment in a cultural archive contribution to be served.
-- The first attachment remains in media_path for legacy clients; media_paths is
-- the complete list used by the Flutter multi-file contribution workflow.

DROP POLICY IF EXISTS cultural_media_read_authenticated ON storage.objects;
CREATE POLICY cultural_media_read_authenticated
ON storage.objects
FOR SELECT
TO authenticated
USING (
  bucket_id = 'cultural-media'
  AND (
    (storage.foldername(name))[1] = (SELECT auth.uid())::text
    OR (SELECT private.is_admin())
    OR EXISTS (
      SELECT 1
      FROM public.cultural_records AS record
      WHERE record.is_published = true
        AND record.review_status = 'approved'
        AND record.permission_confirmed = true
        AND record.access_level IN ('public', 'community')
        AND (
          record.media_path = objects.name
          OR objects.name = ANY(COALESCE(record.media_paths, ARRAY[]::text[]))
        )
    )
  )
);

DROP POLICY IF EXISTS cultural_media_read_public ON storage.objects;
CREATE POLICY cultural_media_read_public
ON storage.objects
FOR SELECT
TO anon
USING (
  bucket_id = 'cultural-media'
  AND EXISTS (
    SELECT 1
    FROM public.cultural_records AS record
    WHERE record.is_published = true
      AND record.review_status = 'approved'
      AND record.permission_confirmed = true
      AND record.access_level = 'public'
      AND (
        record.media_path = objects.name
        OR objects.name = ANY(COALESCE(record.media_paths, ARRAY[]::text[]))
      )
  )
);
