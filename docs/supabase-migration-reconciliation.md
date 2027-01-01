# Supabase migration reconciliation

**Production project:** `mmkucjtoulveeowyiccv`  
**Audit snapshot:** 2027-01-01  
**Production migration records:** 101  
**Restored canonical SQL files:** 101  
**Matched retained Git SQL sources:** 75  
**Restored from production SQL records:** 26  
**Unresolved source files:** 0  
**Final review status:** awaiting human approval; PR remains draft

## Status

This branch contains all 101 production migration SQL files. The 75 sources retained from Git branches matched the applied SQL after SQL-comment and whitespace normalization. Twenty-six files were restored from the exact statement text retained in `supabase_migrations.schema_migrations`: two previously missing files and 24 files whose Git copies differed from the applied production SQL.

Five local files whose prefixes did not match the production history were removed and replaced with correctly versioned filenames. The expected inventory is 101 files, 101 unique version prefixes, with no missing production versions, unexpected versions, or duplicate prefixes. The source inventory is reconciled against all 101 production migration records.

**The 101 recorded migration SQL sources are reconciled, but the original DDL for `public.admin_media_assets` is not present in the production migration history or retained PR #32.** The table was provisioned outside those 101 records. For isolated replay only, `supabase/tests/bootstrap_admin_media_assets.sql` recreates its pre-linking structure from the live catalog; the workflow inserts it as a clearly named test-only prerequisite after the foundation migration. This is a catalog-derived test baseline, not a recovered original migration and not a production migration. The clean replay and catalog audit have passed in the isolated CI environment. The original DDL for this pre-existing table remains unavailable; the fixture is explicitly a catalog-derived test baseline, not proof of the original provisioning history. Do not run `supabase db push`, `supabase migration repair`, or a production schema change based on this branch.

## Migrations restored from production history

The following 26 migration files now contain the SQL statement text recorded by Supabase for their applied production versions. The two previously missing sources were recovered; 24 additional Git copies were corrected after comparison showed they did not match the applied SQL.

| Production version | Recorded name | Recovery |
|---|---|---|
| 20261222071135 | `community_culture_news` | Restored from `supabase_migrations.schema_migrations.statements` |
| 20261222071519 | `fix_cultural_public_read_policy` | Restored from `supabase_migrations.schema_migrations.statements` |
| 20261222071545 | `fix_cultural_public_read_policy` | Restored from `supabase_migrations.schema_migrations.statements` |
| 20261222084458 | `transactional_cultural_submission_approval` | Restored from `supabase_migrations.schema_migrations.statements` |
| 20261222145648 | `cultural_media_and_contributor_verification` | Restored from `supabase_migrations.schema_migrations.statements` |
| 20261222150224 | `cultural_media_published_access` | Restored from `supabase_migrations.schema_migrations.statements` |
| 20261222162539 | `moderated_video_clips` | Restored from `supabase_migrations.schema_migrations.statements` |
| 20261222171954 | `member_profiles_privacy_age_safety` | Restored from `supabase_migrations.schema_migrations.statements` |
| 20261222182425 | `fix_group_membership_rls_and_admin_guard` | Restored from `supabase_migrations.schema_migrations.statements` |
| 20261222182435 | `conversation_profile_access_and_adult_presence` | Restored from `supabase_migrations.schema_migrations.statements` |
| 20261222182527 | `avoid_recursive_group_membership_policies` | Restored from `supabase_migrations.schema_migrations.statements` |
| 20261222182542 | `notifications_and_adult_presence_opt_in` | Restored from `supabase_migrations.schema_migrations.statements` |
| 20261222182646 | `tighten_chat_block_and_notification_access` | Restored from `supabase_migrations.schema_migrations.statements` |
| 20261222182852 | `enforce_messaging_discovery_and_group_age_safety` | Restored from `supabase_migrations.schema_migrations.statements` |
| 20261222183138 | `allow_age_cohort_group_member_directory` | Restored from `supabase_migrations.schema_migrations.statements` |
| 20261222183142 | `fix_same_group_member_profile_policy` | Restored from `supabase_migrations.schema_migrations.statements` |
| 20261222183247 | `authorize_private_realtime_channels` | Restored from `supabase_migrations.schema_migrations.statements` |
| 20261222183254 | `guard_private_group_channel_topic_cast` | Restored from `supabase_migrations.schema_migrations.statements` |
| 20261222183415 | `isolate_discovery_and_community_by_exact_age_group` | Restored from `supabase_migrations.schema_migrations.statements` |
| 20261222202218 | `age_assurance_and_guardian_consent` | Restored from `supabase_migrations.schema_migrations.statements` |
| 20261222202230 | `age_assurance_service_rpcs` | Restored from `supabase_migrations.schema_migrations.statements` |
| 20261222202447 | `gate_community_reads_on_age_assurance` | Restored from `supabase_migrations.schema_migrations.statements` |
| 20261222202526 | `minimize_guardian_contact_and_lock_verified_age` | Restored from `supabase_migrations.schema_migrations.statements` |
| 20261225113605 | `interactive_learning_exercises` | Restored from `supabase_migrations.schema_migrations.statements` |
| 20261227114959 | `member_profiles_discovery_and_private_avatars` | Restored from `supabase_migrations.schema_migrations.statements` |
| 20261227124827 | `admin_music_management` | Restored from `supabase_migrations.schema_migrations.statements` |

