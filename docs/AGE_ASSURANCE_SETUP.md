# Age assurance and guardian consent

This implementation adds server-side age-band checks and a parent/legal-guardian email confirmation workflow for Bakenye accounts.

## Data minimization

- The client sends the date of birth to the authenticated `age-assurance` Edge Function.
- The function calculates the age band in UTC and does not persist the exact date of birth.
- The private `private.age_assurance` table stores only the user ID, age band, assurance status, consent timestamps and consent-notice version.
- Guardian email is used only to send the one-time consent email and is cleared immediately after successful delivery.
- Only a SHA-256 hash of the random one-time consent token is stored. The token expires after 72 hours and can be used once.
- The guardian confirmation page uses a GET to display a form and a POST to record consent, so email link scanners do not automatically consent.
- Guardian email and token hash are cleared after consent.
- Under-13 dates are rejected; no date of birth is stored.
- Community discovery, messaging, group participation and community reads require a verified age-assurance record. The database enforces this independently of Flutter UI state.

## Supabase Edge Function secrets

Set these secrets in the Supabase project before guardian email requests can be sent:

- `RESEND_API_KEY`: Resend API key for sending transactional consent email.
- `GUARDIAN_CONSENT_FROM_EMAIL`: sender address on a domain verified with Resend.
- `BAKENYE_PRIVACY_NOTICE_URL`: public HTTPS URL of the complete Bakenye privacy notice.

Example using the Supabase CLI (run locally; never paste secrets into chat or commit them):

```bash
supabase secrets set RESEND_API_KEY=... GUARDIAN_CONSENT_FROM_EMAIL=... BAKENYE_PRIVACY_NOTICE_URL=https://your-domain.example/privacy --project-ref mmkucjtoulveeowyiccv
```

Do not use a placeholder or unpublished privacy URL. The function intentionally refuses to send a guardian consent email until the HTTPS privacy notice is configured.

## Deployed functions

- `age-assurance` — authenticated function; GET returns the signed-in user's status, POST accepts date of birth and guardian email.
- `guardian-consent-confirm` — public one-time link endpoint; GET renders the guardian attestation form and POST records consent.

Both functions use the project service-role secret only on the server. The Flutter app uses its existing publishable key and the signed-in user's session.

## Important production gate

The current Flutter entry point is in Profile after account sign-up. That is useful for testing the backend flow, but it is **not sufficient for a production launch involving children**: Uganda's child-data consent requirement may require guardian consent before the child's account email and other account data are collected. Before enabling accounts for ages 13–17 in production, move the guardian step ahead of account creation and enforce it server-side (for example, with a configured Supabase Auth before-user-created hook or a controlled server-side signup flow). Do not treat a Flutter-only check as an authorization boundary.

The current date-of-birth input is self-declared, not independent identity verification. The app deliberately does not collect identity-document images, biometrics or government ID numbers. A privacy impact assessment and review by Ugandan privacy counsel/PDPO are still required before launch.

## Operational checks

- Verify Resend delivery and sender-domain authentication in a test environment.
- Test pending, approved, expired, reused-token and failed-email paths.
- Verify an unapproved account cannot discover members, send/receive messages, read existing conversations, join groups, or read group messages.
- Test age-group boundaries around the 13th, 16th and 18th birthdays, including leap-day dates.
- Decide and document retention/deletion handling for expired pending requests and account deletion.
- Do not change an already verified age group through self-service. The current backend rejects a different age band and requires a support/review process.


## Pre-signup consent gate — 22 Dec 2026

The Flutter registration flow now checks age **before it asks for the child's account email or password**.

### Flow

1. The registration screen sends the date of birth to the public `pre-signup-age-assurance` Edge Function. The date is evaluated in memory and is not persisted.
2. Under-13 requests are rejected.
3. Adults receive a 30-minute, one-time registration authorization after self-attesting to an adult date of birth.
4. For ages 13–17, the function emails the parent/legal guardian a one-time link. The child account does not yet exist and no child account email/password has been collected.
5. The guardian must open the link and submit an explicit attestation. A GET request alone does not record consent.
6. The Flutter app polls the request using a separate random registration token. After consent, the child may enter their own account email/password.
7. The Supabase Auth database trigger consumes the registration token in the same transaction that creates the Auth user, inserts the verified age band and consent evidence, creates the community profile, and removes the one-time token from user metadata.
8. A token cannot create more than one account. The database trigger rejects account creation without a valid token even if a client bypasses the Flutter screen.

