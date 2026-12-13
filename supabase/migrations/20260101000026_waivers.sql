-- =============================================================================
-- 26. Liability waiver, signed per swimmer and saved to the client's account
--   * waiver_versions: the published text (the owner publishes new versions; clients sign the current one)
--   * waiver_signatures: one signed record per swimmer per version. Written ONLY by sign_waiver(), which takes
--     the text from the database (so a client cannot alter what they signed), stamps the server time,
--     and stores a full copy of the signed text plus its SHA-256 fingerprint. No one can edit or delete a signature.
--   * waiver_ok(swimmer): true when the swimmer has signed every version that required a new signature
--   * guard_booking_insert(): clients cannot book a lesson for a swimmer who has not signed
-- Safe to re-run.
-- =============================================================================
CREATE TABLE IF NOT EXISTS public.waiver_versions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    version INT NOT NULL UNIQUE,
    title TEXT NOT NULL,
    released_party TEXT NOT NULL,
    notice TEXT NOT NULL,
    intro TEXT NOT NULL,
    clauses JSONB NOT NULL,
    adult_text TEXT NOT NULL,
    minor_text TEXT NOT NULL,
    final_text TEXT NOT NULL,
    requires_resign BOOLEAN NOT NULL DEFAULT TRUE,
    notice_verified BOOLEAN NOT NULL DEFAULT FALSE,
    is_current BOOLEAN NOT NULL DEFAULT FALSE,
    published_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    published_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL
);
CREATE UNIQUE INDEX IF NOT EXISTS uq_waiver_current ON public.waiver_versions (is_current) WHERE is_current;
ALTER TABLE public.waiver_versions ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "read_waiver_versions" ON public.waiver_versions;
CREATE POLICY "read_waiver_versions" ON public.waiver_versions FOR SELECT TO authenticated USING (TRUE);
REVOKE ALL ON public.waiver_versions FROM PUBLIC, anon;
REVOKE INSERT, UPDATE, DELETE ON public.waiver_versions FROM authenticated;
GRANT SELECT ON public.waiver_versions TO authenticated;

CREATE TABLE IF NOT EXISTS public.waiver_signatures (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    client_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    swimmer_id UUID REFERENCES public.swimmers(id) ON DELETE SET NULL,
    waiver_version_id UUID NOT NULL REFERENCES public.waiver_versions(id),
    waiver_version INT NOT NULL,
    swimmer_name TEXT NOT NULL,
    swimmer_dob DATE NOT NULL,
    relationship TEXT NOT NULL CHECK (relationship IN ('self', 'parent', 'guardian')),
    signer_name TEXT NOT NULL,
    parent_name TEXT,
    phone TEXT NOT NULL,
    text_ok BOOLEAN NOT NULL,
    emergency_contact TEXT NOT NULL,
    email TEXT NOT NULL,
    health JSONB NOT NULL DEFAULT '{}'::jsonb,
    agreed JSONB NOT NULL,
    document JSONB NOT NULL,
    document_hash TEXT NOT NULL,
    user_agent TEXT,
    signed_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE UNIQUE INDEX IF NOT EXISTS uq_waiver_sig_swimmer_version ON public.waiver_signatures (swimmer_id, waiver_version_id) WHERE swimmer_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_waiver_sig_client ON public.waiver_signatures (client_id);
ALTER TABLE public.waiver_signatures ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "read_own_or_owner_waiver_signatures" ON public.waiver_signatures;
CREATE POLICY "read_own_or_owner_waiver_signatures" ON public.waiver_signatures FOR SELECT TO authenticated
  USING (client_id = auth.uid() OR public.is_owner());
REVOKE ALL ON public.waiver_signatures FROM PUBLIC, anon;
REVOKE INSERT, UPDATE, DELETE ON public.waiver_signatures FROM authenticated;
GRANT SELECT ON public.waiver_signatures TO authenticated;

-- Has this swimmer signed every version the owner marked "everyone must sign again"?
CREATE OR REPLACE FUNCTION public.waiver_ok(p_swimmer UUID) RETURNS BOOLEAN
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE v_need INT;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.waiver_versions) THEN RETURN TRUE; END IF;   -- nothing published yet
  SELECT COALESCE(MAX(version), 1) INTO v_need FROM public.waiver_versions WHERE requires_resign;
  RETURN EXISTS (SELECT 1 FROM public.waiver_signatures s WHERE s.swimmer_id = p_swimmer AND s.waiver_version >= v_need);
