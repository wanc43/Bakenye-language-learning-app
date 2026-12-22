-- Bakenye showcase content pack. All records are explicitly marked as demo placeholders.
-- Replace demo language/media with speaker-reviewed Lukenye content before public launch.

alter table public.learning_courses
  add column if not exists is_demo boolean not null default false,
  add column if not exists review_status text not null default 'pending'
    check (review_status in ('demo','pending','in_review','approved'));

alter table public.learning_lessons
  add column if not exists is_demo boolean not null default false,
  add column if not exists review_status text not null default 'pending'
    check (review_status in ('demo','pending','in_review','approved'));

alter table public.learning_exercises
  add column if not exists is_demo boolean not null default false;

create table if not exists public.learning_course_roadmap_steps (
  id uuid primary key default gen_random_uuid(),
  course_id uuid not null references public.learning_courses(id) on delete cascade,
  step_order integer not null check (step_order > 0),
  title text not null,
  description text not null default '',
  linked_lesson_id uuid references public.learning_lessons(id) on delete set null,
  target_minutes integer not null default 15 check (target_minutes > 0),
  is_demo boolean not null default true,
  created_at timestamptz not null default now(),
  unique(course_id, step_order)
);

create table if not exists public.learning_media_assets (
  id uuid primary key default gen_random_uuid(),
  lesson_id uuid references public.learning_lessons(id) on delete cascade,
  collection_key text not null default 'lesson',
  media_type text not null check (media_type in ('video','audio','music')),
  title text not null,
  description text not null default '',
  media_url text,
  thumbnail_url text,
  duration_seconds integer check (duration_seconds is null or duration_seconds > 0),
  placeholder_label text not null default 'Demo placeholder - replace with approved media',
  review_status text not null default 'placeholder'
    check (review_status in ('placeholder','pending','in_review','approved')),
  is_demo boolean not null default true,
  is_published boolean not null default true,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  check ((collection_key = 'music' and lesson_id is null) or (collection_key <> 'music' and lesson_id is not null))
);

create table if not exists public.learning_pronunciation_entries (
  id uuid primary key default gen_random_uuid(),
  lesson_id uuid references public.learning_lessons(id) on delete cascade,
  lukenye_text text,
  english_gloss text not null default 'Verified meaning to be added',
  pronunciation_guide text,
  audio_url text,
  sample_sentence text,
  speaker_name text,
  dialect_note text,
  review_status text not null default 'pending'
    check (review_status in ('demo','pending','in_review','approved')),
  is_demo boolean not null default true,
  sort_order integer not null default 0,
  created_at timestamptz not null default now()
);

create table if not exists public.learning_game_challenges (
  id uuid primary key default gen_random_uuid(),
  lesson_id uuid not null references public.learning_lessons(id) on delete cascade,
  title text not null,
  game_type text not null check (game_type in ('quick_quiz','matching','memory','timed_review')),
  instructions text not null default '',
  config jsonb not null default '{}'::jsonb check (jsonb_typeof(config) = 'object'),
  is_demo boolean not null default true,
  is_published boolean not null default true,
  sort_order integer not null default 0,
  created_at timestamptz not null default now()
);

create index if not exists learning_roadmap_course_order_idx
  on public.learning_course_roadmap_steps(course_id, step_order);
create index if not exists learning_media_lesson_order_idx
  on public.learning_media_assets(lesson_id, sort_order);
create index if not exists learning_pronunciation_lesson_order_idx
  on public.learning_pronunciation_entries(lesson_id, sort_order);
create index if not exists learning_games_lesson_order_idx
  on public.learning_game_challenges(lesson_id, sort_order);

alter table public.learning_course_roadmap_steps enable row level security;
alter table public.learning_media_assets enable row level security;
alter table public.learning_pronunciation_entries enable row level security;
alter table public.learning_game_challenges enable row level security;

drop policy if exists "Published course roadmaps are readable" on public.learning_course_roadmap_steps;
create policy "Published course roadmaps are readable"
on public.learning_course_roadmap_steps for select to anon, authenticated
using (exists (select 1 from public.learning_courses c where c.id = course_id and c.status = 'published'));