These files were not reverse-engineered from the current schema.

## Recovery inventory

The source column records the retained branch and original filename for Git-recovered migrations. For the two recovered production-history records, the source is the applied SQL statement text in `supabase_migrations.schema_migrations`. Where an original filename timestamp differed from the production version, the canonical filename uses the production version.

| Production version | Recorded migration name | Recovered source |
|---|---|---|
| 20261221175249 | `learning_mvp_foundation` | `main/20261221175249_learning_mvp_foundation.sql` |
| 20261221202022 | `20261221190000_flutter_learning_engine_foundation` | `main/20261221202022_20261221190000_flutter_learning_engine_foundation.sql` |
| 20261221202032 | `20261221190500_idempotent_attempts_and_streaks` | `main/20261221202032_20261221190500_idempotent_attempts_and_streaks.sql` |
| 20261221203211 | `enable_rls_learning_attempt_requests` | `main/20261221203211_enable_rls_learning_attempt_requests.sql` |
| 20261222052842 | `lukenye_music_catalogue` | `feat/flutter-app-integration/20261222000100_lukenye_music.sql` |
| 20261222060946 | `demo_learning_content` | `feat/flutter-app-integration/20261222000200_demo_learning_content.sql` |
| 20261222071135 | `community_culture_news` | Supabase recorded applied SQL (`statements`), restored to match the applied SQL |
| 20261222071519 | `fix_cultural_public_read_policy` | Supabase recorded applied SQL (`statements`), restored to match the applied SQL |
| 20261222071545 | `fix_cultural_public_read_policy` | Supabase recorded applied SQL (`statements`), restored to match the applied SQL |
| 20261222084458 | `transactional_cultural_submission_approval` | Supabase recorded applied SQL (`statements`), restored to match the applied SQL |
| 20261222145648 | `cultural_media_and_contributor_verification` | Supabase recorded applied SQL (`statements`), restored to match the applied SQL |
| 20261222145743 | `cultural_media_paths` | `feat/flutter-app-integration/20261222150000_cultural_media_paths.sql` |
| 20261222150224 | `cultural_media_published_access` | Supabase recorded applied SQL (`statements`), restored to match the applied SQL |
| 20261222150308 | `cultural_submission_access_level` | `feat/flutter-app-integration/20261222160000_cultural_submission_access_level.sql` |
| 20261222162539 | `moderated_video_clips` | Supabase recorded applied SQL (`statements`), restored to match the applied SQL |
| 20261222162740 | `video_clip_consent` | `main/20261222162740_video_clip_consent.sql` |
| 20261222171954 | `member_profiles_privacy_age_safety` | Supabase recorded applied SQL (`statements`), restored to match the applied SQL |
| 20261222172047 | `secure_member_profile_discovery` | `feat/flutter-app-integration/20261222172047_secure_member_profile_discovery.sql` |
| 20261222172130 | `member_profile_age_cohort_discovery` | `feat/flutter-app-integration/20261222172130_member_profile_age_cohort_discovery.sql` |
| 20261222172330 | `enforce_super_admin_role_hierarchy` | `feat/flutter-app-integration/20261222172330_enforce_super_admin_role_hierarchy.sql` |
| 20261222172356 | `restrict_profile_guard_function_execution` | `feat/flutter-app-integration/20261222172356_restrict_profile_guard_function_execution.sql` |
| 20261222182411 | `messaging_safety_and_managed_groups` | `feat/flutter-app-integration/20261222182411_messaging_safety_and_managed_groups.sql` |
| 20261222182425 | `fix_group_membership_rls_and_admin_guard` | Supabase recorded applied SQL (`statements`), restored to match the applied SQL |
| 20261222182435 | `conversation_profile_access_and_adult_presence` | Supabase recorded applied SQL (`statements`), restored to match the applied SQL |
| 20261222182527 | `avoid_recursive_group_membership_policies` | Supabase recorded applied SQL (`statements`), restored to match the applied SQL |
| 20261222182542 | `notifications_and_adult_presence_opt_in` | Supabase recorded applied SQL (`statements`), restored to match the applied SQL |
| 20261222182646 | `tighten_chat_block_and_notification_access` | Supabase recorded applied SQL (`statements`), restored to match the applied SQL |
| 20261222182821 | `restrict_adult_presence_to_presence_extension` | `feat/flutter-app-integration/20261222182821_restrict_adult_presence_to_presence_extension.sql` |
| 20261222182852 | `enforce_messaging_discovery_and_group_age_safety` | Supabase recorded applied SQL (`statements`), restored to match the applied SQL |
| 20261222183000 | `allow_group_join_request_resubmission_safely` | `feat/flutter-app-integration/20261222183000_allow_group_join_request_resubmission_safely.sql` |
| 20261222183037 | `fix_recipient_read_receipt_guard` | `feat/flutter-app-integration/20261222183037_fix_recipient_read_receipt_guard.sql` |
| 20261222183058 | `allow_adults_to_view_presence_without_sharing_their_own` | `feat/flutter-app-integration/20261222183058_allow_adults_to_view_presence_without_sharing_their_own.sql` |
| 20261222183138 | `allow_age_cohort_group_member_directory` | Supabase recorded applied SQL (`statements`), restored to match the applied SQL |
| 20261222183142 | `fix_same_group_member_profile_policy` | Supabase recorded applied SQL (`statements`), restored to match the applied SQL |
| 20261222183247 | `authorize_private_realtime_channels` | Supabase recorded applied SQL (`statements`), restored to match the applied SQL |
| 20261222183254 | `guard_private_group_channel_topic_cast` | Supabase recorded applied SQL (`statements`), restored to match the applied SQL |
| 20261222183330 | `use_private_age_lookup_for_presence_rpc` | `feat/flutter-app-integration/20261222183330_use_private_age_lookup_for_presence_rpc.sql` |
| 20261222183415 | `isolate_discovery_and_community_by_exact_age_group` | Supabase recorded applied SQL (`statements`), restored to match the applied SQL |
| 20261222200258 | `fix_group_join_request_membership_scope` | `feat/flutter-app-integration/20261222200258_fix_group_join_request_membership_scope.sql` |
| 20261222202218 | `age_assurance_and_guardian_consent` | Supabase recorded applied SQL (`statements`), restored to match the applied SQL |
| 20261222202230 | `age_assurance_service_rpcs` | Supabase recorded applied SQL (`statements`), restored to match the applied SQL |
| 20261222202447 | `gate_community_reads_on_age_assurance` | Supabase recorded applied SQL (`statements`), restored to match the applied SQL |
| 20261222202526 | `minimize_guardian_contact_and_lock_verified_age` | Supabase recorded applied SQL (`statements`), restored to match the applied SQL |
| 20261222202747 | `gate_learning_records_on_age_assurance` | `feat/flutter-app-integration/20261222203400_gate_learning_records_on_age_assurance.sql` |
| 20261222202838 | `rate_limit_guardian_consent_requests` | `feat/flutter-app-integration/20261222203500_rate_limit_guardian_consent_requests.sql` |
| 20261222204117 | `pre_signup_guardian_consent_and_auth_hook` | `feat/flutter-app-integration/20261222210000_pre_signup_guardian_consent_and_auth_hook.sql` |
| 20261222204120 | `fix_pre_signup_authorization_expiry` | `feat/flutter-app-integration/20261222210100_fix_pre_signup_authorization_expiry.sql` |
| 20261222204123 | `fix_pre_signup_member_profile_creation` | `feat/flutter-app-integration/20261222210200_fix_pre_signup_member_profile_creation.sql` |
| 20261222204126 | `rate_limit_pre_signup_age_assurance` | `feat/flutter-app-integration/20261222210300_rate_limit_pre_signup_age_assurance.sql` |
| 20261222204159 | `harden_signup_profile_defaults` | `feat/flutter-app-integration/20261222210400_harden_signup_profile_defaults.sql` |
| 20261222204334 | `expire_stale_pre_signup_authorizations` | `feat/flutter-app-integration/20261222210500_expire_stale_pre_signup_authorizations.sql` |
| 20261223151101 | `adult_only_registration_remove_guardian_consent` | `feat/task-5-community-social/20261223151101_adult_only_registration_remove_guardian_consent.sql` |
| 20261223151227 | `adult_attestation_cleanup_and_community_guard` | `feat/task-5-community-social/20261223151227_adult_attestation_cleanup_and_community_guard.sql` |
| 20261223211506 | `enforce_reviewed_learning_content` | `main/20261223211506_enforce_reviewed_learning_content.sql` |
| 20261223211517 | `remove_legacy_unreviewed_lesson_read_policy` | `main/20261223211517_remove_legacy_unreviewed_lesson_read_policy.sql` |
| 20261223211814 | `review_pronunciation_and_media_public_access` | `main/20261223211814_review_pronunciation_and_media_public_access.sql` |
| 20261223211943 | `enforce_speaker_reviewed_pronunciation_audio` | `main/20261223211943_enforce_speaker_reviewed_pronunciation_audio.sql` |
| 20261223212518 | `create_admin_learning_exercise_rpc` | `main/20261223212518_create_admin_learning_exercise_rpc.sql` |
| 20261223212705 | `complete_admin_learning_exercise_management` | `main/20261223212705_complete_admin_learning_exercise_management.sql` |
| 20261223223600 | `community_document_library` | `main/20261223223600_community_document_library.sql` |
| 20261223223614 | `community_document_policy_hardening` | `main/20261223223614_community_document_policy_hardening.sql` |
| 20261223224004 | `community_document_profile_display_name` | `main/20261223224004_community_document_profile_display_name.sql` |
| 20261223224129 | `community_document_consent` | `main/20261223224129_community_document_consent.sql` |
| 20261223224431 | `community_document_profile_precedence` | `main/20261223224431_community_document_profile_precedence.sql` |
| 20261223224948 | `private_vocabulary_audio` | `main/20261223224948_private_vocabulary_audio.sql` |
| 20261224000443 | `enforce_sequential_lesson_prerequisites` | `main/20261224000443_enforce_sequential_lesson_prerequisites.sql` |
| 20261224001255 | `flutter_collection_upload_notifications` | `main/20261224001255_flutter_collection_upload_notifications.sql` |
| 20261224001536 | `notify_published_learning_media` | `main/20261224001536_notify_published_learning_media.sql` |
| 20261224001621 | `extend_notification_types_for_published_content` | `main/20261224001621_extend_notification_types_for_published_content.sql` |
| 20261224002125 | `restore_collection_defaults_for_legacy_clients` | `main/20261224002125_restore_collection_defaults_for_legacy_clients.sql` |
| 20261224003635 | `allow_cultural_media_paths` | `main/20261224003635_allow_cultural_media_paths.sql` |
| 20261224003650 | `allow_cultural_media_docx` | `main/20261224003650_allow_cultural_media_docx.sql` |
| 20261224004108 | `allow_published_lesson_audio` | `main/20261224004108_allow_published_lesson_audio.sql` |
| 20261224115548 | `harden_video_clip_storage_delete` | `main/20261224115548_harden_video_clip_storage_delete.sql` |
| 20261225112415 | `require_adult_age_assurance_for_learning_submissions` | `main/20261225112415_require_adult_age_assurance_for_learning_submissions.sql` |
| 20261225113605 | `interactive_learning_exercises` | Supabase recorded applied SQL (`statements`), restored to match the applied SQL |
| 20261225162415 | `admin_media_notifications` | `main/20261225000100_admin_media_notifications.sql` |
| 20261225194852 | `media_record_linking` | `main/20261225194852_media_record_linking.sql` |
| 20261226051334 | `admin_true_false_exercise_authoring` | `main/20261225000300_admin_true_false_exercise_authoring.sql` |
| 20261226053216 | `text_answer_exercises` | `main/20261226000100_text_answer_exercises.sql` |
| 20261226054946 | `lesson_revision_history` | `main/20261226000100_lesson_revision_history.sql` |
| 20261226063522 | `exercise_revision_history_and_restore` | `main/20261226070000_exercise_revision_history_and_restore.sql` |
| 20261227075033 | `atomic_community_group_request_review` | `main/20261227075033_atomic_community_group_request_review.sql` |
| 20261227114959 | `member_profiles_discovery_and_private_avatars` | Supabase recorded applied SQL (`statements`), restored to match the applied SQL |
| 20261227115325 | `preserve_profile_updated_at_during_presence_heartbeat` | `main/20261227115325_preserve_profile_updated_at_during_presence_heartbeat.sql` |
| 20261227115705 | `separate_member_presence_from_profile_visibility` | `main/20261227115705_separate_member_presence_from_profile_visibility.sql` |
| 20261227122415 | `hybrid_community_group_management` | `feature/community-group-management/20261227090000_hybrid_community_group_management.sql` |
| 20261227122558 | `private_group_management_rpcs` | `feature/community-group-management/20261227091000_private_group_management_rpcs.sql` |
| 20261227122645 | `unique_pending_group_join_requests` | `feature/community-group-management/20261227092000_unique_pending_group_join_requests.sql` |
| 20261227122706 | `private_group_invite_codes` | `feature/community-group-management/20261227093000_private_group_invite_codes.sql` |
| 20261227122743 | `lock_group_writes_to_rpcs` | `feature/community-group-management/20261227094000_lock_group_writes_to_rpcs.sql` |
| 20261227122753 | `remove_anon_group_table_access` | `feature/community-group-management/20261227095000_remove_anon_group_table_access.sql` |
| 20261227122828 | `require_active_group_moderators` | `feature/community-group-management/20261227096000_require_active_group_moderators.sql` |
| 20261227124827 | `admin_music_management` | Supabase recorded applied SQL (`statements`), restored to match the applied SQL |
| 20261227124856 | `secure_music_storage` | `feature/admin-music-management/20261227100000_secure_music_storage.sql` |
| 20261227131810 | `voice_notes` | `feature/voice-notes/20261227120000_voice_notes.sql` |
| 20261227131902 | `voice_note_storage_indexes` | `feature/voice-notes/20261227131900_voice_note_storage_indexes.sql` |
| 20261227131929 | `voice_note_metadata_pair_integrity` | `feature/voice-notes/20261227132000_voice_note_metadata_pair_integrity.sql` |
| 20261227132222 | `voice_note_delete_unreferenced_only` | `feature/voice-notes/20261227132200_voice_note_delete_unreferenced_only.sql` |
| 20261227132335 | `voice_note_message_notifications_and_immutability` | `feature/voice-notes/20261227132500_voice_note_message_notifications_and_immutability.sql` |
| 20261229145020 | `music_publication_notifications` | `main/20261229145020_music_publication_notifications.sql` |