END; $$;
REVOKE ALL ON FUNCTION public.waiver_ok(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.waiver_ok(UUID) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.sign_waiver(
  p_swimmer UUID, p_swimmer_name TEXT, p_dob DATE, p_relationship TEXT, p_signer_name TEXT, p_parent_name TEXT,
  p_phone TEXT, p_text_ok BOOLEAN, p_emergency TEXT, p_email TEXT, p_health JSONB, p_agreed JSONB, p_user_agent TEXT
) RETURNS UUID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v public.waiver_versions%ROWTYPE; v_age INT; v_doc JSONB; v_id UUID; v_need INT; v_have INT;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Please sign in first'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.swimmers WHERE id = p_swimmer AND client_id = auth.uid()) THEN
    RAISE EXCEPTION 'That swimmer is not on your account';
  END IF;
  SELECT * INTO v FROM public.waiver_versions WHERE is_current;
  IF NOT FOUND THEN RAISE EXCEPTION 'No waiver has been published yet'; END IF;

  IF btrim(COALESCE(p_swimmer_name, '')) = '' OR btrim(COALESCE(p_signer_name, '')) = '' OR btrim(COALESCE(p_phone, '')) = ''
     OR btrim(COALESCE(p_emergency, '')) = '' OR btrim(COALESCE(p_email, '')) = '' THEN
    RAISE EXCEPTION 'Please fill in every required field';
  END IF;
  IF p_dob IS NULL OR p_dob > CURRENT_DATE OR p_dob < DATE '1900-01-01' THEN RAISE EXCEPTION 'Please enter a valid date of birth'; END IF;
  IF p_relationship NOT IN ('self', 'parent', 'guardian') THEN RAISE EXCEPTION 'Please say who is signing'; END IF;
  v_age := date_part('year', age(CURRENT_DATE, p_dob))::INT;
  IF v_age < 18 AND p_relationship = 'self' THEN RAISE EXCEPTION 'A parent or legal guardian must sign for a swimmer under 18'; END IF;
  IF v_age >= 18 AND p_relationship <> 'self' THEN RAISE EXCEPTION 'An adult swimmer signs for themselves'; END IF;
  IF v_age < 18 AND btrim(COALESCE(p_parent_name, '')) = '' THEN RAISE EXCEPTION 'Please enter the responsible parent or guardian name'; END IF;
  IF p_health IS NULL OR p_health->>'good_health' IS NULL OR p_health->>'learning_disability' IS NULL THEN
    RAISE EXCEPTION 'Please answer the health questions';
  END IF;

  SELECT COUNT(*) INTO v_need FROM jsonb_array_elements(v.clauses);
  SELECT COUNT(*) INTO v_have FROM jsonb_array_elements(v.clauses) c WHERE (p_agreed ->> (c ->> 'id')) = 'true';
  IF v_have <> v_need OR COALESCE(p_agreed ->> 'final', 'false') <> 'true' THEN
    RAISE EXCEPTION 'Please check every box to accept the agreement';
  END IF;

  -- The text signed is taken from the database, never from the browser. {{party}} becomes the released party's name.
  v_doc := replace(jsonb_build_object(
      'title', v.title, 'released_party', v.released_party, 'notice', v.notice, 'intro', v.intro, 'clauses', v.clauses,
      'adult_text', v.adult_text, 'minor_text', v.minor_text, 'final_text', v.final_text, 'version', v.version
    )::TEXT, '{{party}}', trim(both '"' from to_jsonb(v.released_party)::TEXT))::JSONB;

  INSERT INTO public.waiver_signatures (client_id, swimmer_id, waiver_version_id, waiver_version, swimmer_name, swimmer_dob, relationship,
      signer_name, parent_name, phone, text_ok, emergency_contact, email, health, agreed, document, document_hash, user_agent)
  VALUES (auth.uid(), p_swimmer, v.id, v.version, btrim(p_swimmer_name), p_dob, p_relationship,
      btrim(p_signer_name), NULLIF(btrim(COALESCE(p_parent_name, '')), ''), btrim(p_phone), COALESCE(p_text_ok, FALSE), btrim(p_emergency), btrim(p_email),
      p_health, p_agreed, v_doc, encode(sha256(convert_to(v_doc::TEXT, 'UTF8')), 'hex'), left(p_user_agent, 300))
  RETURNING id INTO v_id;
  RETURN v_id;
EXCEPTION WHEN unique_violation THEN
  RAISE EXCEPTION 'This swimmer has already signed the current waiver';
END; $$;
REVOKE ALL ON FUNCTION public.sign_waiver(UUID, TEXT, DATE, TEXT, TEXT, TEXT, TEXT, BOOLEAN, TEXT, TEXT, JSONB, JSONB, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.sign_waiver(UUID, TEXT, DATE, TEXT, TEXT, TEXT, TEXT, BOOLEAN, TEXT, TEXT, JSONB, JSONB, TEXT) TO authenticated;

-- Owner publishes a new version (old signatures stay on file, exactly as signed)
CREATE OR REPLACE FUNCTION public.publish_waiver_version(
  p_title TEXT, p_released_party TEXT, p_notice TEXT, p_intro TEXT, p_clauses JSONB, p_adult_text TEXT, p_minor_text TEXT,
  p_final_text TEXT, p_requires_resign BOOLEAN, p_notice_verified BOOLEAN
) RETURNS INT
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_next INT;
BEGIN
  IF NOT public.is_owner() THEN RAISE EXCEPTION 'Owner only'; END IF;
  IF btrim(COALESCE(p_title, '')) = '' OR btrim(COALESCE(p_released_party, '')) = '' OR btrim(COALESCE(p_notice, '')) = ''
     OR btrim(COALESCE(p_intro, '')) = '' OR btrim(COALESCE(p_adult_text, '')) = '' OR btrim(COALESCE(p_minor_text, '')) = ''
     OR btrim(COALESCE(p_final_text, '')) = '' THEN RAISE EXCEPTION 'Every part of the waiver needs text'; END IF;
  IF jsonb_typeof(p_clauses) <> 'array' OR jsonb_array_length(p_clauses) = 0 THEN RAISE EXCEPTION 'Add at least one agreement box'; END IF;
  IF EXISTS (SELECT 1 FROM jsonb_array_elements(p_clauses) c WHERE btrim(COALESCE(c ->> 'id', '')) = '' OR btrim(COALESCE(c ->> 'text', '')) = '') THEN
    RAISE EXCEPTION 'Every agreement box needs an id and text';
  END IF;
  SELECT COALESCE(MAX(version), 0) + 1 INTO v_next FROM public.waiver_versions;
  UPDATE public.waiver_versions SET is_current = FALSE WHERE is_current;
  INSERT INTO public.waiver_versions (version, title, released_party, notice, intro, clauses, adult_text, minor_text, final_text, requires_resign, notice_verified, is_current, published_by)
  VALUES (v_next, btrim(p_title), btrim(p_released_party), btrim(p_notice), btrim(p_intro), p_clauses, btrim(p_adult_text), btrim(p_minor_text), btrim(p_final_text),
          COALESCE(p_requires_resign, TRUE), COALESCE(p_notice_verified, FALSE), TRUE, auth.uid());
  RETURN v_next;
END; $$;
REVOKE ALL ON FUNCTION public.publish_waiver_version(TEXT, TEXT, TEXT, TEXT, JSONB, TEXT, TEXT, TEXT, BOOLEAN, BOOLEAN) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.publish_waiver_version(TEXT, TEXT, TEXT, TEXT, JSONB, TEXT, TEXT, TEXT, BOOLEAN, BOOLEAN) TO authenticated;

-- Version 1: built from the owner's Google Form (typos fixed, COVID-only wording widened to contagious illness,
-- outdated fees section removed). The notice below follows the substance of Fla. Stat. 744.301(3)(b) and MUST be checked
-- against the exact statutory wording by the owner's attorney, then re-published with "attorney confirmed".
INSERT INTO public.waiver_versions (version, title, released_party, notice, intro, clauses, adult_text, minor_text, final_text, requires_resign, notice_verified, is_current)
SELECT 1,
 'Swim Lesson Waiver of Claims, Express Assumption of Risk, Release of Liability and Indemnity Agreement',
 'Sunny Sharks Swim School and Eryk Elizondo',
 $w$NOTICE TO THE MINOR CHILD'S NATURAL GUARDIAN: READ THIS FORM COMPLETELY AND CAREFULLY. YOU ARE AGREEING TO LET YOUR MINOR CHILD ENGAGE IN A POTENTIALLY DANGEROUS ACTIVITY. YOU ARE AGREEING THAT, EVEN IF {{party}} USES REASONABLE CARE IN PROVIDING THIS ACTIVITY, THERE IS A CHANCE YOUR CHILD MAY BE SERIOUSLY INJURED OR KILLED BY PARTICIPATING IN THIS ACTIVITY BECAUSE THERE ARE CERTAIN DANGERS INHERENT IN THE ACTIVITY WHICH CANNOT BE AVOIDED OR ELIMINATED. BY SIGNING THIS FORM YOU ARE GIVING UP YOUR CHILD'S RIGHT AND YOUR RIGHT TO RECOVER FROM {{party}} IN A LAWSUIT FOR ANY PERSONAL INJURY, INCLUDING DEATH, TO YOUR CHILD OR ANY PROPERTY DAMAGE THAT RESULTS FROM THE RISKS THAT ARE INHERENT IN THE ACTIVITY. YOU HAVE THE RIGHT TO REFUSE TO SIGN THIS FORM, AND {{party}} HAS THE RIGHT TO REFUSE TO LET YOUR CHILD PARTICIPATE IF YOU DO NOT SIGN THIS FORM.$w$,
 $w$As the participant, or the parent or guardian of the participant, in swimming lessons and related water activities provided by {{party}}, its instructors, agents and employees (together, the "Releasees"), I affirm and acknowledge the inherent hazards and risks associated with water activities. I fully understand that these risks include, but are not limited to, drowning, severe injury, illness and even death. Illness includes exposure to contagious illnesses such as COVID-19 and influenza: instructors teach multiple people daily, which puts participants at a higher risk of contracting them. I HEREBY ACKNOWLEDGE, for the participant named in this form, for myself, and for any other persons affiliated with me:$w$,
 jsonb_build_array(
  jsonb_build_object('id', 'dangerous', 'text', $w$SWIMMING IS A POTENTIALLY DANGEROUS ACTIVITY and involves risks of serious injury, death and/or property damage.$w$),
  jsonb_build_object('id', 'release', 'text', $w$I HEREBY RELEASE, WAIVE, DISCHARGE AND AGREE NOT TO SUE the Releasees from all liability resulting in any loss or damage, and any claim or demand on account of injury to my person or property or resulting in my death, now and forever, arising out of or related to participation in water activities or other related operations that may occur, whether caused by the negligence of the Releasees or otherwise.$w$),
  jsonb_build_object('id', 'assume', 'text', $w$I HEREBY EXPRESSLY ASSUME FULL RESPONSIBILITY FOR ANY RISK OF BODILY INJURY, WRONGFUL DEATH OR PROPERTY DAMAGE, now and forever, arising out of or related to participation in these activities, swimming, or other related operations, whether foreseen or unforeseen and whether caused by the negligence of the Releasees or otherwise.$w$),
  jsonb_build_object('id', 'rescue', 'text', $w$I HEREBY ACKNOWLEDGE that injuries received may be compounded or increased by negligent rescue operations or procedures of the Releasees, and I agree that this Waiver of Claims, Express Assumption of Risk, Release of Liability and Indemnity Agreement extends to all acts of negligence by the Releasees, INCLUDING NEGLIGENT RESCUE OPERATIONS, and is intended to be as broad and inclusive as permitted by the law of the State of Florida, in which the activities are conducted.$w$),
  jsonb_build_object('id', 'indemnify', 'text', $w$I EXPRESSLY AGREE TO INDEMNIFY, SAVE AND HOLD HARMLESS the Releasees from any loss, liability, damage or cost they may incur, now and forever, arising from, out of, or related to swimming or participation in these water activities, whether caused by the negligence of the Releasees or otherwise.$w$),
  jsonb_build_object('id', 'severable', 'text', $w$If any provision of this document is found to be unenforceable or invalid, that provision shall be severed from this contract, and the remainder will be construed as though the unenforceable provision had never been contained in this document. In signing, I am not relying on any oral or written representation or statement made by the Releasees other than what is set out in this agreement.$w$),
  jsonb_build_object('id', 'emergency', 'text', $w$In an emergency, I authorize the instructor to call 911 and to arrange emergency medical care for the swimmer if neither I nor the emergency contact can be reached right away.$w$),
  jsonb_build_object('id', 'accurate', 'text', $w$The health and safety information I gave in this form is true and complete to the best of my knowledge, and I will tell {{party}} promptly if it changes.$w$)
 ),
 $w$Adult participants: I hereby declare that I have read the Waiver of Claims, Express Assumption of Risk, Release of Liability and Indemnity Agreement and fully understand that I have given up substantial rights by signing it. I am aware of its legal consequences, and I have signed it freely and voluntarily, without inducement, assurance or guarantee being made to me, and I intend my signature to be a complete and unconditional release of all liability to the greatest extent allowed by law. I declare that I am of legal age and competent to sign this agreement.$w$,
 $w$Minor participants: As parent or guardian, I am signing this document on behalf of my minor child and agree to be specifically bound to all the terms and conditions of this agreement. I have read the agreement, fully understand its terms, understand that I have given up substantial rights by signing it, and am aware of its legal consequences. I have signed this document freely and voluntarily, without inducement, assurance or guarantee being made to me. I intend my signature to be a complete and unconditional release of all liability to the greatest extent allowed by law, and further agree to indemnify and save and hold harmless the Releasees.$w$,
 $w$BY CHECKING THIS BOX, I, THE PARTICIPANT OR PARENT/GUARDIAN OF THE PARTICIPANT, HAVE READ THIS DOCUMENT AND UNDERSTAND IT. I FURTHER UNDERSTAND THAT BY SIGNING THIS RELEASE, I VOLUNTARILY SURRENDER CERTAIN LEGAL RIGHTS.$w$,
 TRUE, FALSE, TRUE
WHERE NOT EXISTS (SELECT 1 FROM public.waiver_versions);

-- Clients cannot book a lesson for a swimmer who has not signed the waiver
CREATE OR REPLACE FUNCTION public.guard_booking_insert()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
DECLARE v_len INTERVAL; v_lead INT; v_max INT;
BEGIN
  IF auth.uid() IS NULL OR public.is_owner() THEN RETURN NEW; END IF;

  v_len := NEW.scheduled_end - NEW.scheduled_start;
  IF NEW.window_start IS NOT NULL THEN
    IF NEW.window_end IS NULL OR NEW.window_end < NEW.window_start + v_len
       OR NEW.window_end > NEW.window_start + INTERVAL '3 hours'
       OR (NEW.window_start AT TIME ZONE 'America/New_York')::DATE <> (NEW.window_end AT TIME ZONE 'America/New_York')::DATE THEN
      RAISE EXCEPTION 'Choose a window of up to 3 hours within one day';
    END IF;
    NEW.scheduled_start := NEW.window_start;
    NEW.scheduled_end := NEW.window_start + v_len;
    NEW.time_pending := TRUE;
    NEW.instructor_id := NULL;
  ELSE
    NEW.window_end := NULL; NEW.time_pending := FALSE;
  END IF;

  IF NEW.scheduled_start <= NOW() THEN RAISE EXCEPTION 'Booking must be in the future'; END IF;

  IF NOT public.waiver_ok(NEW.swimmer_id) THEN
    RAISE EXCEPTION 'Please sign the liability waiver for this swimmer before booking lessons';
  END IF;

  SELECT COALESCE(LEAST(120, GREATEST(0, (value)::TEXT::INT)), 30) INTO v_lead FROM public.app_settings WHERE key = 'min_booking_lead_days';
  SELECT COALESCE(LEAST(365, GREATEST(1, (value)::TEXT::INT)), 90) INTO v_max FROM public.app_settings WHERE key = 'max_booking_days';
  v_lead := COALESCE(v_lead, 30); v_max := COALESCE(v_max, 90);
  IF (NEW.scheduled_start AT TIME ZONE 'America/New_York')::DATE < ((NOW() AT TIME ZONE 'America/New_York')::DATE + v_lead) THEN
    RAISE EXCEPTION 'Lessons must be booked at least % days ahead so we can confirm your instructor', v_lead;
  END IF;
  IF (NEW.scheduled_start AT TIME ZONE 'America/New_York')::DATE > ((NOW() AT TIME ZONE 'America/New_York')::DATE + v_max) THEN
    RAISE EXCEPTION 'Lessons can be booked up to % days ahead', v_max;
  END IF;

  NEW.status := 'pending';
  SELECT ca.zone_id INTO NEW.zone_id FROM public.client_addresses ca WHERE ca.id = NEW.address_id;
  SELECT cc.package_id INTO NEW.package_id FROM public.client_credits cc WHERE cc.id = NEW.credit_id;
  NEW.reschedule_count := 0; NEW.last_rescheduled_at := NULL;
  NEW.actual_start := NULL; NEW.actual_end := NULL;
  NEW.cancellation_reason := NULL; NEW.cancelled_by := NULL; NEW.cancelled_at := NULL;
  NEW.weather_hold_reason := NULL;
  NEW.instructor_id := NULL;

  RETURN NEW;
END; $function$;
