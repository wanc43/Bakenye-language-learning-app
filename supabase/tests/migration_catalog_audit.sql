\set ON_ERROR_STOP on
\pset pager off

\echo '=== Storage policy inventory (diagnostic; runs before assertions) ==='
SELECT schemaname, tablename, policyname, permissive, roles, cmd, qual, with_check
FROM pg_policies
WHERE schemaname = 'storage'
ORDER BY tablename, policyname;

\echo '=== Migration replay integrity ==='
DO $audit$
DECLARE
  migration_count integer;
  unique_count integer;
BEGIN
  SELECT count(*), count(DISTINCT version)
    INTO migration_count, unique_count
    FROM supabase_migrations.schema_migrations;

  IF migration_count <> 103 OR unique_count <> 103 THEN
    RAISE EXCEPTION 'Expected 103 applied unique migrations (101 production + 2 test baselines); found % rows and % unique versions',
      migration_count, unique_count;
  END IF;

  IF (SELECT count(*) FROM supabase_migrations.schema_migrations WHERE version NOT IN ('20261221175248','20261221175250')) <> 101 THEN
    RAISE EXCEPTION 'Expected all 101 production migrations to be applied';
  END IF;

  IF (SELECT count(*) FROM supabase_migrations.schema_migrations WHERE version IN ('20261221175248','20261221175250')) <> 2 THEN
    RAISE EXCEPTION 'Expected exactly two test-only baseline migrations';
  END IF;

  IF (SELECT count(*) FROM pg_policies WHERE schemaname = 'storage') <> 29 THEN
    RAISE EXCEPTION E'Expected 29 production storage policies after baseline reconciliation; found %\\nActual storage policies:\\n%',
      (SELECT count(*) FROM pg_policies WHERE schemaname = 'storage'),
      (
        SELECT string_agg(
          format('%I.%I: %I [%s; roles=%s]', schemaname, tablename, policyname, cmd, array_to_string(roles, ',')),
          E'\\n' ORDER BY tablename, policyname
        )
        FROM pg_policies
        WHERE schemaname = 'storage'
      );
  END IF;

  IF EXISTS (SELECT 1 FROM pg_policies WHERE schemaname = 'storage' AND policyname IN ('cultural_media_read_own_or_admin','cultural_media_read_published_archive')) THEN
    RAISE EXCEPTION 'Obsolete cultural media storage policies remain';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname = 'storage' AND policyname = 'admin_media_storage_read_authorized')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname = 'storage' AND policyname = 'admin_media_storage_super_admin_delete')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname = 'storage' AND policyname = 'admin_media_storage_super_admin_insert')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname = 'storage' AND policyname = 'admin_media_storage_super_admin_update') THEN
    RAISE EXCEPTION 'Production admin-media storage policies are incomplete';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM storage.buckets WHERE id = 'admin-media' AND public = false AND file_size_limit = 52428800) THEN
    RAISE EXCEPTION 'Private admin-media storage bucket baseline is missing';
  END IF;

  IF to_regprocedure('public.rls_auto_enable()') IS NULL
     OR NOT EXISTS (SELECT 1 FROM pg_event_trigger WHERE evtname = 'ensure_rls') THEN
    RAISE EXCEPTION 'Project RLS baseline prerequisite is missing';
  END IF;

  IF to_regclass('public.learning_courses') IS NULL
     OR to_regclass('public.learning_lessons') IS NULL
     OR to_regclass('public.learning_exercises') IS NULL
     OR to_regclass('public.learning_answer_keys') IS NULL
     OR to_regclass('public.learning_progress') IS NULL THEN
    RAISE EXCEPTION 'One or more core learning tables are missing after replay';
  END IF;

  IF to_regclass('public.admin_media_assets') IS NULL
     OR to_regprocedure('private.notify_admin_media_published()') IS NULL
     OR to_regprocedure('private.validate_admin_media_target()') IS NULL
     OR NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'notify_admin_media_published' AND NOT tgisinternal)
     OR NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'validate_admin_media_target' AND NOT tgisinternal) THEN
    RAISE EXCEPTION 'Admin media table, functions or triggers are missing';
  END IF;

  IF to_regprocedure('bakenye_learning_private.check_learning_exercise(uuid,jsonb)') IS NULL
     OR to_regprocedure('public.check_learning_exercise(uuid,jsonb)') IS NULL THEN
    RAISE EXCEPTION 'Expected protected exercise-checking functions are missing';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relkind IN ('r','p')
      AND c.relrowsecurity IS NOT TRUE
  ) THEN
    RAISE EXCEPTION 'RLS is not enabled on every public application table';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_constraint con
    JOIN pg_class c ON c.oid = con.conrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname IN ('public','private')
      AND NOT con.convalidated
  ) THEN
    RAISE EXCEPTION 'An application constraint is not validated';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_index i
    JOIN pg_class c ON c.oid = i.indrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname IN ('public','private')
      AND (NOT i.indisvalid OR NOT i.indisready)
  ) THEN
    RAISE EXCEPTION 'An application index is invalid or not ready';
  END IF;
END
$audit$;

\echo '=== Applied migration versions ==='
SELECT version, name
FROM supabase_migrations.schema_migrations
ORDER BY version;

\echo '=== Tables and RLS state ==='
SELECT n.nspname AS schema_name, c.relname AS table_name,
       c.relrowsecurity AS rls_enabled, c.relforcerowsecurity AS force_rls
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE c.relkind IN ('r','p')
  AND n.nspname NOT IN ('pg_catalog','information_schema')
ORDER BY n.nspname, c.relname;

\echo '=== Row-level security policies ==='
SELECT schemaname, tablename, policyname, permissive, roles,
       cmd, qual, with_check
FROM pg_policies
ORDER BY schemaname, tablename, policyname;

\echo '=== Functions, security mode, search_path and grants ==='
SELECT n.nspname AS schema_name,
       p.proname AS function_name,
       pg_get_function_identity_arguments(p.oid) AS arguments,
       l.lanname AS language,
       p.prosecdef AS security_definer,
       p.proconfig AS function_settings,
       p.proacl AS privileges
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
JOIN pg_language l ON l.oid = p.prolang
WHERE n.nspname NOT IN ('pg_catalog','information_schema')
ORDER BY n.nspname, p.proname, arguments;

\echo '=== Non-internal triggers ==='
SELECT n.nspname AS schema_name,
       c.relname AS table_name,
       t.tgname AS trigger_name,
       pg_get_triggerdef(t.oid, true) AS definition,
       p.proname AS trigger_function,
       t.tgenabled AS enabled
FROM pg_trigger t
JOIN pg_class c ON c.oid = t.tgrelid
JOIN pg_namespace n ON n.oid = c.relnamespace
JOIN pg_proc p ON p.oid = t.tgfoid
WHERE NOT t.tgisinternal
ORDER BY n.nspname, c.relname, t.tgname;

\echo '=== Constraints ==='
SELECT n.nspname AS schema_name, c.relname AS table_name,
       con.conname AS constraint_name, con.contype AS constraint_type,
       pg_get_constraintdef(con.oid, true) AS definition
FROM pg_constraint con
JOIN pg_class c ON c.oid = con.conrelid
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname NOT IN ('pg_catalog','information_schema')
ORDER BY n.nspname, c.relname, con.conname;

\echo '=== Audit complete ==='
