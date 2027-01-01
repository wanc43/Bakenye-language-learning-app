ALTER TABLE private.age_assurance RENAME COLUMN dob_asserted_at TO adult_attested_at;

CREATE OR REPLACE FUNCTION private.handle_new_user()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE username_base text; profile_name text;
BEGIN
  IF coalesce(NEW.raw_user_meta_data->>'adult_attestation', 'false') <> 'true' THEN
    RAISE EXCEPTION 'Bakenye is for adults aged 18 and over.' USING errcode = '42501';
  END IF;
  profile_name := coalesce(
    nullif(left(btrim(NEW.raw_user_meta_data->>'display_name'), 40), ''),
    nullif(left(btrim(NEW.raw_user_meta_data->>'full_name'), 40), ''),
    'Bakenye learner'
  );
  INSERT INTO public.profiles (id, email, name, role)
  VALUES (NEW.id, NEW.email, profile_name, 'learner')
  ON CONFLICT (id) DO NOTHING;
  INSERT INTO private.age_assurance (user_id, age_band, status, adult_attested_at, updated_at)
  VALUES (NEW.id, '18_plus', 'verified', now(), now())
  ON CONFLICT (user_id) DO NOTHING;
  username_base := lower(regexp_replace(split_part(coalesce(NEW.email, 'member'), '@', 1), '[^a-z0-9_]', '', 'g'));
  username_base := left(coalesce(nullif(username_base, ''), 'member'), 15);
  INSERT INTO public.member_profiles (user_id, username, display_name, bio, location_label, interests, is_discoverable, show_online_status)
  VALUES (NEW.id, username_base || '_' || left(replace(NEW.id::text, '-', ''), 8),
          profile_name, '', '', array[]::text[], false, false)
  ON CONFLICT (user_id) DO NOTHING;
  UPDATE public.member_profiles
  SET age_band = '18_plus', age_band_set_at = coalesce(age_band_set_at, now()),
      is_discoverable = false, show_online_status = false
  WHERE user_id = NEW.id;
  UPDATE auth.users
  SET raw_user_meta_data = coalesce(raw_user_meta_data, '{}'::jsonb) - 'adult_attestation'
  WHERE id = NEW.id;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION private.enforce_age_assurance_for_community()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE
  row_data jsonb := to_jsonb(NEW);
  participant_id uuid;
  conversation_row record;
BEGIN
  IF TG_TABLE_NAME = 'direct_conversations' THEN
    IF NOT private.is_age_assured((row_data->>'user_one')::uuid)
       OR NOT private.is_age_assured((row_data->>'user_two')::uuid) THEN
      RAISE EXCEPTION 'Only verified adult accounts can use Bakenye community features.' USING errcode = '42501';
    END IF;
  ELSIF TG_TABLE_NAME = 'direct_messages' THEN
    SELECT user_one, user_two INTO conversation_row
    FROM public.direct_conversations
    WHERE id = (row_data->>'conversation_id')::uuid;
    IF conversation_row.user_one IS NULL
       OR NOT private.is_age_assured(conversation_row.user_one)
       OR NOT private.is_age_assured(conversation_row.user_two) THEN
      RAISE EXCEPTION 'Only verified adult accounts can use Bakenye community features.' USING errcode = '42501';
    END IF;
  ELSE
    participant_id := coalesce(
      nullif(row_data->>'user_id','')::uuid,
      nullif(row_data->>'sender_id','')::uuid
    );
    IF participant_id IS NOT NULL AND NOT private.is_age_assured(participant_id) THEN
      RAISE EXCEPTION 'Only verified adult accounts can use Bakenye community features.' USING errcode = '42501';
    END IF;
    IF TG_TABLE_NAME = 'direct_message_requests'
       AND NOT private.is_age_assured((row_data->>'recipient_id')::uuid) THEN
      RAISE EXCEPTION 'The recipient does not have an active adult account.' USING errcode = '42501';
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;
