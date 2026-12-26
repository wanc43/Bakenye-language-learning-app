# Bakenye Android and Windows release checklist

Status: **NOT READY FOR PUBLIC RELEASE**\n\nPhase 4 began on 2026-12-26. Android release automation now distinguishes signed production artifacts from unsigned validation artifacts. A green build alone does not authorize distribution.

This checklist separates automated verification from authenticated integration, physical-device testing, language validation, privacy and store readiness. A green CI run proves only the checks it actually executed.

## Automated verification

- [x] Flutter static analysis, widget tests, Android release APK/AAB builds and Windows release/installer build passed on commit `42111cc29c13bb26d9e80c05e19030aad14c6cfb`.
- [x] Android workflow run 515 (APK and AAB artifacts) and Windows workflow run 399 (portable ZIP and `Bakenye-Setup.exe`) completed successfully.
- [x] Automated Supabase repository smoke tests cover published catalogue reads, the 25-lesson beginner scaffold, exercise availability and anonymous answer-key protection.
- [ ] Re-run all Android and Windows CI gates against the final release candidate after the next application-code change.\n- [ ] Confirm the Android workflow reports `signed-release` and uploads both signed APK and AAB artifacts; `unsigned-validation` artifacts are for CI only.\n- [ ] Verify the APK certificate with `apksigner` and the AAB signature with `jarsigner`; compare the upload certificate fingerprint with the Play Console upload key.
- [ ] Add authenticated end-to-end tests for sign-up, sign-in, sign-out, lesson attempt submission, server scoring, XP and progress refresh against a dedicated test account/project.
- [ ] Test idempotent retry after force-close, request-ID payload mismatch rejection and streak calculation with authenticated integration tests.

## Backend and security

- [x] Confirm the active Supabase project is Bakenye (`mmkucjtoulveeowyiccv`, `eu-west-1`). Never use Scholink credentials or project IDs.
- [x] Confirm learning tables, RPCs, RLS policies and additive migration history are deployed; legacy tables were not dropped or rewritten.
- [x] Restore the historical Bakenye Clips schema and consent migrations to source control.
- [x] Apply and verify migration `20261224115548_harden_video_clip_storage_delete`; the active Storage DELETE policy now blocks deletion of any object still referenced by a `video_clips` row.
- [x] Confirm course and lesson reads are limited to published content, exercises belong to published lessons/courses, learner progress is scoped to `auth.uid()`, and answer keys are not selected by the mobile client.
- [x] Confirm the idempotency request table has RLS enabled and no client SELECT policy/grant.
- [x] Enforce verified `18_plus` age assurance inside the SECURITY DEFINER lesson-scoring function before any attempt, progress or XP write (migration `20261225112415_require_adult_age_assurance_for_learning_submissions`; applied and verified in production; synthetic unverified identity rejected by the direct RPC negative test).
- [x] Confirm admin exercise SECURITY DEFINER RPCs check `auth.uid()` and `public.is_learning_editor()` before changes. Supabase advisors still flag these RPCs because authenticated users can invoke them; retain the server-side authorization checks and review them whenever the functions change.
- [ ] Review the remaining Supabase security advisor findings: leaked-password protection is disabled; two private-schema RLS informational notices should be documented as intentional or corrected if unnecessary.
- [ ] Enable and test leaked-password protection in Supabase Auth.
- [ ] Verify editor authorization and publishing workflow with separate learner and editor accounts.
- [ ] Configure and test email confirmation, password recovery, redirect URLs and abuse protections.
- [ ] Document and verify production backup/restore, rollback, monitoring, rate limits and incident recovery.
- [ ] Verify the confirmed 18–25 registration policy across Auth, database policies, community access and store declarations. Do not restore registration for ages 13–17 or introduce guardian-consent registration without an explicit product decision.

## Current learning content snapshot

Live database counts checked on 2026-12-24:

- 4 published courses total: 1 reviewed non-demo beginner scaffold and 3 demo courses.
- 34 published lessons total: 25 reviewed non-demo scaffold lessons and 9 demo lessons.
- 43 published exercises.
- 4 pronunciation entries, all labelled demo; no approved authentic Lukenye pronunciation entries were found.

The 25-lesson beginner scaffold uses English instruction and temporary Luganda reference examples. Luganda is not Lukenye. The non-demo status does not mean the target Lukenye vocabulary has been supplied or verified.

- [ ] Obtain authentic Lukenye vocabulary, meanings, example sentences and recordings from knowledgeable Bakenye speakers.
- [ ] Record source/provenance and reviewer approval for every language item.
- [ ] Replace temporary reference placeholders only after speaker review; do not invent Lukenye forms or recordings.
- [ ] Confirm public heritage articles, images, music and videos have publication permission.
- [ ] Ensure demo material is visibly labelled and never presented as verified Lukenye instruction.

## Physical-device and UX testing

- [ ] Install the current release candidate on at least one supported physical Android phone.
- [ ] Test a second screen size and Android version.
- [ ] Test guest browsing, published catalogue loading and empty/error states.
- [ ] Test account creation, email confirmation, sign-in, sign-out and password recovery.
- [ ] Complete a lesson as a signed-in learner; verify score, pass threshold, XP, progress refresh and next-lesson unlock.
- [ ] Submit a failed attempt and confirm the next lesson remains locked.
- [ ] Test slow, interrupted and restored network conditions.
- [ ] Force-close and relaunch with an unconfirmed attempt; confirm retry does not double-count.
- [ ] Test video playback, pause-on-navigation, uploads and moderation on Android and Windows.
- [ ] Test document upload, moderator approval and PDF/DOCX reading on Android and Windows.
- [ ] Check text scaling, contrast, screen-reader labels, keyboard navigation and touch target sizes.
- [ ] Test Windows installer upgrade and uninstall behaviour on a clean Windows 10/11 x64 machine.

## Privacy, legal and store distribution

- [ ] Publish a privacy policy explaining account data, progress storage, retention and deletion.
- [ ] Define and test the account/data deletion process.
- [ ] Complete age-appropriate design and safeguarding review for the confirmed adult 18–25 audience; registration for ages 13–17 and guardian-consent registration are out of scope.
- [ ] Complete Play Console data-safety declarations and content rating.
- [ ] Configure the four GitHub Actions repository secrets: `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, and `ANDROID_KEY_PASSWORD`. Never put these values in source control, issue comments, or chat.\n- [ ] If an upload key already exists, preserve and use it; do not generate a replacement casually. If no key exists, generate it locally with `keytool`, store a protected backup offline, and add the Base64 keystore plus passwords as GitHub Actions secrets.\n- [ ] Confirm generated `android/key.properties` and `android/app/release-keystore.jks` remain ignored and are never uploaded as CI artifacts.\n- [ ] Configure Android release signing securely; keep signing keys and service credentials out of source control.
- [ ] Build and verify a signed production AAB. Unsigned validation artifacts must never be uploaded to Play Console. The signed artifact is still an upload-key-signed candidate, not proof of store approval.
- [ ] Complete internal testing track review before public rollout.
- [ ] Code-sign the Windows installer before broad distribution.

## Release decision

Do not describe Bakenye as production-ready or publish it publicly until the outstanding authenticated workflow, physical-device, language, age-safety, privacy and signed-release items are complete.
