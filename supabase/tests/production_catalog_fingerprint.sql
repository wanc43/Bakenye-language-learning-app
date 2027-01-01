WITH
relation_rows AS (
 SELECT n.nspname || '.' || c.relname AS object_key,
 jsonb_build_object(
  'metadata',md5(jsonb_build_object('kind',c.relkind,'rls',c.relrowsecurity,'force_rls',c.relforcerowsecurity)::text),
  'columns',md5((
    SELECT COALESCE(jsonb_agg(jsonb_build_object('position',a.attnum,'name',a.attname,'type',format_type(a.atttypid,a.atttypmod),'not_null',a.attnotnull,'default',pg_get_expr(ad.adbin,ad.adrelid),'identity',a.attidentity,'generated',a.attgenerated) ORDER BY a.attnum),'[]'::jsonb)
    FROM pg_attribute a LEFT JOIN pg_attrdef ad ON ad.adrelid=a.attrelid AND ad.adnum=a.attnum WHERE a.attrelid=c.oid AND a.attnum>0 AND NOT a.attisdropped
  )::text),
  'constraints',md5((
    SELECT COALESCE(jsonb_agg(jsonb_build_object('name',con.conname,'type',con.contype,'definition',pg_get_constraintdef(con.oid,true),'validated',con.convalidated,'deferrable',con.condeferrable,'initially_deferred',con.condeferred) ORDER BY con.conname),'[]'::jsonb)
    FROM pg_constraint con WHERE con.conrelid=c.oid
  )::text),
  'indexes',md5((
    SELECT COALESCE(jsonb_agg(jsonb_build_object('name',i.indexname,'definition',i.indexdef) ORDER BY i.indexname),'[]'::jsonb)
    FROM pg_indexes i WHERE i.schemaname=n.nspname AND i.tablename=c.relname
  )::text)
 ) AS components
 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
 WHERE n.nspname IN ('public','private') AND c.relkind IN ('r','p','v','m','f')
),
relations AS (
 SELECT count(*) AS object_count, COALESCE(jsonb_object_agg(object_key,components),'{}'::jsonb) AS objects FROM relation_rows
),
policy_rows AS (
 SELECT COALESCE(jsonb_agg(jsonb_build_object('schema',schemaname,'table',tablename,'name',policyname,'permissive',permissive,'roles',roles,'command',cmd,'using',qual,'check',with_check) ORDER BY schemaname,tablename,policyname),'[]'::jsonb) AS data
 FROM pg_policies WHERE schemaname IN ('public','private','storage')
),
function_rows AS (
 SELECT n.nspname || '.' || p.proname || '(' || pg_get_function_identity_arguments(p.oid) || ')' AS object_key,
 jsonb_build_object(
  'definition',md5(pg_get_functiondef(p.oid)),
  'security_definer',p.prosecdef,
  'settings',md5(COALESCE(p.proconfig::text,'<null>')),
  'acl',md5(COALESCE(p.proacl::text,'<default>'))
 ) AS components
 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
 WHERE n.nspname IN ('public','private') AND p.prokind IN ('f','p')
),
functions AS (
 SELECT count(*) AS object_count, COALESCE(jsonb_object_agg(object_key,components),'{}'::jsonb) AS objects FROM function_rows
),
trigger_rows AS (
 SELECT COALESCE(jsonb_agg(jsonb_build_object('schema',n.nspname,'table',c.relname,'name',t.tgname,'definition',pg_get_triggerdef(t.oid,true),'enabled',t.tgenabled) ORDER BY n.nspname,c.relname,t.tgname),'[]'::jsonb) AS data
 FROM pg_trigger t JOIN pg_class c ON c.oid=t.tgrelid JOIN pg_namespace n ON n.oid=c.relnamespace
 WHERE NOT t.tgisinternal AND n.nspname IN ('public','private','storage')
),
event_triggers AS (
 SELECT COALESCE(jsonb_agg(jsonb_build_object('name',e.evtname,'event',e.evtevent,'enabled',e.evtenabled,'tags',e.evttags,'function',e.evtfoid::regprocedure::text) ORDER BY e.evtname),'[]'::jsonb) AS data
 FROM pg_event_trigger e WHERE e.evtname='ensure_rls'
),
bucket AS (
 SELECT COALESCE((SELECT jsonb_build_object('id',id,'name',name,'public',public,'file_size_limit',file_size_limit,'allowed_mime_types',allowed_mime_types) FROM storage.buckets WHERE id='admin-media'),'null'::jsonb) AS data
)
SELECT jsonb_build_object(
 'relations',jsonb_build_object('count',relations.object_count,'objects',relations.objects),
 'policies',jsonb_build_object('count',jsonb_array_length(policy_rows.data),'md5',md5(policy_rows.data::text)),
 'functions',jsonb_build_object('count',functions.object_count,'objects',functions.objects),
 'triggers',jsonb_build_object('count',jsonb_array_length(trigger_rows.data),'md5',md5(trigger_rows.data::text)),
 'event_triggers',jsonb_build_object('count',jsonb_array_length(event_triggers.data),'md5',md5(event_triggers.data::text)),
 'admin_media_bucket',jsonb_build_object('present',bucket.data <> 'null'::jsonb,'md5',md5(bucket.data::text))
) AS fingerprint
FROM relations,policy_rows,functions,trigger_rows,event_triggers,bucket;