drop policy if exists "Learning editors manage course roadmaps" on public.learning_course_roadmap_steps;
create policy "Learning editors manage course roadmaps"
on public.learning_course_roadmap_steps for all to authenticated
using ((select private.is_learning_editor()))
with check ((select private.is_learning_editor()));

drop policy if exists "Published lesson media is readable" on public.learning_media_assets;
create policy "Published lesson media is readable"
on public.learning_media_assets for select to anon, authenticated
using (
  is_published and (
    (collection_key = 'music')
    or exists (
      select 1 from public.learning_lessons l
      join public.learning_courses c on c.id = l.course_id
      where l.id = lesson_id and l.status = 'published' and c.status = 'published'
    )
  )
);

drop policy if exists "Learning editors manage lesson media" on public.learning_media_assets;
create policy "Learning editors manage lesson media"
on public.learning_media_assets for all to authenticated
using ((select private.is_learning_editor()))
with check ((select private.is_learning_editor()));

drop policy if exists "Published pronunciation entries are readable" on public.learning_pronunciation_entries;
create policy "Published pronunciation entries are readable"
on public.learning_pronunciation_entries for select to anon, authenticated
using (
  review_status = 'approved'
  or (is_demo and exists (
    select 1 from public.learning_lessons l
    join public.learning_courses c on c.id = l.course_id
    where l.id = lesson_id and l.status = 'published' and c.status = 'published'
  ))
);

drop policy if exists "Learning editors manage pronunciation entries" on public.learning_pronunciation_entries;
create policy "Learning editors manage pronunciation entries"
on public.learning_pronunciation_entries for all to authenticated
using ((select private.is_learning_editor()))
with check ((select private.is_learning_editor()));

drop policy if exists "Published lesson games are readable" on public.learning_game_challenges;
create policy "Published lesson games are readable"
on public.learning_game_challenges for select to anon, authenticated
using (
  is_published and exists (
    select 1 from public.learning_lessons l
    join public.learning_courses c on c.id = l.course_id
    where l.id = lesson_id and l.status = 'published' and c.status = 'published'
  )
);

drop policy if exists "Learning editors manage lesson games" on public.learning_game_challenges;
create policy "Learning editors manage lesson games"
on public.learning_game_challenges for all to authenticated
using ((select private.is_learning_editor()))
with check ((select private.is_learning_editor()));

grant select on public.learning_course_roadmap_steps, public.learning_media_assets,
  public.learning_pronunciation_entries, public.learning_game_challenges to anon, authenticated;
grant insert, update, delete on public.learning_course_roadmap_steps, public.learning_media_assets,
  public.learning_pronunciation_entries, public.learning_game_challenges to authenticated;

