-- Bakenye adults-only registration: replace guardian authorization with 18+ attestation.
DROP TRIGGER IF EXISTS bakenye_consume_pre_signup_authorization ON auth.users;
DROP FUNCTION IF EXISTS private.consume_pre_signup_authorization();

CREATE OR REPLACE FUNCTION public.bakenye_before_user_created(event jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
BEGIN
  IF coalesce(event->'user'->'user_metadata'->>'adult_attestation', 'false') <> 'true' THEN
    RETURN jsonb_build_object('error', jsonb_build_object(
      'http_code', 403,
      'message', 'Bakenye is for adults aged 18 and over. Confirm that you are at least 18 to create an account.'
    ));
  END IF;
  RETURN '{}'::jsonb;
END;
$function$;

CREATE OR REPLACE FUNCTION public.guard_member_profile_safety()
RETURNS trigger LANGUAGE plpgsql SET search_path = ''
AS $function$
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.age_band IS NOT NULL OR NEW.age_band_set_at IS NOT NULL THEN
      RAISE EXCEPTION 'Age band must be set after profile creation' USING errcode = '22023';
    END IF;
  ELSE
    IF OLD.age_band IS NOT NULL AND NEW.age_band IS DISTINCT FROM OLD.age_band
       AND NOT (NEW.age_band = '18_plus' AND OLD.age_band IN ('under_13','13_15','16_17')) THEN
      RAISE EXCEPTION 'Age band cannot be changed after it is set' USING errcode = '23514';
    END IF;
    IF OLD.age_band IS NULL AND NEW.age_band IS NOT NULL THEN
      IF NEW.age_band <> '18_plus' THEN
        RAISE EXCEPTION 'Bakenye is for adults aged 18 and over' USING errcode = '22023';
      END IF;
      NEW.age_band_set_at := now();
    END IF;
  END IF;
  IF NEW.is_discoverable AND NEW.age_band <> '18_plus' THEN
    RAISE EXCEPTION 'Adult age band is required for discovery' USING errcode = '23514';
  END IF;
  NEW.updated_at := now();
  RETURN NEW;
END;
$function$;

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
  INSERT INTO private.age_assurance (user_id, age_band, status, dob_asserted_at, updated_at)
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

CREATE OR REPLACE FUNCTION private.is_age_assured(p_user_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $function$
  SELECT EXISTS (
    SELECT 1 FROM private.age_assurance aa
    WHERE aa.user_id = p_user_id AND aa.age_band = '18_plus' AND aa.status = 'verified'
  );
$function$;

INSERT INTO private.age_assurance (user_id, age_band, status, dob_asserted_at, updated_at)
SELECT u.id, '18_plus', 'verified', now(), now()
FROM auth.users u
ON CONFLICT (user_id) DO UPDATE
SET age_band = '18_plus', status = 'verified',
    guardian_email = NULL, consent_token_hash = NULL, consent_expires_at = NULL,
    guardian_email_verified_at = NULL, consented_at = NULL, consent_version = NULL,
    updated_at = now();

INSERT INTO public.member_profiles (user_id, username, display_name, bio, location_label, interests, is_discoverable, show_online_status)
SELECT p.id,
       left(coalesce(nullif(lower(regexp_replace(split_part(coalesce(p.email, 'member'), '@', 1), '[^a-z0-9_]', '', 'g')), ''), 'member'), 15)
         || '_' || left(replace(p.id::text, '-', ''), 8),
       coalesce(nullif(left(btrim(p.name), 40), ''), 'Bakenye learner'),
       '', '', array[]::text[], false, false
FROM public.profiles p
ON CONFLICT (user_id) DO NOTHING;

UPDATE public.member_profiles
SET age_band = '18_plus', age_band_set_at = coalesce(age_band_set_at, now()),
    is_discoverable = false, show_online_status = false, updated_at = now();

DROP FUNCTION IF EXISTS public._age_assurance_clear_guardian_email(uuid);
DROP FUNCTION IF EXISTS public._age_assurance_clear_pending(uuid);
DROP FUNCTION IF EXISTS public._age_assurance_confirm(text, text);
DROP FUNCTION IF EXISTS public._age_assurance_set(uuid, text, text, text, text, timestamptz);
DROP FUNCTION IF EXISTS public._age_assurance_status(uuid);
DROP FUNCTION IF EXISTS public._pre_signup_allow_request(text, text);
DROP FUNCTION IF EXISTS public._pre_signup_cancel(uuid, text);
DROP FUNCTION IF EXISTS public._pre_signup_confirm(text, text);
DROP FUNCTION IF EXISTS public._pre_signup_create(uuid, text, text, text, text, timestamptz);
DROP FUNCTION IF EXISTS public._pre_signup_status(uuid, text);

ALTER TABLE private.age_assurance
  DROP CONSTRAINT IF EXISTS age_assurance_guardian_state,
  DROP CONSTRAINT IF EXISTS age_assurance_age_band_check,
  DROP CONSTRAINT IF EXISTS age_assurance_status_check;

UPDATE private.age_assurance
SET age_band = '18_plus', status = 'verified',
    guardian_email = NULL, consent_token_hash = NULL, consent_expires_at = NULL,
    guardian_email_verified_at = NULL, consented_at = NULL, consent_version = NULL,
    updated_at = now();

ALTER TABLE private.age_assurance
  ADD CONSTRAINT age_assurance_age_band_check CHECK (age_band = '18_plus'),
  ADD CONSTRAINT age_assurance_status_check CHECK (status = 'verified');

ALTER TABLE private.age_assurance
  DROP COLUMN IF EXISTS guardian_email,
  DROP COLUMN IF EXISTS consent_token_hash,
  DROP COLUMN IF EXISTS consent_expires_at,
  DROP COLUMN IF EXISTS guardian_email_verified_at,
  DROP COLUMN IF EXISTS consented_at,
  DROP COLUMN IF EXISTS consent_version;

DROP TABLE IF EXISTS private.pre_signup_authorizations;
DROP TABLE IF EXISTS private.pre_signup_rate_limits;
