# Supabase learning schema migration reconciliation

## Why this document exists

The Flutter client in this branch connects to the existing Supabase project. The deployed learning schema is present, but the SQL files currently held on the older feature branch do not reproduce that deployed schema. Do not apply those older files to production.

This is an audit note, not an executable migration.

## Deployed migration history observed

Project: `mmkucjtoulveeowyiccv` (region `eu-west-1`)

The remote migration history currently reports:

| Version | Name |
| --- | --- |
| `20261221175249` | `learning_mvp_foundation` |
| `20261221202022` | `20261221190000_flutter_learning_engine_foundation` |
| `20261221202032` | `20261221190500_idempotent_attempts_and_streaks` |
| `20261221203211` | `enable_rls_learning_attempt_requests` |

These are the remote version identifiers. The migration history table records versions and names, not the original SQL text.

## Deployed Flutter learning tables

The following tables and columns were read from the live database catalog:

- `public.learning_courses`: id, slug, title, description, language_code, level, status, sort_order, created_by, published_at, created_at, updated_at.
- `public.learning_lessons`: id, course_id, slug, title, summary, lesson_order, estimated_minutes, xp_reward, content, status, created_by, published_at, created_at, updated_at.
- `public.learning_exercises`: id, lesson_id, exercise_order, exercise_type, prompt, options, explanation, points, created_at.
- `public.learning_answer_keys`: exercise_id, correct_answer, updated_at.
- `public.learning_progress`: user_id, lesson_id, best_score, attempts_count, xp_earned, completed_at, last_attempt_at, updated_at.
- `public.learning_attempts`: id, user_id, lesson_id, score, correct_count, question_count, xp_awarded, submitted_at.
- `bakenye_learning_private.learning_attempt_requests`: user_id, request_id, lesson_id, answers, result, created_at.

Other legacy learning tables also exist in the project: `learning_paths`, `learning_modules`, `lessons`, `exercises`, `exercise_options`, `exercise_answer_keys`, and `lesson_progress`. They must not be dropped as part of the Flutter delivery.

## Relevant deployed RPCs

- `public.submit_learning_attempt_idempotent(p_lesson_id uuid, p_answers jsonb, p_request_id uuid)`
- `public.submit_learning_attempt(p_lesson_id uuid, p_answers jsonb)`
- `public.get_my_learning_streak()`
- `public.is_learning_editor()`

The submission wrappers delegate to implementation functions in the private schema. The answer-key table is not queried by the mobile client; scoring is performed server-side.

## Confirmed access-control shape

- RLS is enabled on the Flutter learning tables and private request table.
- Published course/lesson/exercise read policies use `status = 'published'`; editor access is also allowed by the policy helper.
- Learner progress and attempts are scoped to the authenticated user's own `user_id`.
- The idempotency request table is in a private schema and is not exposed for direct learner reads.
- `learning_answer_keys` is restricted by the editor predicate; the app does not read it directly.

## Mismatch with the old Git branch

The old feature branch contains legacy migration files defining a different `is_published`/path-based learning model. Those files do not match the deployed `status`/course-based Flutter learning model above. They are intentionally excluded from this independent Flutter branch.

## Required follow-up before migration automation

1. Recover or regenerate the full deployed DDL, including constraints, indexes, triggers, grants, policies, private-schema functions, and function ACLs.
2. Preserve the four deployed version identifiers exactly when restoring their source files, so local and remote migration history can be compared correctly.
3. Test the recovered migration set against a fresh Supabase development database or isolated branch.
4. Only after that validation should any migration be considered for production. No production migration has been applied as part of this work.

For Supabase CLI v3, database commands target the local stack by default; explicitly select the remote project with `--remote=<project-ref>` when intentionally pulling from a hosted project. See the [CLI v3 migration guide](https://supabase.com/docs/guides/local-development/cli/migrating-to-v3).

## Additional catalog verification

The live catalog also confirms these important details:

- The idempotency primary key is `(user_id, request_id)`; it prevents duplicate processing for the same learner/request pair.
- Attempts and progress have learner ownership foreign keys and score/count checks; lessons and courses use cascading relationships.
- Exercises are unique by `(lesson_id, exercise_order)`; lessons are unique by `(course_id, lesson_order)` and `(course_id, slug)`.
- The attempt submission implementation and idempotent wrapper are `SECURITY DEFINER` functions in the private schema with an empty `search_path`. Their execute ACLs are restricted to authenticated users and the database owner. The public wrappers are invoker functions; anonymous execution is not granted for submission.
- The server calculates scores from answer keys and awards first-completion XP only when the score reaches 70%. The app sends answers but never receives answer keys.
- The streak RPC uses the `Africa/Kampala` calendar date, matching the project's operating timezone.
- No triggers were returned for the Flutter learning tables in the catalog query.
- The Supabase security issue check completed and returned no warning-level security findings at the time of review.

These details are recorded to guide reconstruction. They are not a substitute for a full schema dump and must be verified again against a fresh database before a restored migration set is accepted.