## Test-only production baseline fixtures

The 101 recorded migrations depend on project-level objects that were configured outside the recorded migration history. The clean replay workflow adds two temporary SQL files to the local migration directory only; neither file is committed as a production migration or applied to the hosted project. A separate post-replay reconciliation removes two obsolete cultural-media storage policies and the historical `cultural_records_source_submission_uidx` index, all absent from the current production catalog.

1. `20261221175248_test_only_project_rls_event_trigger` reproduces the production `public.rls_auto_enable()` function and `ensure_rls` event trigger. The second recorded migration revokes grants on this pre-existing function, so it must exist before the recorded sequence starts.
2. `20261221175250_test_only_admin_media_assets` reproduces the pre-existing `public.admin_media_assets` table, including its pre-existing `target_record_id` column and lookup index, initial RLS policies/indexes, the private `admin-media` bucket and four admin-media storage policies. The later recorded media-linking migration adds `target_record_type`, its paired constraints, validation function and trigger. The post-replay reconciliation also removes two obsolete cultural-media storage policies and the historical partial `cultural_records_source_submission_uidx` index because these are absent from the current production catalog.

These fixtures are test-environment prerequisites, not recovered production migrations. The isolated database therefore records 103 applied entries (101 production migrations plus two test-only baselines), while the production migration history remains 101 versions.