-- Three demo courses, nine sample lessons. All example text is instructional English,
-- not invented Lukenye vocabulary, translation, history, or cultural claims.
with course_data(slug,title,description,level,sort_order) as (
  values
    ('demo-lukenye-foundations','Lukenye Foundations · Demo','A guided beginner showcase: how to study, capture vocabulary, practise listening and build confidence. All language slots are placeholders pending speaker review.','beginner',1),
    ('demo-everyday-conversation','Everyday Conversation Lab · Demo','An intermediate practice path for dialogue structure, listening turns and everyday communication. Replace sample prompts with verified Lukenye examples.','intermediate',2),
    ('demo-fluency-workshop','Fluency Workshop · Demo','An advanced showcase for narration, listening comprehension and short presentations. Authentic Lukenye content must be supplied and reviewed.','advanced',3)
),
upserted_courses as (
  insert into public.learning_courses(slug,title,description,language_code,level,status,sort_order,is_demo,review_status,published_at)
  select slug,title,description,'lukenye',level,'published',sort_order,true,'demo',now() from course_data
  on conflict (slug) do update set title=excluded.title, description=excluded.description,
    language_code=excluded.language_code, level=excluded.level, status='published',
    sort_order=excluded.sort_order, is_demo=true, review_status='demo', updated_at=now()
  returning id,slug
),
lesson_data(course_slug,slug,title,summary,lesson_order,estimated_minutes,xp_reward,content) as (
  values
  ('demo-lukenye-foundations','welcome-to-the-learning-journey','Welcome to the learning journey','Understand the course structure and how reviewed language material is prepared.',1,5,15,
   '[{"type":"heading","text":"Start with a clear learning goal"},{"type":"paragraph","text":"This is a product demonstration lesson. It shows how a learner moves through a short explanation, a media card and a quick challenge. The example is written in English so it does not accidentally teach unverified Lukenye."},{"type":"example","label":"Learning goal template","text":"By the end of this lesson, I can identify the lesson objective and explain what I need to practise."},{"type":"video","title":"Welcome video","description":"Placeholder for a short welcome from a Lukenye language educator.","placeholder_label":"Add an approved welcome video URL"},{"type":"game","title":"Learning journey challenge","description":"Complete the quick quiz below to practise identifying a good learning goal."}]'::jsonb),
  ('demo-lukenye-foundations','build-your-first-vocabulary-card','Build a vocabulary card','See the fields every verified vocabulary item should contain.',2,7,20,
   '[{"type":"heading","text":"A good vocabulary card"},{"type":"paragraph","text":"Each real entry should include the exact Lukenye spelling, an agreed meaning, a natural example, a speaker-checked pronunciation guide and an audio recording with permission."},{"type":"vocabulary","term":"[Verified Lukenye word goes here]","translation":"[Reviewed English meaning goes here]","pronunciation_hint":"[Speaker-approved pronunciation guide]","audio_url":null,"review_status":"pending"},{"type":"audio","title":"Word pronunciation recording","description":"Placeholder for a clear recording by a fluent Lukenye speaker.","placeholder_label":"Add speaker-approved pronunciation audio"},{"type":"game","title":"Vocabulary card builder","description":"Review the fields required before a word can be approved."}]'::jsonb),
  ('demo-lukenye-foundations','listen-repeat-and-review','Listen, repeat and review','Learn the repeat-and-review routine used in pronunciation practice.',3,6,20,
   '[{"type":"heading","text":"A repeatable listening routine"},{"type":"paragraph","text":"Listen once without speaking. Listen again and repeat slowly. Record your attempt, compare it with the approved speaker recording, then practise the word in a short sentence."},{"type":"audio","title":"Listening practice sample","description":"A placeholder for the same word spoken slowly and at natural speed.","placeholder_label":"Add slow and natural-speed recordings"},{"type":"video","title":"Pronunciation demonstration","description":"Placeholder for a teacher demonstrating mouth position and rhythm.","placeholder_label":"Add a reviewed pronunciation video"},{"type":"game","title":"Listen and remember","description":"A short recall challenge will use approved audio once recordings are available."}]'::jsonb),
  ('demo-everyday-conversation','greeting-exchange-structure','Greeting exchange structure','Practise the shape of a short two-person exchange without inventing Lukenye phrases.',1,7,25,
   '[{"type":"heading","text":"A simple dialogue pattern"},{"type":"paragraph","text":"A short exchange can be modelled as greeting, response, follow-up and closing. The example below is a structure template, not a translation."},{"type":"example","label":"Dialogue template","text":"Speaker A: [Verified greeting] · Speaker B: [Verified response] · Speaker A: [Follow-up] · Speaker B: [Closing]"},{"type":"video","title":"Conversation scene","description":"Placeholder for a two-speaker demonstration recorded with consent.","placeholder_label":"Add an approved conversation video"},{"type":"game","title":"Put the conversation in order","description":"Practise ordering the four dialogue stages."}]'::jsonb),
  ('demo-everyday-conversation','listen-for-the-key-information','Listen for key information','Practise listening for who, what, where and when.',2,8,25,
   '[{"type":"heading","text":"Listen for meaning"},{"type":"paragraph","text":"First listen for the overall topic. On the second listen, identify people, actions, places and time references. Use only recordings whose transcript has been checked by a fluent speaker."},{"type":"audio","title":"Short dialogue audio","description":"Placeholder for a short, speaker-reviewed dialogue and transcript.","placeholder_label":"Add reviewed dialogue audio"},{"type":"game","title":"Listening detective","description":"Answer questions about a short recording after the approved audio is attached."}]'::jsonb),
  ('demo-everyday-conversation','build-a-natural-dialogue','Build a natural dialogue','Combine verified phrases into a short everyday conversation.',3,9,30,
   '[{"type":"heading","text":"Build a dialogue"},{"type":"paragraph","text":"Choose phrases that fit the situation, keep the exchange natural, and check politeness and register with a knowledgeable speaker. Do not assume a direct word-for-word translation."},{"type":"example","label":"Dialogue builder slots","text":"Context: [reviewed situation] · Opening: [verified phrase] · Reply: [verified phrase] · Follow-up: [verified phrase] · Closing: [verified phrase]"},{"type":"video","title":"Dialogue role-play","description":"Placeholder for a role-play video with subtitles and reviewed transcript.","placeholder_label":"Add role-play video and checked transcript"},{"type":"game","title":"Dialogue builder challenge","description":"Use the practice questions to choose the best next turn."}]'::jsonb),
  ('demo-fluency-workshop','tell-a-short-story','Tell a short story','Plan a clear beginning, middle and ending for a spoken narrative.',1,10,35,
   '[{"type":"heading","text":"Shape a short narrative"},{"type":"paragraph","text":"Plan the setting, the main event and the outcome. Add time markers and connecting expressions only after their Lukenye forms have been verified."},{"type":"example","label":"Story outline","text":"Beginning: [setting] · Middle: [event] · Ending: [outcome]"},{"type":"video","title":"Narration model","description":"Placeholder for a fluent speaker narrating a short story with permission.","placeholder_label":"Add approved narration video"},{"type":"game","title":"Story sequence challenge","description":"Arrange story events in a logical order."}]'::jsonb),
  ('demo-fluency-workshop','understand-natural-speed-speech','Understand natural-speed speech','Develop a strategy for understanding connected speech.',2,10,35,
   '[{"type":"heading","text":"Listen beyond individual words"},{"type":"paragraph","text":"Natural speech may contain linking, reductions and a rhythm that differs from isolated word recordings. Work from a speaker-approved recording and transcript."},{"type":"audio","title":"Natural-speed listening sample","description":"Placeholder for a natural-speed recording plus a slower reference version.","placeholder_label":"Add natural-speed and slow audio"},{"type":"game","title":"Meaning under pressure","description":"A timed review challenge will test comprehension after verified audio is added."}]'::jsonb),
  ('demo-fluency-workshop','prepare-a-short-presentation','Prepare a short presentation','Organise a short talk and review its language before recording.',3,12,40,
   '[{"type":"heading","text":"Plan, practise, present"},{"type":"paragraph","text":"Choose one topic, outline three points, use verified linking phrases, rehearse aloud and ask a fluent speaker to review your recording before it is treated as a model."},{"type":"video","title":"Presentation example","description":"Placeholder for an approved learner presentation and reviewed transcript.","placeholder_label":"Add presentation video"},{"type":"audio","title":"Speaker model audio","description":"Placeholder for a fluent speaker model of the presentation.","placeholder_label":"Add approved speaker audio"},{"type":"game","title":"Fluency checkpoint","description":"Complete the final review quiz to check your preparation."}]'::jsonb)
),
upserted_lessons as (
  insert into public.learning_lessons(course_id,slug,title,summary,lesson_order,estimated_minutes,xp_reward,content,status,is_demo,review_status,published_at)
  select c.id,d.slug,d.title,d.summary,d.lesson_order,d.estimated_minutes,d.xp_reward,d.content,'published',true,'demo',now()
  from lesson_data d join upserted_courses c on c.slug=d.course_slug
  on conflict (course_id,slug) do update set title=excluded.title, summary=excluded.summary,
    lesson_order=excluded.lesson_order, estimated_minutes=excluded.estimated_minutes,
    xp_reward=excluded.xp_reward, content=excluded.content, status='published',
    is_demo=true, review_status='demo', updated_at=now()
  returning id,slug,title
)
select count(*) from upserted_lessons;

