# Bakenye Android release checklist

Status: **NOT READY FOR PUBLIC RELEASE**

This checklist separates automated code verification from deployment, device testing and operational readiness. A green CI run proves only the checks it actually executed.

## Automated verification

- [x] Flutter static analysis passed on commit `5261e6f8079493d55d1e2b6a7f22d8c299300435` (GitHub Actions run 50905484437).
- [x] Flutter widget tests passed on the same commit.
- [x] Android debug APK compiled on the same commit.
- [x] Debug APK artifact uploaded: `bakenye-android-debug-apk`; SHA-256 `d0201060e264e040a8ef5e4df02228f72fa1ffed1cbf3d50786de25f3bfe2476`.
- [ ] Re-run all Android CI gates against the final release candidate commit.
- [ ] Add integration tests for sign-up, sign-in, sign-out, published catalogue loading, attempt submission and progress refresh against a dedicated Bakenye test project.

## Backend and security

- [x] Identify the active Supabase project in the Bakenye organization (ref: `mmkucjtoulveeowyiccv`, region `eu-west-1`). Confirm it remains the intended production project before public launch; never use Scholink credentials or project IDs.
- [x] Confirm the Flutter learning tables and RPCs are deployed by the additive migration sequence. Existing legacy tables were not dropped or rewritten.
- [x] Recover the complete applied migration sequence from `supabase_migrations.schema_migrations` and restore the four versioned SQL files under `supabase/migrations/`.
- [x] Reconcile the recovered Flutter learning-engine schema with the live tables, RPCs and RLS policies; no destructive changes were made.
- [ ] Document and verify a production backup/restore and rollback plan before future database changes.
- [x] Confirm RLS policies restrict course and lesson reads to published content, and exercise reads to exercises belonging to published lessons and courses.
- [x] Confirm learner progress and attempt SELECT policies are scoped to `auth.uid() = user_id`.
- [x] Confirm answer-key rows have an editor-only RLS policy; the mobile client does not select answer keys.
- [x] Confirm private idempotency records have RLS enabled and no client SELECT grant/policy.
- [x] Confirm `public.rls_auto_enable()` is a SECURITY DEFINER event-trigger function whose execute ACL is limited to `postgres` and `service_role`; anonymous and authenticated execute privileges are absent.
- [ ] Verify editor authorization and publishing workflow with separate learner and editor accounts.
- [ ] Exercise idempotent retry behaviour, request-ID payload mismatch rejection, and streak calculation using authenticated integration tests.
- [ ] Configure and test authentication email confirmation, password recovery, redirect URLs and abuse protections.
- [ ] Confirm backups, monitoring, rate limits and incident recovery procedures.
- [ ] Add verified course, lesson and exercise content. The learning tables currently contain no published learning rows.

## Physical-device and UX testing

- [ ] Install the release candidate on at least one supported physical Android phone.
- [ ] Test on a second screen size / Android version.
- [ ] Test guest browsing and empty catalogue states.
- [ ] Test account creation, email confirmation, sign-in, sign-out and password recovery.
- [ ] Test slow, interrupted and restored network conditions.
- [ ] Force-close and relaunch with an unconfirmed attempt; confirm retry does not double-count.
- [ ] Verify unsupported exercise formats cannot be submitted.
- [ ] Check text scaling, contrast, screen-reader labels, keyboard navigation and touch target sizes.
- [ ] Check app startup, navigation, loading, error and empty states.

## Content and governance

- [ ] Obtain authentic Lukenye vocabulary, meanings, examples and pronunciation recordings from knowledgeable Bakenye speakers.
- [ ] Record reviewer approval and source/provenance for each language item.
- [ ] Confirm all public heritage articles and images have publication permission.
- [ ] Confirm only authorized administrators can create and publish learning material.
- [ ] Ensure no demonstration content is presented as verified Lukenye instruction.

## Privacy, legal and store distribution

- [ ] Publish a privacy policy explaining account data, progress storage, retention and deletion.
- [ ] Define a contact and process for account/data deletion requests.
- [ ] Review age-appropriate design and safeguarding for the intended 13–25 audience.
- [ ] Complete Play Console data-safety declarations and content rating.
- [ ] Configure Android release signing securely; keep signing keys and service credentials out of source control.
- [ ] Build and verify a signed release bundle (AAB), not only a debug APK.
- [ ] Complete internal testing track review before public rollout.

## Release decision

Do not describe Bakenye as production-ready or publish it publicly until all mandatory backend, physical-device, content, privacy and signed-release items are complete. Authenticated integration tests and physical-device verification are still outstanding.
