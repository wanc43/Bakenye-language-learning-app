-- Allow signed-in learners to read audio paths embedded in published, reviewed lessons.
-- Existing approved pronunciation-entry access and learning-editor access remain intact.

DROP POLICY IF EXISTS learning_audio_read ON storage.objects;
CREATE POLICY learning_audio_read
ON storage.objects
FOR SELECT
TO authenticated
USING (
  bucket_id = 'learning-audio'
  AND (
    (SELECT is_learning_editor())
    OR EXISTS (
      SELECT 1
      FROM public.learning_pronunciation_entries AS entry
      WHERE entry.storage_path = objects.name
        AND entry.review_status = 'approved'
        AND entry.is_demo = false
    )
    OR EXISTS (
      SELECT 1
      FROM public.learning_lessons AS lesson
      JOIN public.learning_courses AS course
        ON course.id = lesson.course_id
      WHERE lesson.status = 'published'
        AND lesson.review_status = 'approved'
        AND lesson.is_demo = false
        AND course.status = 'published'
        AND course.review_status = 'approved'
        AND course.is_demo = false
        AND lesson.content @> jsonb_build_array(
          jsonb_build_object('type', 'audio', 'storage_path', objects.name)
        )
    )
  )
);
