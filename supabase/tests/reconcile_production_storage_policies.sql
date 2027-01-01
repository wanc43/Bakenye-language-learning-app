-- Test-only reconciliation of two storage policies removed manually
-- from the production project after the historical migrations had been applied.
-- Run this AFTER replaying all production migrations so the clean test database
-- matches the current production catalog without rewriting migration history.

DROP POLICY IF EXISTS cultural_media_read_own_or_admin ON storage.objects;

-- This historical partial index is absent from the current production catalog.
-- Remove it only from the ephemeral replay database to match production state.
DROP INDEX IF EXISTS public.cultural_records_source_submission_uidx;
DROP POLICY IF EXISTS cultural_media_read_published_archive ON storage.objects;
