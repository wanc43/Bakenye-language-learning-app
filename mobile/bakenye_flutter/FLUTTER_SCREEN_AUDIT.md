# Flutter screen and capability audit

Audit target: `mobile/bakenye_flutter` on `fix/adult-auth-navigation`.

This is a source-level audit. It does not claim physical-device usability, production load performance, or end-to-end backend verification.

## Screen inventory

| Area | Current implementation | Audit result / gap |
|---|---|---|
| Home | Static landing/dashboard in `lib/main.dart`; shortcuts navigate to app sections. | Present, but content is mostly hard-coded rather than personalized or live. |
| Learn | Published course, lesson, exercise and game-challenge views; server-side scoring/progress/streak RPCs; Course Manager for admins. | Live Supabase inspection found 3 courses and 9 published lessons. The protected Course Manager now creates/edits courses, lessons and multiple-choice exercises. A separate `LearningDashboardPage` implementation exists but is not wired into current shell navigation. |
| Vocabulary & pronunciation | Vocabulary entries loaded from `learning_pronunciation_entries`; audio playback. | Reachable through Explore, not a primary destination. Authentic reviewed entries/audio are required before this feels complete. |
| Explore | Published cultural records, filtering, record detail, submissions, contributor verification. | Present; depends on approved archive records and storage access. |
| Lukenye music | Track list from `lukenye_music_tracks` and `learning_media_assets`; audio playback. | Present but nested under Explore rather than directly reachable from the main navigation. |
| Community | Announcements, events, community posts and reporting. | Basic moderated feed exists. No Flutter screens found for direct messaging, group conversations, member discovery or expiring statuses. |
| News | Reads published rows from `app_news`; article detail. | Read-only news feed exists. Admin publishing is in the Admin Console. |
| Videos | Approved clip feed, consent-confirmed member submissions, signed playback URLs. | Present; upload/playback and codec behaviour still need real-device testing. |
| Profile & account | Email/password auth, adult attestation at signup, sign-out, display-name edit, password reset, learning progress. | Basic account page exists. Rich member profiles and community discovery are not implemented in the Flutter UI. |
| Admin Console | Moderation, publishing, video review and Course Manager; access gated by active admin/super-admin profile role. | Course Manager is reachable from the Admin Console. Supabase RLS remains the enforcement boundary for course, lesson, exercise and private answer-key writes. |
| Offline learning | Published courses, lessons and learner-visible exercises cached locally; one-tap course download; pending attempts queued with an idempotency request ID and retried on reconnect, sign-in and app resume. | Learners can read cached lessons and complete cached exercises offline. Answer keys are never cached; scoring remains server-side. Signed media URLs are stripped from the offline cache and audio/video may require a connection. Device-level offline/reconnect testing remains outstanding. |

## Startup measurement

- Startup currently shows a branded loading screen while local preferences and Supabase initialize.
- Instrumentation logs the loading-screen first frame and, separately, the app-shell ready time.
- The latter is the useful startup metric; collect it from a physical Android device in profile/release mode over repeated cold launches.
- No trustworthy millisecond result is recorded in this source audit. A CI build or widget test is not a substitute for a device startup measurement.

## CI and test findings

- Flutter analysis passed in the latest observed CI run; it reported 63 info-level lints.
- The prior Android and Windows CI runs failed at the same widget test: it expected Community to be visible as a primary mobile destination after navigation was changed to put Community, News and Profile in the More sheet.
- The navigation test was updated to open More, verify those three destinations, and open Community. A subsequent CI run was queued for the test fix; its result must be checked before treating the suite as green.
- Build steps were skipped in the failing runs because the test step failed.

## Recommended implementation order

1. Close the mobile navigation test regression and get Android + Windows CI green.
2. Correct the palette and navigation structure; give Lukenye music a clear, intentional entry point and simplify Home.
3. Build the protected Course Manager and complete content caching/offline lesson sync.
4. Add member discovery, direct messaging, groups and expiring statuses with appropriate moderation/privacy controls.
5. Run physical-device tests: cold start, fresh adult account, slow connection, offline/reconnect, media upload/playback and account recovery.
