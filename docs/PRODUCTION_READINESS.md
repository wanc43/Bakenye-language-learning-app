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


## Uganda-specific privacy and child-safety requirements (legal review required)

The app is intended for ages 13–25. Under Uganda's Children Act, a child is a person below 18. The Data Protection and Privacy Act, Cap. 97, section 8 says personal data relating to a child may not be collected or processed unless prior consent is obtained from a parent/guardian (or another statutory exception applies). Do not assume that a self-selected age band or an ordinary checkbox is sufficient parental consent.

The Data Protection and Privacy Regulations, 2021, regulation 11 requires a system to ascertain the age of people whose personal data is collected, processed or stored and, where it relates to a child, a way of obtaining parent/legal guardian consent where necessary. Regulation 12 requires a data-protection impact assessment before high-risk processing. A youth social/community product with profiles, direct messages, groups, reports and presence should receive a formal DPIA and Ugandan legal review before enabling these features for minors.

Other relevant obligations to resolve with Ugandan counsel and the PDPO:
- Register the data controller/processor/collector with the Personal Data Protection Office as required by section 29 and regulation 15, unless a valid exemption applies.
- Appoint/identify the responsible data protection officer where required; prepare privacy notices describing data categories, purposes, recipients, retention, rights and contact details.
- Establish a documented retention schedule and securely delete or de-identify data when retention expires.
- Review cross-border storage/processing. Section 19 requires adequate protection in the destination country or the data subject's consent.
- Maintain technical and organisational safeguards and a breach-response process, including the statutory notification requirements.
- Determine whether the app's Google Play target-audience declaration and Families Policy obligations apply to the final design and marketing. Do not select age bands simply to avoid the Families Policy.

Primary sources:
- Uganda Children Act, section 2 (child = below 18): https://ulii.org/sw/akn/ug/act/statute/1996/6/eng%402024-08-16
- Uganda Data Protection and Privacy Act, Cap. 97, especially sections 8, 13, 18–23 and 29: https://ulii.org/en/akn/ug/act/2019/9/eng%402023-12-31
- Uganda Data Protection and Privacy Regulations, 2021, regulations 11, 12 and 15: https://pdpo.go.ug/media/2022/03/Data_Protection_and_Privacy_Regulations-2021.pdf
- PDPO registration guidance: https://pdpo.go.ug/media//2022/01/20102021105143-Registration_Classification_and_Guidance_Notes.pdf
- Google Play Families Policy and target-audience guidance: https://support.google.com/googleplay/android-developer/answer/9893335 and https://support.google.com/googleplay/android-developer/answer/9867159
- Google Play account deletion requirement: https://support.google.com/googleplay/android-developer/answer/13327111

### Age and guardian-consent product decision

Current age groups are self-declared, and under-18 accounts can exist. This is not sufficient evidence of compliance with Uganda's age-ascertainment and prior guardian-consent requirements. Before release, implement and test:
1. A neutral, age-appropriate age-assurance flow that does not encourage users to misstate their age and collects only what is necessary.
2. A guardian-consent workflow for under-18 users, including verifiable guardian authorization, recorded consent scope/time/version, withdrawal and re-consent handling. The exact verification method must be approved by Ugandan counsel and designed to minimize sensitive data.
3. Server-side enforcement that prevents collection/processing and access to the relevant account features until required consent is recorded; a client-only age gate is insufficient.
4. A DPIA and safeguarding review covering minors' discoverability, direct messages, group chat, adult presence, reports, moderator access and retention.

If the guardian-consent and age-assurance system is not ready, do not open account-based features to under-18 users. This is a launch restriction, not a substitute for legal review of the remaining processing.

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


### Additional release blockers confirmed from Flutter source inspection

- The signed-in Account page has no in-app account deletion request path. Google Play requires an in-app path to request deletion when an app allows account creation, plus a web resource for deletion requests. Implement this through a secure server-side deletion workflow (including Auth identity, profiles, learning records, messages/reports according to the retention/legal policy, and Storage objects) before Play submission.
- The current Account page's privacy dialog is only a short informational message, not a complete privacy notice. It must be replaced by an approved, publicly accessible privacy policy and the app must link to it.
- The current Help & Support UI says users should contact project maintainers and that an official support channel is not yet established. A real monitored support contact must be supplied before release.
- The privacy dialog currently contains legacy wording that says community discussions are moderated before publication and private messaging is unavailable. That wording must be reconciled with the currently implemented messaging/community features before any public build. Do not publish the current dialog as the app's privacy notice.

## Release rule

Do not label a build production-ready or publish it publicly until every mandatory gate applicable to the first release is checked, evidence is recorded, and a release candidate passes the signed-build and real-device test plan. A passing CI build alone is insufficient.


## Age assurance implementation update — 22 Dec 2026

Implemented on `feat/flutter-app-integration`:

- Added a private `private.age_assurance` table with RLS enabled and no direct `anon` or `authenticated` table access.
- Added authenticated `age-assurance` and public one-time `guardian-consent-confirm` Edge Functions.
- Date of birth is evaluated server-side and is not stored. Only the age band and consent evidence are retained.
- Guardian consent requires an explicit form POST; the GET link only renders the form to prevent email security scanners from recording consent.
- Guardian email is cleared after successful delivery; the raw one-time token is never stored, only its SHA-256 hash.
- Age-band fields on community profiles are no longer client-writable.
- Server-side triggers and RLS now gate community discovery, messaging, groups, community reads and account-linked learning progress on completed age assurance.
- Existing accounts without an age-assurance record are denied access to those account-linked features until they complete the age check.
- Flutter Profile now includes an age-assurance onboarding page and status view.

