# Bakenye demo learning content

This showcase pack is intentionally marked as demo content. It gives the Flutter app a complete learning journey to demonstrate without pretending that invented words, translations, cultural claims, or recordings are authentic Lukenye.

## Included in Supabase

- 3 published demo courses: beginner, intermediate, advanced.
- 9 lessons with structured lesson content.
- 18 interactive multiple-choice exercises with server-side answer keys.
- 9 course roadmap milestones.
- 9 game challenge records (quick quiz, matching, timed review).
- 18 lesson media placeholders (video and audio) plus 1 Lukenye music catalogue placeholder.
- 4 pronunciation-entry placeholders.

## App behaviour

- Course cards and lesson lists are loaded from `learning_courses` and `learning_lessons`.
- Roadmaps are loaded from `learning_course_roadmap_steps`.
- Lesson content blocks support headings, paragraphs, examples, vocabulary, video, audio, and game cards.
- Audio cards play HTTPS recordings when an approved URL is supplied. Until then they show a recording-pending state.
- Video cards show a branded placeholder until an approved video URL and playback implementation are supplied.
- Lesson practice uses the existing server-scored exercise flow. Answer keys remain in the protected answer-key table.
- The Music tab displays the empty/placeholder catalogue state until real permission-cleared recordings are published.

## Replacing demo material

1. Ask fluent Lukenye speakers to supply exact spelling, meaning, natural example sentences, pronunciation and regional/dialect notes.
2. Record audio with the speaker's permission. Store the recording in a private or appropriately controlled Supabase Storage bucket.
3. Obtain permission from video contributors and music performers/rights holders. Add reviewed captions/transcripts and attribution.
4. Replace placeholder values in `learning_pronunciation_entries` and `learning_media_assets`; set review status to `approved` only after review.
5. Replace demo lesson text and questions with reviewed teaching material. Do not simply remove the demo labels while content is still illustrative.
6. Keep answer keys private and validate the scoring flow after changing exercises.

## Important

The current demo exercises teach the content workflow and general learning strategies in English. They are not a Lukenye language syllabus and must not be presented as authentic vocabulary or cultural teaching.