## Final validation results

- Production migration history: 101 rows and 101 unique versions.
- Inventory check: passed; 101 SQL files, 101 unique prefixes, no missing, unexpected or duplicate versions.
- Source reconciliation: 75 retained Git sources match applied SQL after SQL-comment and whitespace normalization; 26 files (the two missing sources plus 24 mismatched Git copies) were restored from the exact statements recorded in `supabase_migrations.schema_migrations`.
- Clean replay: passed; all 101 production migrations applied successfully after the two isolated test-only prerequisites.
- Catalog audit: passed.
  - 43 public tables; all 43 have RLS enabled.
  - 99 public RLS policies.
  - 29 storage policies; names match the production catalog exactly.
  - 34 public functions, including 10 SECURITY DEFINER functions; none is missing a configured `search_path`.
  - 36 public triggers.
  - 281 public constraints.
- Supabase migration replay, Flutter Android MVP, and Flutter Windows Desktop workflows passed on PR head `4de53284b4fef2165703037809b3a6384b3767f8` on 2027-01-01.
- No review submissions or unresolved inline review threads were present at the time of final review.
- The existing catalog audit reports 43/43 public tables with RLS enabled, 99 public RLS policies, 29 storage policies, 34 public functions (10 SECURITY DEFINER), 36 public triggers, and 281 public constraints. The strengthened audit also rejects unvalidated application constraints and invalid/unready application indexes.
- The production catalog fingerprint comparison is now part of CI; its result is pending a fresh run on the updated PR head.

