# Bakenye Flutter app (Android & Windows)

This shared Flutter application targets Android and Windows. The existing React web app is left untouched.

## Current mobile scope

- Home, Learn Lukenye, Explore, Community, Videos, News, Music, Community Archive and Profile sections.
- Shared Flutter implementation for Android and Windows, with bottom navigation on mobile and a navigation rail on desktop.
- Moderated community discussions, archive contributions, multi-file document/video uploads, private media storage and an admin review console.
- Publication notifications are created server-side only after content is approved and published.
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

**Current curriculum:** Learn Lukenye now contains a published 25-lesson beginner scaffold with English instruction, temporary Luganda reference examples, 25 server-scored practice questions, and editable image/pronunciation placeholders. Luganda is not Lukenye: no Lukenye words or recordings have been invented. Fluent Bakenye speakers must supply and verify every Lukenye target form before it is presented as authentic language content. Image URLs and approved pronunciation Storage paths can be added or removed by learning editors. The pronunciation manager supports bulk audio selection with an explicit one-file-to-one-word mapping; all new recordings remain pending speaker review. For a fresh Supabase environment, run `supabase/seeds/learn_lukenye_beginner_bridge.sql` after applying the schema migrations. Real-device end-to-end flows still need to be exercised before production release.

## Community uploads and moderation

Contributors select a collection before submitting archive material, documents or videos. Archive contributions, documents and videos support batch uploads with bounded file counts and total sizes. Pronunciation audio remains one file per vocabulary entry so each recording is tied to the correct reviewed word. Multi-file submissions are stored in private Supabase buckets and remain pending until an authorized moderator approves and publishes them. The database creates deduplicated in-app notifications for active users only when an archive item, community document or video becomes approved and published. Pending and rejected uploads do not notify users.

The Community Archive supports PDF and DOCX reading. Windows builds install the PDFium runtime before packaging. Videos require explicit user playback and pause when the Videos destination is left or the app is backgrounded.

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


## Windows desktop test build

A Windows x64 desktop build is produced by the `.github/workflows/flutter-windows.yml` workflow. In GitHub, open **Actions → Flutter Windows Desktop**, select the latest successful run, and download the `bakenye-windows-x64` artifact. Extract the ZIP, then run `bakenye.exe` from the extracted folder. Keep the other DLL and data files beside the executable.

This is an unsigned Windows test build, not an installer. Windows may show a SmartScreen warning because the executable is not code-signed. The app uses the same Supabase project and authentication flow as the Android build. Create your account in the app, confirm the email from your inbox, then return to Bakenye and sign in. Never share your password or a service-role key.

Windows desktop builds require Windows 10/11 x64. The CI workflow compiles on a Windows runner; physical Windows testing is still required before distribution.


## Flutter learning administration

Active accounts with the `admin`, `super_admin`, or `historian` profile role see **Learning administration** in the Profile section. The dashboard can create course drafts, add lesson reading content, create multiple-choice exercises with answer keys stored separately, and publish or unpublish lessons and courses.

Publishing checks require each lesson to have at least one exercise and a private answer key, and require a course to contain at least one published lesson. Database RLS remains the authorization boundary; hiding the entry point in the UI is not treated as security.

Do not publish invented Lukenye material. Obtain speaker-verified wording, meanings and correct answers, then review and approve them before publishing.

## Demo content across the app

The Flutter app includes a local demo catalogue with two sample courses, three English-language sample lessons and interactive knowledge checks. Home links to the demo catalogue, the Learn tab exposes it alongside the live published catalogue, Heritage shows archive-entry templates, and Profile shows a clearly labelled sample overview.

Demo material is deliberately separate from the live Supabase learning tables. Completing a demo question does not submit a learning attempt, create a learner-progress row, award XP, or publish course content. The demo text demonstrates product behaviour only; it is not Lukenye vocabulary, a translation, or a claim about Bakenye history or cultural practice. Replace it with speaker-supplied and reviewed source material before treating content as authentic.


## Android release signing (Phase 4)

The Android workflow creates release APK and AAB artifacts on every validated change. Pull requests and non-main refs produce **unsigned validation artifacts** only. A push or manual run on `main` produces signed release artifacts only when all four GitHub Actions repository secrets are configured:

- `ANDROID_KEYSTORE_BASE64` — Base64 encoding of the upload keystore file.
- `ANDROID_KEYSTORE_PASSWORD` — keystore password.
- `ANDROID_KEY_ALIAS` — upload-key alias.
- `ANDROID_KEY_PASSWORD` — upload-key password.

Configure these in **GitHub → Settings → Secrets and variables → Actions**. Never commit the keystore or `android/key.properties`, and never send the keystore or passwords through chat. If an existing Play Console upload key is already in use, preserve it. If no key exists, generate it locally with `keytool`, keep an offline backup, and add the values as repository secrets.

The workflow explicitly removes Flutter's generated debug-key signing from release builds. If the signing secrets are missing, the artifacts are named `unsigned-validation`; they are not production releases and must not be uploaded to Google Play. When secrets are present, CI verifies the APK signature with `apksigner` and the AAB signature with `jarsigner` before labelling artifacts `signed-release`.

The generated Android application ID is checked as `org.bakenye.bakenye`. The app version must remain in `major.minor.patch+buildNumber` form. The app manifest permission audit currently allows only `android.permission.INTERNET`; any new permission requires an explicit review. Android and Windows workflows are configured to run together when either platform workflow or shared Flutter code changes.