Deployment verification:
- Both Edge Functions are ACTIVE. `age-assurance` has JWT verification enabled; `guardian-consent-confirm` is a public link endpoint that validates a single-use token.
- SQL checks confirmed the private age-assurance table is inaccessible to anon/authenticated, service-role-only RPC grants are in place, and the community guard triggers are installed.
- Android and Windows CI runs for the current branch are queued; build/test success is not yet confirmed.

Remaining blockers:
- Configure Supabase Edge Function secrets: `RESEND_API_KEY`, `GUARDIAN_CONSENT_FROM_EMAIL`, and `BAKENYE_PRIVACY_NOTICE_URL`. No guardian email is sent until a real HTTPS privacy notice and verified sender are configured.
- The current onboarding entry is after Auth sign-up. This is not yet a compliant pre-collection guardian-consent gate for children. Before production use by 13–17-year-olds, move consent ahead of account creation and enforce it with a configured Supabase Auth before-user-created hook or a controlled server-side sign-up flow. A Flutter-only check is not sufficient.
- Date of birth is self-declared; this is not independent identity verification.
- Complete a DPIA, retention schedule, account-deletion integration and Ugandan privacy counsel/PDPO review.
- Test the age-group boundaries, email delivery, expiry/reuse, existing-account lockout and RLS/trigger denials with dedicated test accounts.


## Pre-signup age and guardian consent gate — 22 Dec 2026

Further implementation now moves age assurance ahead of account creation:

- Flutter registration collects age information before showing the account email/password fields.
- For 13–17-year-olds, the guardian must confirm before the child can proceed to create an Auth account.
- A one-time, short-lived registration token is issued after adult self-attestation or guardian consent.
- The `auth.users` insert trigger validates and atomically consumes the token, creates the age-assurance record and member profile, and removes the token from user metadata.
- A missing, expired, or already-consumed token causes the Auth user insert transaction to fail. This remains a server-side barrier even before the optional Before User Created hook is enabled.
- The Postgres Before User Created hook `public.bakenye_before_user_created(jsonb)` is ready and grants are restricted to `supabase_auth_admin`. It still needs to be enabled in Authentication → Hooks in the Supabase Dashboard for early rejection and a clearer signup error.
- The pre-signup and guardian confirmation Edge Functions are deployed and active.
- SQL verification confirmed private-table isolation, role grants, valid-ticket acceptance, missing-token rejection, guardian-consent state transition, and the Auth trigger installation.

Remaining:
- Enable the Before User Created hook in Supabase Dashboard.
- Configure Resend sender/API key and the published privacy notice URL.
- Test the entire flow on Android and Windows; current CI results must be checked after the latest Flutter changes.
- The age declaration remains self-reported. Email control and guardian attestation do not independently prove identity or legal guardianship.
- Existing accounts predate this gate and need a separately designed consent/re-consent path.


Additional hardening:
- Added short-lived HMAC rate-limit fingerprints for pre-signup requests: five requests per IP fingerprint/hour and three per guardian-email fingerprint/hour. Raw IP and guardian email are not stored in the rate-limit table.
- Added a GitHub Actions Deno type-check workflow for the four age-assurance Edge Functions. Its latest run is pending.
- The registration authorization trigger rejects an Auth user insert without a valid one-time ticket; a direct SQL bypass attempt was rejected and no user row was created.

## Release verification milestone — 23 Dec 2026

### Automated CI — verified on commit `1df6354a585f6cbd2bf85dbc6327f7b0bbcb8053`

- [x] Android Flutter verification/build workflow passed.
- [x] Windows Flutter verification/build workflow passed.
- [x] Deno type-check passed for all four age-assurance Edge Functions.
- [x] Deno CI now uses `--node-modules-dir=auto` so npm dependencies such as the pinned Supabase JS client are installed during checks.

### Registration security — partial verification

- [x] Confirmed the `auth.users` pre-signup authorization trigger is installed.
- [x] Confirmed the Before User Created hook function exists and rejects missing, malformed, expired or invalid authorization tickets.
- [x] Repeated an unauthorized direct Auth-user insert probe; the insert was rejected and the Auth-user count remained unchanged.
- [x] Confirmed the private pre-signup authorization and rate-limit tables exist.
- [ ] Complete a real adult signup through the Supabase Auth API, including email confirmation and subsequent sign-in.
- [ ] Complete a guardian email delivery, explicit consent, app status refresh and minor signup using separate test accounts.
- [ ] Verify the Auth Before User Created hook is enabled in the Supabase Dashboard. Its database function exists, but dashboard activation is not observable through the database checks.
- [ ] Verify Resend sender/API key and the published HTTPS privacy-notice URL are configured. Secret values cannot be read back for verification.

### Account deletion and privacy — not yet release-ready

- [ ] No in-app account-deletion request flow, deletion endpoint or deletion-request table currently exists.
- [ ] Define and document retention/deletion treatment for direct messages, group messages, safety reports, user-created groups, moderation records, learning progress and stored media before implementing destructive deletion.
- [ ] Implement authenticated, server-side account deletion with session revocation, ownership handling, Storage cleanup and auditable completion.
- [ ] Test deletion with disposable accounts and verify both deletion and any explicitly approved retained/de-identified records.
- [ ] Publish the complete privacy notice and a web-based account-deletion request resource; the current in-app privacy summary is not a substitute.
- [ ] Enable leaked-password protection in Supabase Auth.
- [ ] Complete the privacy/DPIA, safeguarding and Ugandan legal review before public release.

Do not treat the successful CI checks or the unauthorized-insert probe as evidence that the full registration or account-deletion journeys have passed. Those end-to-end tests remain outstanding.