-- Seed a roadmap with three steps per course.
with steps(course_slug,step_order,title,description,lesson_slug,target_minutes) as (
 values
 ('demo-lukenye-foundations',1,'Orientation','Understand the learning process and content-review standard.','welcome-to-the-learning-journey',15),
 ('demo-lukenye-foundations',2,'Vocabulary foundations','Learn how verified vocabulary entries are structured.','build-your-first-vocabulary-card',20),
 ('demo-lukenye-foundations',3,'Pronunciation routine','Practise the listen-repeat-review cycle when recordings are added.','listen-repeat-and-review',20),
 ('demo-everyday-conversation',1,'Dialogue structure','Learn the stages of a short exchange.','greeting-exchange-structure',20),
 ('demo-everyday-conversation',2,'Listening comprehension','Identify key information in reviewed recordings.','listen-for-the-key-information',25),
 ('demo-everyday-conversation',3,'Dialogue practice','Build a natural conversation using approved phrases.','build-a-natural-dialogue',25),
 ('demo-fluency-workshop',1,'Narrative planning','Organise a story with a clear sequence.','tell-a-short-story',25),
 ('demo-fluency-workshop',2,'Natural speech','Practise listening to connected speech.','understand-natural-speed-speech',25),
 ('demo-fluency-workshop',3,'Presentation','Prepare and review a short spoken presentation.','prepare-a-short-presentation',30)
)
insert into public.learning_course_roadmap_steps(course_id,step_order,title,description,linked_lesson_id,target_minutes,is_demo)
select c.id,s.step_order,s.title,s.description,l.id,s.target_minutes,true
from steps s join public.learning_courses c on c.slug=s.course_slug
left join public.learning_lessons l on l.course_id=c.id and l.slug=s.lesson_slug
on conflict(course_id,step_order) do update set title=excluded.title,description=excluded.description,
 linked_lesson_id=excluded.linked_lesson_id,target_minutes=excluded.target_minutes,is_demo=true;

