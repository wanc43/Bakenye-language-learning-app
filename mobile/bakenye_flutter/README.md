# Bakenye Android MVP

This is a native Flutter Android application, kept separate from the existing React web app.

## Current mobile scope

- Home, Learn, Heritage and Profile sections.
- Guest browsing of published courses and lessons.
- Email/password sign-up, sign-in and sign-out when Bakenye Supabase public credentials are configured.
- Published learning catalogue, lesson content and supported multiple-choice / true-false exercises.
- Server-authoritative exercise scoring, completion and XP are implemented in the client contract; they become active after the pending database migration is deployed.
- Learner progress dashboard is designed for server-calculated streaks using the Kampala calendar; streak RPC deployment is pending.
- Idempotent attempt submission uses `submit_learning_attempt_idempotent`; the required RPC is pending deployment.
- Local persistence of unconfirmed submissions so retries after app restarts reuse the same request ID.
- No fabricated Lukenye vocabulary, translations or recordings.

## Offline behaviour

This is not full offline learning. Published lessons and exercises are fetched from Supabase, and submissions require connectivity. The app only stores an unconfirmed submission locally so it can be retried safely when connectivity returns. It does not score or complete lessons offline.

## Build locally

Install Flutter stable, then run:

```sh
cd mobile/bakenye_flutter
flutter create --platforms=android --org org.bakenye --project-name bakenye --no-pub .
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

The app is configured by default for the Bakenye Supabase project (`mmkucjtoulveeowyiccv`) using its public publishable key. Both values are compile-time overridable for staging or key rotation:

```sh
flutter build apk --debug \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLIC_ANON_OR_PUBLISHABLE_KEY
```

The publishable key is intentionally public and protected by database RLS. Never put a Supabase secret/service-role key in the mobile app. Do not use Scholink credentials for Bakenye.

## Backend contract

The mobile adapter reads published records from `learning_courses`, `learning_lessons`, `learning_exercises`, and the signed-in learner's `learning_progress`. Attempts are sent through `submit_learning_attempt_idempotent`; the existing two-argument `submit_learning_attempt` remains available for the web client. Streaks are read from `get_my_learning_streak`.

The Bakenye Supabase project is identified and the Flutter client is configured. Authentication can use the existing Auth service. The live database currently has `learning_paths`, `learning_modules`, `lessons`, `exercises` and `lesson_progress`, while this Flutter app expects `learning_courses`, `learning_lessons`, `learning_exercises` and `learning_progress`. The additive Flutter learning migration, server-side attempt/streak functions and a small RLS security fix still require review and approval before catalogue loading, scoring and synced progress can work. Existing tables and content are not dropped or rewritten. The Android build never changes the database.

## Verification and release limitations

The CI debug APK is a test artifact, not a signed production release. CI analysis, widget tests and APK compilation do not prove physical-device compatibility, production backend integration, account recovery, accessibility, or Play Store readiness. Install and test on supported physical Android devices and complete the release checklist before distribution.

Authentic Lukenye words, meanings, examples and pronunciation recordings must come from knowledgeable Bakenye speakers and be reviewed before publication. Do not invent language material.
