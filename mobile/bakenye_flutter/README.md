# Bakenye Flutter app

This is a native Flutter Android application, kept separate from the existing React web app.

## Current mobile scope

- Home, Learn, Heritage and Profile sections.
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

**Content status (22 December 2026):** The live database currently has 3 published demo courses, 9 published demo lessons and 18 exercises. All published course and lesson rows are marked as demo content; there are no non-demo published courses or lessons yet. These records prove the learning flow but are not approved Lukenye curriculum. Replace them with material reviewed by knowledgeable Bakenye speakers before public launch. The live project currently has no published news items or public community groups, and has one published cultural record. Authentication and real-device end-to-end flows still need production verification.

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
