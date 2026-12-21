# Bakenye Android release checklist

Status: **NOT READY FOR PUBLIC RELEASE**

This checklist separates automated code verification from deployment, device testing and operational readiness. A checked CI item must be backed by a successful run for the exact release commit.

## Automated verification

- [x] Flutter static analysis passed in CI for the M8 source commit.
- [x] Flutter widget tests passed in CI for the M8 source commit.
- [x] Android debug APK compiled in CI for the M8 source commit.
- [x] Debug APK artifact uploaded and its SHA-256 recorded.
- [ ] Re-run all Android CI gates against the final release candidate commit.
- [ ] Add integration tests for sign-up, sign-in, sign-out, published catalogue loading, attempt submission and progress refresh against a dedicated Bakenye test project.

## Backend and security

- [x] Identify the active Supabase project in the Bakenye organization (ref: `mmkucjtoulveeowyiccv`, region `eu-west-1`). Confirm it remains the intended production project before public launch; never use Scholink credentials or project IDs.
- [ ] Reconcile the existing `learning_paths` / `learning_modules` schema with the Flutter contract (`learning_courses`, `learning_lessons`, `learning_exercises`, `learning_progress`) using an additive migration; do not drop or rewrite existing tables.
- [ ] Review the complete migration sequence and backup/rollback plan.
- [ ] Revoke public/anonymous execution of the flagged `public.rls_auto_enable()` SECURITY DEFINER event-trigger function.
- [ ] Apply migrations to a non-production Bakenye staging project only after explicit approval.
- [ ] Verify anonymous users can read only published courses, lessons and exercises.
- [ ] Verify authenticated learners can read only their own progress and attempts.
- [ ] Verify answer keys and private idempotency records are inaccessible through the Data API.
- [ ] Verify editor authorization and publishing workflow with separate learner and editor accounts.
- [ ] Verify idempotent retry behaviour, request-ID payload mismatch rejection, and streak calculation.
- [ ] Configure authentication email confirmation, password recovery, redirect URLs and abuse protections.
- [ ] Confirm backups, monitoring, rate limits and incident recovery procedures.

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

Do not describe Bakenye as production-ready or publish it publicly until all mandatory backend, physical-device, content, privacy and signed-release items are complete. A green CI run proves only the checks that CI actually executed.
