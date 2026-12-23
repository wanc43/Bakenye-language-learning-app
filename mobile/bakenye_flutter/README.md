# Bakenye Android MVP

This is a native Flutter Android application, kept separate from the existing React web app.

## Current mobile scope

- Home, Learn, Explore, Videos, Community, News, Documents and Profile sections.
- Responsive navigation: bottom destinations on mobile and a persistent navigation rail on Windows/desktop.
- Navy, ivory and gold visual theme with light/dark modes.
- A moderated vertical video feed with private clip uploads, admin preview/review and approved playback.
- Guest browsing of published courses and lessons.
- Email/password sign-up, sign-in and sign-out using the Bakenye Supabase Auth project.
- Published learning catalogue, lesson content and supported multiple-choice / true-false exercises.
- Server-authoritative exercise scoring, completion and XP through the deployed learning RPCs.
- Learner progress dashboard with server-calculated streaks using the Kampala calendar.
- Idempotent attempt submission through `submit_learning_attempt_idempotent`.
- Local persistence of unconfirmed submissions so retries after app restarts reuse the same request ID.
- No fabricated Lukenye vocabulary, translations or recordings.

## Backend status

The Flutter client is configured for the Bakenye Supabase project (`mmkucjtoulveeowyiccv`) using its public publishable key. The additive learning migrations are applied to the live project, including the learning catalogue, learner progress and attempt tables, RLS policies, server-side scoring, idempotent submission and streak RPCs.

The client reads from `learning_courses`, `learning_lessons`, `learning_exercises` and the signed-in learner's `learning_progress`. Attempts are scored by the server; answer keys are stored separately and are not selected by the mobile client. The existing `submit_learning_attempt` RPC remains available for the web client.

**Important:** The learning tables currently contain no published course, lesson or exercise rows. The database schema and RPCs exist, but learners will see an empty catalogue until administrators add and publish verified learning content. Authentication and real-device end-to-end flows still need to be exercised with a test account before calling the integration production-verified.

## Bakenye Clips

The video feed reads only approved, published rows from `video_clips`. Signed-in members can submit MP4, WebM or MOV clips (up to 6 MB) to the private `community-videos` bucket, with a recorded consent confirmation. Submissions remain private until an administrator previews and approves them in the Admin Console. Approved clips play in a vertical swipe feed; signed URLs are short-lived and are not stored in the database. Windows playback uses `video_player_win` and depends on the codecs available through Windows Media Foundation. Apply `20261222162539_moderated_video_clips.sql` and `20261222162740_video_clip_consent.sql` before enabling this feature in a fresh Supabase environment.

The shell keeps visited tabs mounted so switching destinations does not repeatedly recreate pages and re-run their initial data loads. Preferences initialize in parallel, and the app shows its startup screen immediately while local preferences and Supabase initialize.

## Documents library

The Documents section imports PDF (`.pdf`) and modern Word (`.docx`) files into the app's private local documents directory. The library remembers imported files between app launches, supports search and removal, and opens PDFs with page navigation and mobile pinch-to-zoom. DOCX files are rendered in read-only mode. Legacy `.doc` files, document editing, annotations, OCR, cloud sync and cross-device backup are not included in this first version. Imported documents are stored on the device and are not uploaded to Supabase.

## Offline behaviour

This is not full offline learning. Published lessons and exercises are fetched from Supabase, and submissions require connectivity. The app only stores an unconfirmed submission locally so it can be retried safely when connectivity returns. It does not score or complete lessons offline.

## Build locally

Install Flutter stable, then run:

```sh
cd mobile/bakenye_flutter
flutter create --platforms=android --org org.bakenye --project-name bakenye --no-pub .
flutter pub get
# Windows only: configure PDFium before building the Windows desktop target
dart run pdfx:install_windows
flutter analyze
flutter test
flutter build apk --debug
```

The app is configured by default for the Bakenye Supabase project. Both values are compile-time overridable for staging or key rotation:

```sh
flutter build apk --debug \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLIC_PUBLISHABLE_KEY
```

The publishable key is intentionally public and protected by database RLS. Never put a Supabase secret/service-role key in the mobile app. Do not use Scholink credentials for Bakenye.

## Verification and release limitations

The CI debug APK is a test artifact, not a signed production release. CI analysis, widget tests and APK compilation do not prove physical-device compatibility, production backend integration, account recovery, accessibility, or Play Store readiness. Install and test on supported physical Android devices and complete the release checklist before distribution.

Authentic Lukenye words, meanings, examples and pronunciation recordings must come from knowledgeable Bakenye speakers and be reviewed before publication. Do not invent language material.
