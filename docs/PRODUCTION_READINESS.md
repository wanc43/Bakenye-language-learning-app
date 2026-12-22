# Bakenye production-readiness gate

**Audit date:** 22 December 2026  
**Repository:** `wanc43/Bakenye-language-learning-app`  
**Branch audited:** `feat/flutter-app-integration`  
**Audited commit:** `9e513f2750893c27aad5f5493889cd97143543f3`

## Release decision

**NOT APPROVED FOR PUBLIC PRODUCTION RELEASE.** The Flutter Android and Windows CI builds pass, and the Supabase backend contains the core learning and community schema. Build success is not a production sign-off. The gates below remain open.

## Verified in this audit

- Latest Android CI run completed successfully: Flutter analysis, widget tests, debug APK build and artifact upload.
- Latest Windows CI run completed successfully: Flutter analysis, widget tests, Windows release build, packaging and artifact upload.
- Android artifact is a **debug APK**, not a signed Play Store release.
- A tag/manual Android release workflow has been added. It requires four protected signing secrets, enforces a committed dependency lockfile and verifies the AAB signature. It has not yet been executed because signing credentials and the committed lockfile are not yet confirmed.
- Windows artifact is a packaged release build, but no code-signing verification was performed.
- Supabase Security Advisor: no critical security finding returned. One warning remains: leaked-password protection is disabled. One informational finding concerns an RLS-enabled table in the private learning schema with no policies.
- Supabase Performance Advisor reports 25 RLS initialization-plan findings and 36 multiple-permissive-policy findings. These are performance/maintainability warnings; each policy set needs review before optimization to avoid changing access semantics.
- Live content counts: 3 published demo courses, 9 published demo lessons, 18 exercises; all published courses and lessons are demo records, with zero non-demo published courses/lessons. There are 0 published news items, 1 published cultural record and 0 public groups.
- Storage buckets `community-videos` and `cultural-media` are private.
- Follow-up backend hardening fixed a group join-request RLS predicate that incorrectly compared a group's ID to itself instead of the requested group ID. The corrected policy was applied to Supabase and committed as migration `20261222200258_fix_group_join_request_membership_scope.sql`; a catalog check confirmed the corrected group-scoped predicate and removal of the tautology.
- Age bands are self-declared. They are not verified age assurance.
- In-app notifications exist; external push notifications (FCM/APNs) are not implemented.

## Mandatory launch gates

### 1. Backend security and account protection
- [ ] In Supabase Auth settings, enable leaked-password protection.
- [ ] Confirm email confirmation, password reset, OTP expiry (1 hour or less), SMTP sender/domain, redirect allow-list and abuse/rate limits.
- [ ] In Supabase Realtime settings, disable **Allow public access**. Verify every app channel uses private-channel authorization after this setting is changed.
- [ ] Review every exposed table, view, RPC and Storage policy for least privilege. Keep service-role/secret keys out of the Flutter binary.
- [ ] Review the 36 multiple-permissive-policy findings for unintended OR-widening, and optimize the 25 RLS initplan findings only after preserving exact policy semantics.
- [ ] Decide retention/deletion rules for accounts, messages, reports, media and learning attempts; test account deletion and data export.
- [ ] Verify backups/PITR, restore procedure, database network/SSL settings and incident access controls.

### 2. Child and teen safety
- [ ] Obtain a qualified Uganda privacy/legal review for the app's intended 13–25 audience, including applicable child-data and consent requirements.
- [ ] Decide and implement an appropriate age-assurance and guardian-consent process. Current age-band selection is self-declared and must not be described as verified.
- [ ] Test cross-age isolation, block/report enforcement, moderator escalation, abusive-content handling and administrator permissions with separate test accounts.
- [ ] Publish clear community rules, safety contact details, moderation SLAs and an escalation/incident process.

### 3. Authentic product content
- [ ] Replace demo learning records with authentic Lukenye curriculum approved by knowledgeable Bakenye speakers.
- [ ] Have vocabulary, spelling, meanings, example sentences, audio and cultural material independently reviewed and permissioned.
- [ ] Publish the initial news and community content needed for the four product pillars, or clearly stage those features out of the first release.
- [ ] Verify every cultural/media item has contributor consent, source attribution, access level and takedown path.

### 4. Mobile release engineering
- [ ] Commit and maintain the intended Android application ID, minimum/target SDK, permissions, app links and native platform configuration; CI currently generates the Android platform during builds.
- [ ] Create and securely back up a production Android signing key. Configure GitHub Actions secrets; never commit keystores or passwords.
- [ ] Build a signed Android App Bundle (AAB), verify its signature, enroll in Play App Signing and complete internal/closed-track testing.
- [ ] Set a deliberate semantic version and monotonically increasing build number; current pubspec version is 0.1.0+1.
- [ ] Add app icon, launch/splash assets, store screenshots, content rating, privacy policy URL and Play Data safety declarations.
- [ ] Decide Windows support separately: sign the executable/installer and publish a proper installer if Windows is a supported production platform.

### 5. Quality, operations and support
- [ ] Add integration tests against a staging Supabase project for registration, confirmation, recovery, learning submissions, messaging, requests, blocking, reports, group membership, notifications and RLS boundaries.
- [ ] Run physical-device testing across supported Android versions, low-memory devices, slow/unstable networks, accessibility settings and screen sizes.
- [ ] Add crash/error monitoring, privacy-conscious analytics, backend alerts, support contact and incident response.
- [ ] Test upgrade paths, session expiry, offline retry, backup restore and rollback before public release.
- [ ] If external push notifications are required, implement and test FCM/APNs, token lifecycle and opt-in controls.

## Current manual actions

1. Supabase Dashboard → Realtime → Settings → turn off **Allow public access**.
2. Supabase Dashboard → Authentication → password/security settings → enable leaked-password protection.
3. Supply a production Android keystore and credentials through protected GitHub Actions secrets before a signed release workflow can be enabled.
4. Provide the final privacy policy/support URLs and confirm the intended first-release platforms.

## Release rule

Do not label a build production-ready or publish it publicly until every mandatory gate applicable to the first release is checked, evidence is recorded, and a release candidate passes the signed-build and real-device test plan. A passing CI build alone is insufficient.
