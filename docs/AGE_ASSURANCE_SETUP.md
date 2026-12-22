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