-- Add video and audio placeholders for each lesson plus a music catalogue placeholder.
insert into public.learning_media_assets(lesson_id,collection_key,media_type,title,description,placeholder_label,review_status,is_demo,is_published,sort_order)
select l.id,'lesson',m.media_type,m.title,m.description,m.placeholder_label,'placeholder',true,true,m.sort_order
from public.learning_lessons l
join public.learning_courses c on c.id=l.course_id and c.slug like 'demo-%'
cross join (values
 ('video'::text,'Lesson video placeholder','Short instructor-led explanation with reviewed captions.','Upload an approved lesson video',1),
 ('audio'::text,'Pronunciation audio placeholder','Fluent-speaker recording with a checked transcript.','Upload a speaker-approved audio recording',2)
) m(media_type,title,description,placeholder_label,sort_order)
where not exists (
 select 1 from public.learning_media_assets a
 where a.lesson_id=l.id and a.media_type=m.media_type and a.title=m.title
);

insert into public.learning_media_assets(lesson_id,collection_key,media_type,title,description,placeholder_label,review_status,is_demo,is_published,sort_order)
select null,'music','music','Lukenye music recording placeholder',
 'A catalogue slot for a permission-cleared Lukenye song and its reviewed background.',
 'Add a recording only after performer or rights-holder permission is documented.',
 'placeholder',true,true,1
where not exists (
 select 1 from public.learning_media_assets
 where collection_key='music' and title='Lukenye music recording placeholder'
);

-- Pronunciation records intentionally contain no invented Lukenye words or audio.
insert into public.learning_pronunciation_entries(lesson_id,lukenye_text,english_gloss,pronunciation_guide,audio_url,sample_sentence,speaker_name,dialect_note,review_status,is_demo,sort_order)
select l.id,null,'Verified Lukenye meaning to be supplied by a fluent speaker',
 null,null,null,null,'Record the speaker''s preferred variety or regional form after review.',
 'demo',true,1
from public.learning_lessons l
join public.learning_courses c on c.id=l.course_id and c.slug like 'demo-%'
where l.slug in ('build-your-first-vocabulary-card','listen-repeat-and-review','greeting-exchange-structure','listen-for-the-key-information')
and not exists (
 select 1 from public.learning_pronunciation_entries p
 where p.lesson_id=l.id and p.is_demo
);

-- Each lesson gets a playable quiz challenge; the challenge is backed by its exercises below.
insert into public.learning_game_challenges(lesson_id,title,game_type,instructions,config,is_demo,is_published,sort_order)
select l.id,
 case when l.lesson_order=1 then 'Quick knowledge check'
      when l.lesson_order=2 then 'Memory and matching challenge'
      else 'Timed review challenge' end,
 case when l.lesson_order=1 then 'quick_quiz'
      when l.lesson_order=2 then 'matching'
      else 'timed_review' end,
 'Complete the lesson practice questions. These sample challenges use English product-demo material until verified Lukenye content is available.',
 jsonb_build_object('mode','demo','time_limit_seconds',60,'xp_reward',l.xp_reward),
 true,true,1
