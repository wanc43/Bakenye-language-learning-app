-- Idempotent seed for the beginner English–Luganda bridge scaffold.
-- Luganda is only a temporary reference language; no Lukenye forms or audio are fabricated.
-- Run after the learning schema migrations when provisioning a fresh database.

DO $seed$
DECLARE
  v_course_id uuid;
  v_lesson_id uuid;
  v_exercise_id uuid;
  r record;
  v_content jsonb;
BEGIN
  INSERT INTO public.learning_courses
    (slug,title,description,language_code,level,status,sort_order,review_status,is_demo,published_at)
  VALUES
    ('learn-lukenye-beginner-bridge','Learn Lukenye: Beginner Foundations',
     'A 25-lesson beginner scaffold with English instruction and temporary Luganda reference examples. Luganda is not Lukenye. All Lukenye target entries remain placeholders until fluent Bakenye speakers supply and verify them. Learning editors can add or remove lesson images and attach approved pronunciation recordings.',
     'lukenye','beginner','published',1,'approved',false,now())
  ON CONFLICT (slug) DO NOTHING;
  SELECT id INTO v_course_id FROM public.learning_courses
   WHERE slug='learn-lukenye-beginner-bridge';

  FOR r IN SELECT * FROM (VALUES
(1,'lesson-01-alphabet-and-letter-names','Alphabet and letter names','Alphabet and letter names','Alphabet & pronunciation','Letters are written symbols; sounds are spoken forms. The Lukenye sound inventory must be supplied by fluent Bakenye speakers.','letter','ennukuta','Luganda reference check (not a Lukenye answer): What is the Luganda reference for letter?','[{"id":"a","label":"ennukuta"},{"id":"b","label":"taata"},{"id":"c","label":"ennyumba"},{"id":"d","label":"omwana"}]'::jsonb,'a'),
(2,'lesson-02-vowel-letters','Vowel letters','Vowel letters','Alphabet & pronunciation','The Luganda reference lists a, e, i, o and u as familiar vowel letters. This does not confirm Lukenye pronunciation.','vowel letters','a, e, i, o, u','Luganda reference check (not a Lukenye answer): Which set is listed as the five vowel letters?','[{"id":"a","label":"a, e, i, o, u"},{"id":"b","label":"b, c, d, f, g"},{"id":"c","label":"1, 2, 3, 4, 5"},{"id":"d","label":"x, y, z"}]'::jsonb,'a'),
(3,'lesson-03-consonants-and-combinations','Consonants and letter combinations','Consonants and letter combinations','Alphabet & pronunciation','Consonants are letters other than vowel letters in this reference. Lukenye combinations need speaker confirmation.','letter','ennukuta','Luganda reference check (not a Lukenye answer): What is the Luganda reference for letter?','[{"id":"a","label":"ennukuta"},{"id":"b","label":"amazzi"},{"id":"c","label":"mukwano"},{"id":"d","label":"okulya"}]'::jsonb,'a'),
(4,'lesson-04-syllables-and-word-stress','Syllables and word stress','Syllables and word stress','Alphabet & pronunciation','A syllable is a spoken beat within a word. Do not transfer Luganda stress patterns to Lukenye without review.','word','ekigambo','Luganda reference check (not a Lukenye answer): What is the Luganda reference for word?','[{"id":"a","label":"ekigambo"},{"id":"b","label":"taata"},{"id":"c","label":"ffe"},{"id":"d","label":"Weebale"}]'::jsonb,'a'),
(5,'lesson-05-listening-and-repetition','Listening and repetition routine','Listening and repetition routine','Alphabet & pronunciation','Listen to an approved recording, repeat it and compare. Do not practise from guessed audio.','to hear or listen','okuwulira','Luganda reference check (not a Lukenye answer): Which Luganda reference means to hear or listen?','[{"id":"a","label":"okuwulira"},{"id":"b","label":"okugenda"},{"id":"c","label":"okwebaka"},{"id":"d","label":"okulya"}]'::jsonb,'a'),
(6,'lesson-06-first-greetings','First greetings','First greetings','Greetings','Oli otya? is a Luganda reference greeting meaning How are you? It is not a Lukenye phrase.','How are you?','Oli otya?','Luganda reference check (not a Lukenye answer): Which phrase is the temporary Luganda reference for How are you?','[{"id":"a","label":"Oli otya?"},{"id":"b","label":"Weebale"},{"id":"c","label":"Ndi bulungi"},{"id":"d","label":"Weeraba"}]'::jsonb,'a'),
(7,'lesson-07-asking-and-responding','Asking and responding','Asking and responding','Greetings','A short exchange includes a greeting, a question about wellbeing and a response. Lukenye equivalents remain pending.','I am fine','Ndi bulungi','Luganda reference check (not a Lukenye answer): What is the Luganda reference for I am fine?','[{"id":"a","label":"Ndi bulungi"},{"id":"b","label":"Oli otya?"},{"id":"c","label":"Taata"},{"id":"d","label":"Simanyi"}]'::jsonb,'a'),
(8,'lesson-08-polite-expressions','Polite expressions','Polite expressions','Greetings','These Luganda bridge examples are temporary references. A speaker can later supply verified Lukenye forms and recordings.','Thank you','Weebale','Luganda reference check (not a Lukenye answer): Which Luganda reference means Thank you?','[{"id":"a","label":"Weebale"},{"id":"b","label":"Nsonyiwa"},{"id":"c","label":"Oli otya?"},{"id":"d","label":"Weeraba"}]'::jsonb,'a'),
(9,'lesson-09-immediate-family','Immediate family','Immediate family','Family & nouns','Family words can carry cultural meaning. These Luganda references are not Lukenye translations.','father','taata','Luganda reference check (not a Lukenye answer): What is the Luganda reference for father?','[{"id":"a","label":"taata"},{"id":"b","label":"maama"},{"id":"c","label":"omwana"},{"id":"d","label":"mukwano"}]'::jsonb,'a'),
(10,'lesson-10-children-and-generations','Children and generations','Children and generations','Family & nouns','In this reference, omwana means child and abaana means children. Lukenye forms await review.','child','omwana','Luganda reference check (not a Lukenye answer): Which Luganda reference means child?','[{"id":"a","label":"omwana"},{"id":"b","label":"abaana"},{"id":"c","label":"taata"},{"id":"d","label":"omuntu"}]'::jsonb,'a'),
(11,'lesson-11-siblings-and-relatives','Siblings and relatives','Siblings and relatives','Family & nouns','Muganda is used for a sibling or relative in Luganda contexts. Confirm the precise relationship and Lukenye equivalent.','sibling or relative','muganda','Luganda reference check (not a Lukenye answer): Which Luganda reference is commonly used for sibling?','[{"id":"a","label":"muganda"},{"id":"b","label":"ennyumba"},{"id":"c","label":"amazzi"},{"id":"d","label":"okulaba"}]'::jsonb,'a'),
(12,'lesson-12-home-and-household','Home and household','Home and household','Family & nouns','Ennyumba means house in Luganda. Ewaka refers to being at home. Lukenye vocabulary remains pending.','house','ennyumba','Luganda reference check (not a Lukenye answer): What is the Luganda reference for house?','[{"id":"a","label":"ennyumba"},{"id":"b","label":"omuntu"},{"id":"c","label":"taata"},{"id":"d","label":"emmere"}]'::jsonb,'a'),
(13,'lesson-13-people-and-community','People and community','People and community','Family & nouns','Omuntu means person, abantu means people and mukwano means friend in Luganda. These are not Lukenye words.','person','omuntu','Luganda reference check (not a Lukenye answer): Which Luganda reference means person?','[{"id":"a","label":"omuntu"},{"id":"b","label":"abantu"},{"id":"c","label":"mukwano"},{"id":"d","label":"omwana"}]'::jsonb,'a'),
(14,'lesson-14-singular-pronouns','Singular pronouns','Singular pronouns','Pronouns','The Luganda reference forms are nze for I, ggwe for you singular, and ye for he or she.','I','nze','Luganda reference check (not a Lukenye answer): Which Luganda reference means I?','[{"id":"a","label":"nze"},{"id":"b","label":"ggwe"},{"id":"c","label":"ye"},{"id":"d","label":"ffe"}]'::jsonb,'a'),
(15,'lesson-15-plural-pronouns','Plural pronouns','Plural pronouns','Pronouns','The Luganda reference forms are ffe for we, mmwe for you plural, and bo for they.','we','ffe','Luganda reference check (not a Lukenye answer): Which Luganda reference means we?','[{"id":"a","label":"ffe"},{"id":"b","label":"nze"},{"id":"c","label":"ggwe"},{"id":"d","label":"ye"}]'::jsonb,'a'),
(16,'lesson-16-possessive-references','Possessive references','Possessive references','Pronouns','Wange, wo and waffe are common Luganda possessive reference forms. They are not Lukenye rules.','my','wange','Luganda reference check (not a Lukenye answer): Which Luganda reference is commonly used for my?','[{"id":"a","label":"wange"},{"id":"b","label":"wo"},{"id":"c","label":"waffe"},{"id":"d","label":"bo"}]'::jsonb,'a'),
(17,'lesson-17-eating-and-drinking','Eating and drinking','Eating and drinking','Basic verbs','Okulya means to eat and okunywa means to drink in Luganda. Lukenye verbs must be supplied by speakers.','to eat','okulya','Luganda reference check (not a Lukenye answer): What is the Luganda reference for to eat?','[{"id":"a","label":"okulya"},{"id":"b","label":"okunywa"},{"id":"c","label":"okugenda"},{"id":"d","label":"okwogera"}]'::jsonb,'a'),
(18,'lesson-18-movement-verbs','Movement verbs','Movement verbs','Basic verbs','Okugenda means to go and okujja means to come in Luganda. Do not transfer these forms to Lukenye.','to go','okugenda','Luganda reference check (not a Lukenye answer): Which Luganda reference means to go?','[{"id":"a","label":"okugenda"},{"id":"b","label":"okujja"},{"id":"c","label":"okulaba"},{"id":"d","label":"okwebaka"}]'::jsonb,'a'),
(19,'lesson-19-speaking-and-listening','Speaking and listening','Speaking and listening','Basic verbs','Okwogera means to speak and okuwulira means to hear or listen in Luganda.','to speak','okwogera','Luganda reference check (not a Lukenye answer): What is the Luganda reference for to speak?','[{"id":"a","label":"okwogera"},{"id":"b","label":"okuwulira"},{"id":"c","label":"okulya"},{"id":"d","label":"okugenda"}]'::jsonb,'a'),
(20,'lesson-20-everyday-actions','Everyday actions','Everyday actions','Basic verbs','Okwebaka means to sleep and okulaba means to see in Luganda. Lukenye examples await speaker review.','to sleep','okwebaka','Luganda reference check (not a Lukenye answer): Which Luganda reference means to sleep?','[{"id":"a","label":"okwebaka"},{"id":"b","label":"okulaba"},{"id":"c","label":"okunywa"},{"id":"d","label":"okujja"}]'::jsonb,'a'),
(21,'lesson-21-build-a-simple-statement','Build a simple statement','Build a simple statement','Sentence construction','A simple statement can combine a subject, verb and object. Nze ndya emmere is a Luganda example for I eat food.','food','emmere','Luganda reference check (not a Lukenye answer): What is the Luganda reference for food?','[{"id":"a","label":"emmere"},{"id":"b","label":"amazzi"},{"id":"c","label":"taata"},{"id":"d","label":"mukwano"}]'::jsonb,'a'),
(22,'lesson-22-describe-everyday-activities','Describe everyday activities','Describe everyday activities','Sentence construction','Tugenda ewaka is a Luganda reference example meaning We are going home. Lukenye word order needs separate review.','we are going home','Tugenda ewaka','Luganda reference check (not a Lukenye answer): Which phrase is the Luganda reference for We are going home?','[{"id":"a","label":"Tugenda ewaka"},{"id":"b","label":"Nze ndya emmere"},{"id":"c","label":"Simanyi"},{"id":"d","label":"Oli otya?"}]'::jsonb,'a'),
(23,'lesson-23-ask-a-simple-question','Ask a simple question','Ask a simple question','Sentence construction','Ogenda wa? means Where are you going? in the Luganda reference. Lukenye question patterns must be supplied separately.','Where are you going?','Ogenda wa?','Luganda reference check (not a Lukenye answer): What is the Luganda reference for Where are you going?','[{"id":"a","label":"Ogenda wa?"},{"id":"b","label":"Weebale nnyo"},{"id":"c","label":"Ndi bulungi"},{"id":"d","label":"Nze ndya emmere"}]'::jsonb,'a'),
(24,'lesson-24-negation-and-correction','Negation and correction','Negation and correction','Sentence construction','Simanyi means I do not know in Luganda. Do not copy this negative pattern into Lukenye without speaker review.','I do not know','Simanyi','Luganda reference check (not a Lukenye answer): Which Luganda reference means I do not know?','[{"id":"a","label":"Simanyi"},{"id":"b","label":"Ndi bulungi"},{"id":"c","label":"Weebale"},{"id":"d","label":"Oli otya?"}]'::jsonb,'a'),
(25,'lesson-25-review-short-conversation','Review a short conversation','Review a short conversation','Everyday conversations','Review a conversation structure: greet, ask how someone is, respond, introduce a relative and close politely. Luganda examples are only bridge references.','Goodbye','Weeraba','Luganda reference check (not a Lukenye answer): Which Luganda reference is used to say Goodbye?','[{"id":"a","label":"Weeraba"},{"id":"b","label":"Weebale"},{"id":"c","label":"Oli otya?"},{"id":"d","label":"Ndi bulungi"}]'::jsonb,'a')
  ) AS s(lesson_order,slug,title,summary,unit,body,term,translation,question,options,correct_id)
  LOOP
    v_content := jsonb_build_array(
      jsonb_build_object('type','heading','text',r.unit),
      jsonb_build_object('type','paragraph','text',r.body || E'\n\nLuganda is a temporary reference only, not Lukenye. The Lukenye target is awaiting verification by a fluent Bakenye speaker.'),
      jsonb_build_object('type','vocabulary','term',r.term,'translation',r.translation,
        'lukenye_text','Awaiting native-speaker verification','lukenye_status','pending',
        'reference_language','Luganda','reference_status','temporary'),
      jsonb_build_object('type','image','alt','Image placeholder — a learning editor can add or remove an approved illustration.'),
      jsonb_build_object('type','audio','title','Pronunciation placeholder — awaiting a speaker-approved recording','storage_path','')
    );
    INSERT INTO public.learning_lessons
      (course_id,slug,title,summary,lesson_order,estimated_minutes,xp_reward,content,status,review_status,is_demo,published_at)
    VALUES
      (v_course_id,r.slug,r.title,r.summary,r.lesson_order,5,10,v_content,'published','approved',false,now())
    ON CONFLICT DO NOTHING;
    SELECT id INTO v_lesson_id FROM public.learning_lessons
      WHERE course_id=v_course_id AND slug=r.slug;

    INSERT INTO public.learning_exercises
      (lesson_id,exercise_order,exercise_type,prompt,options,explanation,points,is_demo)
    VALUES
      (v_lesson_id,1,'multiple_choice',r.question,r.options,
       'Temporary Luganda bridge reference only. This is not a verified Lukenye translation. A fluent Bakenye speaker must supply and approve the Lukenye equivalent.',1,false)
    ON CONFLICT DO NOTHING;
    SELECT id INTO v_exercise_id FROM public.learning_exercises
      WHERE lesson_id=v_lesson_id AND exercise_order=1;

    INSERT INTO public.learning_answer_keys(exercise_id,correct_answer)
    VALUES (v_exercise_id,to_jsonb(r.correct_id))
    ON CONFLICT DO NOTHING;
  END LOOP;
END
$seed$;
