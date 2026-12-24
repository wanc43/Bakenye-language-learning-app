-- Permit DOCX attachments in the private cultural-media bucket.
UPDATE storage.buckets
SET allowed_mime_types = array_append(
  COALESCE(allowed_mime_types, ARRAY[]::text[]),
  'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
)
WHERE id = 'cultural-media'
  AND NOT (
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
    = ANY(COALESCE(allowed_mime_types, ARRAY[]::text[]))
  );