from public.learning_lessons l
join public.learning_courses c on c.id=l.course_id and c.slug like 'demo-%'
where not exists (
 select 1 from public.learning_game_challenges g where g.lesson_id=l.id and g.is_demo
);

-- Six sample exercises per course? Two interactive multiple-choice questions per lesson.
with exercise_data(lesson_slug,exercise_order,exercise_type,prompt,options,correct_option_id,explanation,points) as (
 values
 ('welcome-to-the-learning-journey',1,'multiple_choice','What is the best first step before beginning a lesson?',
  '[{"id":"a","label":"Read the learning goal"},{"id":"b","label":"Skip the instructions"},{"id":"c","label":"Guess every answer"}]'::jsonb,'a','A clear goal helps the learner focus and measure progress.',1),
 ('welcome-to-the-learning-journey',2,'multiple_choice','What makes a lesson suitable for teaching real Lukenye?',
  '[{"id":"a","label":"An automatically invented translation"},{"id":"b","label":"A fluent-speaker reviewed example"},{"id":"c","label":"A phrase copied without context"}]'::jsonb,'b','Authentic examples must be supplied or checked by knowledgeable speakers.',1),
 ('build-your-first-vocabulary-card',1,'multiple_choice','Which field is essential on a verified vocabulary card?',
  '[{"id":"a","label":"A checked meaning"},{"id":"b","label":"A made-up pronunciation"},{"id":"c","label":"An unrelated picture"}]'::jsonb,'a','A vocabulary entry needs a meaning checked by a fluent speaker.',1),
 ('build-your-first-vocabulary-card',2,'multiple_choice','When should pronunciation audio be attached?',
  '[{"id":"a","label":"After a speaker recording is approved"},{"id":"b","label":"Before anyone checks it"},{"id":"c","label":"Use any online audio"}]'::jsonb,'a','Use permission-cleared recordings with reviewed metadata.',1),
 ('listen-repeat-and-review',1,'multiple_choice','What is a useful first listening step?',
  '[{"id":"a","label":"Listen once for the overall sound"},{"id":"b","label":"Speak over the recording"},{"id":"c","label":"Ignore the recording"}]'::jsonb,'a','Listen first, then repeat and compare.',1),
 ('listen-repeat-and-review',2,'multiple_choice','What should a learner compare their practice with?',
  '[{"id":"a","label":"A verified speaker recording"},{"id":"b","label":"An unverified guess"},{"id":"c","label":"A random language sample"}]'::jsonb,'a','A verified model is needed for meaningful pronunciation practice.',1),
 ('greeting-exchange-structure',1,'multiple_choice','Which sequence is a useful dialogue template?',
  '[{"id":"a","label":"Greeting, response, follow-up, closing"},{"id":"b","label":"Closing, closing, greeting, silence"},{"id":"c","label":"Random words with no context"}]'::jsonb,'a','A basic exchange needs a clear conversational flow.',1),
 ('greeting-exchange-structure',2,'multiple_choice','Who should review the register of a Lukenye greeting?',
  '[{"id":"a","label":"A knowledgeable speaker"},{"id":"b","label":"An automatic guess"},{"id":"c","label":"An unrelated dictionary"}]'::jsonb,'a','Register and politeness should be checked in context.',1),
 ('listen-for-the-key-information',1,'multiple_choice','What can a learner listen for on a second pass?',
  '[{"id":"a","label":"People, actions, places and time"},{"id":"b","label":"Only background noise"},{"id":"c","label":"Unrelated details"}]'::jsonb,'a','A second pass can focus on key information.',1),
 ('listen-for-the-key-information',2,'multiple_choice','What should accompany a teaching audio recording?',
  '[{"id":"a","label":"A reviewed transcript"},{"id":"b","label":"An unverified translation"},{"id":"c","label":"No source information"}]'::jsonb,'a','A checked transcript supports accurate listening practice.',1),
 ('build-a-natural-dialogue',1,'multiple_choice','Why should dialogue phrases be checked in context?',
  '[{"id":"a","label":"Direct translations may sound unnatural"},{"id":"b","label":"Context never matters"},{"id":"c","label":"Every language uses identical phrasing"}]'::jsonb,'a','Meaning, register and natural usage depend on context.',1),
 ('build-a-natural-dialogue',2,'multiple_choice','What is a good way to practise a dialogue?',
  '[{"id":"a","label":"Role-play with reviewed phrases"},{"id":"b","label":"Invent all the phrases"},{"id":"c","label":"Skip listening"}]'::jsonb,'a','Role-play helps learners practise turns and natural delivery.',1),
 ('tell-a-short-story',1,'multiple_choice','Which structure helps organise a short story?',
  '[{"id":"a","label":"Beginning, middle and ending"},{"id":"b","label":"Ending only"},{"id":"c","label":"Unordered fragments"}]'::jsonb,'a','A clear sequence makes a narrative easier to follow.',1),
 ('tell-a-short-story',2,'multiple_choice','When should language connectors be added to the story model?',
  '[{"id":"a","label":"After their Lukenye forms are verified"},{"id":"b","label":"Before checking them"},{"id":"c","label":"By guessing from another language"}]'::jsonb,'a','Only approved language forms should be used as teaching examples.',1),
 ('understand-natural-speed-speech',1,'multiple_choice','Why practise with natural-speed recordings?',
  '[{"id":"a","label":"Connected speech has natural rhythm and linking"},{"id":"b","label":"It is always identical to isolated words"},{"id":"c","label":"It removes the need for listening"}]'::jsonb,'a','Natural speech includes connected-speech patterns.',1),
 ('understand-natural-speed-speech',2,'multiple_choice','What should be available alongside a model recording?',
  '[{"id":"a","label":"A speaker-reviewed transcript"},{"id":"b","label":"An invented transcript"},{"id":"c","label":"No context"}]'::jsonb,'a','Reviewed transcripts let learners check what they hear.',1),
 ('prepare-a-short-presentation',1,'multiple_choice','What is a useful presentation preparation sequence?',
  '[{"id":"a","label":"Plan, practise, record, review"},{"id":"b","label":"Record without planning"},{"id":"c","label":"Publish without review"}]'::jsonb,'a','Planning and review improve clarity and accuracy.',1),
 ('prepare-a-short-presentation',2,'multiple_choice','Who should review a model Lukenye presentation?',
  '[{"id":"a","label":"A fluent speaker or approved reviewer"},{"id":"b","label":"No one"},{"id":"c","label":"An unrelated automatic translator"}]'::jsonb,'a','Speaker review is required before content is treated as a model.',1)
),
inserted_exercises as (
 insert into public.learning_exercises(lesson_id,exercise_order,exercise_type,prompt,options,explanation,points,is_demo)
 select l.id,d.exercise_order,d.exercise_type,d.prompt,d.options,d.explanation,d.points,true
 from exercise_data d join public.learning_lessons l on l.slug=d.lesson_slug
 on conflict (lesson_id,exercise_order) do update set exercise_type=excluded.exercise_type,
   prompt=excluded.prompt,options=excluded.options,explanation=excluded.explanation,
   points=excluded.points,is_demo=true
 returning id,lesson_id,exercise_order
)
insert into public.learning_answer_keys(exercise_id,correct_answer,updated_at)
select e.id,to_jsonb(d.correct_option_id),now()
from inserted_exercises e
join public.learning_lessons l on l.id=e.lesson_id
join exercise_data d on d.lesson_slug=l.slug and d.exercise_order=e.exercise_order
on conflict (exercise_id) do update set correct_answer=excluded.correct_answer,updated_at=now();

-- All demo rows are marked clearly; this final query is useful in migration logs.
select
 (select count(*) from public.learning_courses where is_demo) as demo_courses,
 (select count(*) from public.learning_lessons where is_demo) as demo_lessons,
 (select count(*) from public.learning_exercises where is_demo) as demo_exercises,
 (select count(*) from public.learning_course_roadmap_steps where is_demo) as roadmap_steps,
 (select count(*) from public.learning_media_assets where is_demo) as media_placeholders,
 (select count(*) from public.learning_pronunciation_entries where is_demo) as pronunciation_placeholders,
 (select count(*) from public.learning_game_challenges where is_demo) as game_challenges;