### Supabase Auth hook

A Postgres Before User Created hook is available at:

- Function: `public.bakenye_before_user_created(jsonb)`
- Dashboard: Authentication → Hooks → Before User Created
- Select the Postgres function above and save.

The hook gives an early, clear rejection before user insertion. The database `auth.users` trigger is an additional fail-closed enforcement layer and still rejects unauthorized account creation if the dashboard hook has not yet been enabled.

Supabase documents this hook as available on Free and Pro plans: https://supabase.com/docs/guides/auth/auth-hooks/before-user-created-hook

### New Edge Functions

- `pre-signup-age-assurance` — public endpoint to start age assurance and poll the guardian-consent status. It does not create an Auth user.
- `guardian-pre-signup-confirm` — public one-time guardian confirmation page.

Both functions are active in the Bakenye Supabase project. They use the existing Resend and HTTPS privacy-notice secrets. Guardian email delivery remains unavailable until those secrets are configured.

### Security and privacy properties

- The pre-signup table is in the private schema with RLS enabled and no direct client access.
- Registration and guardian tokens are random, one-time bearer secrets; only SHA-256 hashes are stored.
- The app does not send the child's email or password until guardian consent is complete.
- The guardian email is sent but never persisted in the database.
- The exact date of birth is not stored.
- The guardian confirmation records the consent-notice version and timestamp.
- The database Auth trigger consumes the registration token atomically and removes it from Auth user metadata.
- Public/anonymous/authenticated roles cannot execute the privileged pre-signup RPCs.

### Verification completed

- SQL confirmed RLS is enabled on the private pre-signup table.
- SQL confirmed anon/authenticated cannot read the table or execute ticket-creation/status RPCs.
- SQL confirmed service_role can execute the private workflow RPCs.
- SQL confirmed supabase_auth_admin can execute the Before User Created hook, while ordinary clients cannot.
- SQL confirmed the Auth user-creation trigger is installed.
- A valid temporary adult ticket passed the hook validation; the test ticket was deleted.
- A temporary minor ticket transitioned from `pending_guardian` to `authorized` only after the consent RPC; the test record was deleted.
- A missing token was rejected by the Before User Created hook with HTTP 403 semantics.
- A direct `auth.users` insert without a registration token was rejected by the database trigger and no Auth user row was created.
- A complete successful Auth-user insert with a valid token still requires end-to-end testing through the Supabase Auth API; it has not yet been verified.

### Remaining launch conditions

- Enable the Before User Created hook in the Supabase Dashboard.
- Configure `RESEND_API_KEY`, `GUARDIAN_CONSENT_FROM_EMAIL`, and `BAKENYE_PRIVACY_NOTICE_URL` with real values.
- The current age declaration is self-reported. Email control plus a guardian attestation is not independent proof of legal guardianship or identity. Decide whether additional verification is proportionate after a DPIA and Ugandan legal review.
- Complete Flutter Android/Windows CI and real-device tests for adult, under-13, minor pending, guardian approved, expired token, reused token, and signup bypass attempts.
- Existing accounts created before this gate need a separate migration/re-consent plan. They are not retroactively made pre-consented by this workflow.


### Abuse prevention

The public pre-signup endpoint uses short-lived keyed HMAC fingerprints for rate limiting. It does not store raw IP addresses or guardian email addresses. The database enforces up to five requests per IP fingerprint per hour and up to three requests per guardian-email fingerprint per hour. Fingerprint rows expire after one hour and are cleaned on subsequent requests.


Guardian confirmation links carry the random token in the URL fragment rather than the query string. Browsers do not send URL fragments in the HTTP request, so the token is not exposed in the Edge Function request URL or ordinary access logs. The consent page moves the token into the POST body, removes it from the address bar, and sets no-referrer, no-store and restrictive content-security headers.
