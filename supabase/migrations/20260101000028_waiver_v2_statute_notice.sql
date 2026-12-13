-- =============================================================================
-- 28. Waiver version 2
--   * Notice text now follows Fla. Stat. 744.301(3)(b) word for word (checked against the enrolled 2010 act and the 2013
--     statute text on flsenate.gov): "...RISKS THAT ARE A NATURAL PART OF THE ACTIVITY", three {{party}} placeholders.
--   * Statute only lets a parent waive claims from the INHERENT risks of the activity, and the presumption of validity
--     needs a waiver that "waives no more than allowed". So clauses carry a "for" tag: 'adult' clauses (full negligence release,
--     indemnity, negligent rescue) apply only to an adult swimmer; 'minor' clauses are limited to inherent risks.
--   * sign_waiver() stores only the clauses that applied to this signer, and requires exactly those boxes.
-- =============================================================================
CREATE OR REPLACE FUNCTION public.sign_waiver(
  p_swimmer UUID, p_swimmer_name TEXT, p_dob DATE, p_relationship TEXT, p_signer_name TEXT, p_parent_name TEXT,
  p_phone TEXT, p_text_ok BOOLEAN, p_emergency TEXT, p_email TEXT, p_health JSONB, p_agreed JSONB, p_user_agent TEXT
) RETURNS UUID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v public.waiver_versions%ROWTYPE; v_age INT; v_doc JSONB; v_id UUID; v_need INT; v_have INT; v_who TEXT; v_clauses JSONB;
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

  v_who := CASE WHEN v_age >= 18 THEN 'adult' ELSE 'minor' END;
  SELECT COALESCE(jsonb_agg(c ORDER BY ord), '[]'::jsonb) INTO v_clauses
    FROM jsonb_array_elements(v.clauses) WITH ORDINALITY AS t(c, ord)
   WHERE COALESCE(c ->> 'for', 'all') IN ('all', v_who);
  SELECT jsonb_array_length(v_clauses) INTO v_need;
  SELECT COUNT(*) INTO v_have FROM jsonb_array_elements(v_clauses) c WHERE (p_agreed ->> (c ->> 'id')) = 'true';
  IF v_have <> v_need OR COALESCE(p_agreed ->> 'final', 'false') <> 'true' THEN
    RAISE EXCEPTION 'Please check every box to accept the agreement';
  END IF;

  v_doc := replace(jsonb_build_object(
      'title', v.title, 'released_party', v.released_party, 'notice', CASE WHEN v_age < 18 THEN v.notice ELSE NULL END, 'intro', v.intro, 'clauses', v_clauses,
      'adult_text', CASE WHEN v_age >= 18 THEN v.adult_text ELSE NULL END, 'minor_text', CASE WHEN v_age < 18 THEN v.minor_text ELSE NULL END,
      'final_text', v.final_text, 'version', v.version, 'signer_type', v_who, 'fees', public.waiver_fees()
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

UPDATE public.waiver_versions SET is_current = FALSE WHERE is_current;
INSERT INTO public.waiver_versions (version, title, released_party, notice, intro, clauses, adult_text, minor_text, final_text, requires_resign, notice_verified, is_current)
VALUES (2,
 'Swim Lesson Waiver, Assumption of Risk and Release of Liability Agreement',
 'Sunny Sharks Swim School and Eryk Elizondo',
 $w$NOTICE TO THE MINOR CHILD'S NATURAL GUARDIAN
READ THIS FORM COMPLETELY AND CAREFULLY. YOU ARE AGREEING TO LET YOUR MINOR CHILD ENGAGE IN A POTENTIALLY DANGEROUS ACTIVITY. YOU ARE AGREEING THAT, EVEN IF {{party}} USES REASONABLE CARE IN PROVIDING THIS ACTIVITY, THERE IS A CHANCE YOUR CHILD MAY BE SERIOUSLY INJURED OR KILLED BY PARTICIPATING IN THIS ACTIVITY BECAUSE THERE ARE CERTAIN DANGERS INHERENT IN THE ACTIVITY WHICH CANNOT BE AVOIDED OR ELIMINATED. BY SIGNING THIS FORM YOU ARE GIVING UP YOUR CHILD'S RIGHT AND YOUR RIGHT TO RECOVER FROM {{party}} IN A LAWSUIT FOR ANY PERSONAL INJURY, INCLUDING DEATH, TO YOUR CHILD OR ANY PROPERTY DAMAGE THAT RESULTS FROM THE RISKS THAT ARE A NATURAL PART OF THE ACTIVITY. YOU HAVE THE RIGHT TO REFUSE TO SIGN THIS FORM, AND {{party}} HAS THE RIGHT TO REFUSE TO LET YOUR CHILD PARTICIPATE IF YOU DO NOT SIGN THIS FORM.$w$,
 $w$This agreement covers swimming lessons and related water activities provided by {{party}}, its owners, instructors, agents and employees (together, the "Releasees"). Swimming and water activities have inherent hazards and risks, including drowning, serious injury, illness and even death. Illness includes exposure to contagious illnesses such as COVID-19 and influenza: instructors teach several people a day, which can raise a participant's risk of catching them.$w$,
 jsonb_build_array(
  jsonb_build_object('id', 'dangerous', 'for', 'all', 'text', $w$I understand that SWIMMING IS A POTENTIALLY DANGEROUS ACTIVITY and involves risks of serious injury, death and/or property damage.$w$),
  jsonb_build_object('id', 'release_minor', 'for', 'minor', 'text', $w$As my child's natural guardian, on behalf of my minor child and myself, I RELEASE, WAIVE AND DISCHARGE the Releasees, now and forever, from any claim or cause of action for personal injury, including death, or property damage that results from an inherent risk of swimming lessons and related water activities. "Inherent risk" means a danger or condition that is characteristic of, intrinsic to, or an integral part of the activity and is not eliminated even if the Releasees act with due care in a reasonably prudent manner. It includes a failure by the Releasees to warn me or my child of an inherent risk, and the risk that my child or another participant may act in a negligent or intentional way and contribute to my child's injury or death.$w$),
  jsonb_build_object('id', 'release_adult', 'for', 'adult', 'text', $w$I HEREBY RELEASE, WAIVE, DISCHARGE AND AGREE NOT TO SUE the Releasees from all liability for any loss or damage, and any claim or demand on account of injury to my person or property or resulting in my death, now and forever, arising out of or related to my participation in water activities or other related operations, WHETHER CAUSED BY THE NEGLIGENCE OF THE RELEASEES OR OTHERWISE.$w$),
  jsonb_build_object('id', 'assume_adult', 'for', 'adult', 'text', $w$I HEREBY EXPRESSLY ASSUME FULL RESPONSIBILITY FOR ANY RISK OF BODILY INJURY, WRONGFUL DEATH OR PROPERTY DAMAGE, now and forever, arising out of or related to my participation in these activities, whether foreseen or unforeseen and whether caused by the negligence of the Releasees or otherwise.$w$),
  jsonb_build_object('id', 'rescue_adult', 'for', 'adult', 'text', $w$I acknowledge that injuries I receive may be compounded or increased by negligent rescue operations or procedures of the Releasees. This release extends to all acts of negligence by the Releasees, INCLUDING NEGLIGENT RESCUE OPERATIONS, and is intended to be as broad and inclusive as permitted by the law of the State of Florida.$w$),
  jsonb_build_object('id', 'indemnify_adult', 'for', 'adult', 'text', $w$I AGREE TO INDEMNIFY, SAVE AND HOLD HARMLESS the Releasees from any loss, liability, damage or cost they may incur, now and forever, arising from, out of, or related to my participation in these water activities, WHETHER CAUSED BY THE NEGLIGENCE OF THE RELEASEES OR OTHERWISE.$w$),
  jsonb_build_object('id', 'severable', 'for', 'all', 'text', $w$If any part of this document is found to be unenforceable or invalid, that part is severed and the rest stays in effect. In signing, I am not relying on any oral or written statement by the Releasees other than what is written in this agreement.$w$),
  jsonb_build_object('id', 'emergency', 'for', 'all', 'text', $w$In an emergency, I authorize the instructor to call 911 and to arrange emergency medical care for the swimmer if neither I nor the emergency contact can be reached right away.$w$),
  jsonb_build_object('id', 'accurate', 'for', 'all', 'text', $w$The health and safety information I gave in this form is true and complete to the best of my knowledge, and I will tell {{party}} promptly if it changes.$w$)
 ),
 $w$Adult participants: I declare that I have read this Waiver, Assumption of Risk and Release of Liability Agreement and fully understand that I am giving up substantial rights by signing it. I am aware of its legal consequences. I sign it freely and voluntarily, without any inducement, assurance or guarantee being made to me, and I intend my signature to be a complete release of liability to the greatest extent allowed by law. I declare that I am of legal age and competent to sign this agreement.$w$,
 $w$Minor participants: As parent or guardian, I am signing this document on behalf of my minor child and agree to be bound by its terms. I have read the agreement, fully understand it, understand that I am giving up substantial rights by signing it, and am aware of its legal consequences. I sign it freely and voluntarily, without any inducement, assurance or guarantee being made to me, and I intend my signature to release the Releasees from the claims described above to the greatest extent allowed by Florida law.$w$,
 $w$BY CHECKING THIS BOX, I, THE PARTICIPANT OR PARENT/GUARDIAN OF THE PARTICIPANT, HAVE READ THIS DOCUMENT AND UNDERSTAND IT. I FURTHER UNDERSTAND THAT BY SIGNING THIS RELEASE, I VOLUNTARILY SURRENDER CERTAIN LEGAL RIGHTS.$w$,
 TRUE, TRUE, TRUE);