## Final review notes and limitations

- The two test-only fixtures are required to reproduce project-level prerequisites absent from the 101 recorded migration versions. They are injected only into the ephemeral CI migration directory and are not committed as production migrations.
- `public.admin_media_assets` was provisioned outside the recorded migration history. Its test fixture is reconstructed from the live catalog; the original DDL was not recovered. Treat this as a documented limitation, not as a recovered migration.
- The new catalog fingerprint is a strict regression comparison against a read-only production catalog snapshot. It covers public/private relations and their columns, constraints and indexes; public/private/storage RLS policies; public/private function definitions, security mode, settings and ACLs; non-internal triggers in public/private/storage; the project `ensure_rls` event trigger; and the admin-media bucket configuration.
- The fingerprint does not compare every PostgreSQL object class (for example, all extension-owned objects, roles, grants on every relation, or data contents). It complements—not replaces—the targeted invariant audit. The snapshot must be deliberately refreshed and reviewed whenever an approved production schema change is made.
- All three CI checks passed on the reviewed head, but any subsequent push requires fresh CI validation before merge.

## Merge gate

1. Confirm the latest PR head has successful Supabase migration replay, Android, and Windows checks.
2. Obtain human approval of the migration reconciliation and documented test-only baseline limitation.
3. Only then mark PR #70 ready for review and merge it.

PR #70 remains draft and unmerged pending human approval. No production database changes were made during this reconciliation.
