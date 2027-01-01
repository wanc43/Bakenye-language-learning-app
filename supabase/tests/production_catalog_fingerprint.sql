\WITH
relations AS (
 SELECT COALESCE(jsonb_agg(jsonb_build_object(
  'schema',n.nspname,'name',c.relname,'kind',c.relkind,'rls',c.relrowsecurity,'force_rls',c.relforcerowsecurity,
  'columns',(SELECT COALESCE(jsonb_agg(jsonb_build_object('position',a.attnum,'name',a.attname,'type',format_type(a.atttypid,a.atttypmod),'not_null',a.attnotnull,'default',pg_get_expr(ad.adbin,ad.adrelid),'identity',a.attidentity,'generated',a.attgenerated) ORDER BY a.attnum),'[]'::jsonb)
    FROM pg_attribute a LEFT JOIN pg_attrdef ad ON ad.adrelid=a.attrelid AND ad.adnum=a.attnum WHERE a.attrelid=c.oid AND a.attnum>0 AND NOT a.attisdropped),
  'constraints',(SELECT COALESCE(jsonb_agg(jsonb_build_object('name',con.conname,'type',con.contype,'definition',pg_get_constraintdef(con.oid,true),'validated',con.convalidated,'deferrable',con.condeferrable,'initially_deferred',con.condeferred) ORDER BY con.conname),'[]'::jsonb) FROM pg_constraint con WHERE con.conrelid=c.oid),
  'indexes',(SELECT COALESCE(jsonb_agg(jsonb_build_object('name',i.indexname,'definition',i.indexdef) ORDER BY i.indexname),'[]'::jsonb) FROM pg_indexes i WHERE i.schemaname=n.nspname AND i.tablename=c.relname)
 ) ORDER BY n.nspname,c.relname),'[]'::jsonb) AS data
 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
 WHERE n.nspname IN ('public','private') AND c.relkind IN ('r','p','v','m','f')
),
policies AS (
 SELECT COALESCE(jsonb_agg(jsonb_build_object('schema',schemaname,'table',tablename,'name',policyname,'permissive',permissive,'roles',roles,'command',cmd,'using',qual,'check',with_check) ORDER BY schemaname,tablename,policyname),'[]'::jsonb) AS data
 FROM pg_policies WHERE schemaname IN ('public','private','storage')
),
functions AS (
 SELECT COALESCE(jsonb_agg(jsonb_build_object('schema',n.nspname,'name',p.proname,'identity_args',pg_get_function_identity_arguments(p.oid),'definition',pg_get_functiondef(p.oid),'security_definer',p.prosecdef,'settings',p.proconfig,'acl',COALESCE(p.proacl::text,'<default>')) ORDER BY n.nspname,p.proname,pg_get_function_identity_arguments(p.oid)),'[]'::jsonb) AS data
 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
 WHERE n.nspname IN ('public','private') AND p.prokind IN ('f','p')
),
triggers AS (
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
 'relations',jsonb_build_object('count',jsonb_array_length(relations.data),'md5',md5(relations.data::text)),
 'policies',jsonb_build_object('count',jsonb_array_length(policies.data),'md5',md5(policies.data::text)),
 'functions',jsonb_build_object('count',jsonb_array_length(functions.data),'md5',md5(functions.data::text)),
 'triggers',jsonb_build_object('count',jsonb_array_length(triggers.data),'md5',md5(triggers.data::text)),
 'event_triggers',jsonb_build_object('count',jsonb_array_length(event_triggers.data),'md5',md5(event_triggers.data::text)),
 'admin_media_bucket',jsonb_build_object('present',bucket.data <> 'null'::jsonb,'md5',md5(bucket.data::text))
) AS fingerprint
FROM relations,policies,functions,triggers,event_triggers,bucket;
