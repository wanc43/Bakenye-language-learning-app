-- Keep legacy React clients backward-compatible while Flutter requires an explicit collection.
alter table public.cultural_submissions
  alter column collection_key set default 'community_stories';
alter table public.cultural_records
  alter column collection_key set default 'community_stories';
alter table public.community_documents
  alter column collection_key set default 'documents';
alter table public.video_clips
  alter column collection_key set default 'community_stories';