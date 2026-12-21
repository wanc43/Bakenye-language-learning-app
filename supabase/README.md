# Supabase migration history

The SQL files in `migrations/` are recovered snapshots of the four migrations already recorded in the live Bakenye Supabase project (`mmkucjtoulveeowyiccv`).

They were reconstructed from `supabase_migrations.schema_migrations`, preserving the exact applied SQL and original migration versions:

| Version | Migration |
| --- | --- |
| `20261221175249` | `learning_mvp_foundation` |
| `20261221202022` | `20261221190000_flutter_learning_engine_foundation` |
| `20261221202032` | `20261221190500_idempotent_attempts_and_streaks` |
| `20261221203211` | `enable_rls_learning_attempt_requests` |

## Important

- These files document migrations that are **already applied** to the live project. Do not execute their SQL manually against that project.
- Keep the numeric versions unchanged. Supabase CLI migration history is version-based; verify local/remote migration status before any `db push`.
- The first migration establishes the original learning foundation. The next migration adds the Flutter learning engine alongside that existing schema. Do not replace or drop the original tables.
- The later migrations add idempotent attempt submission and Kampala-time streak calculation.
- Future database changes must be new, forward-only migrations. Review schema changes against the live database before deployment.
- No learner content is seeded here. Lukenye content must be sourced and reviewed by knowledgeable Bakenye speakers before publication.
