-- =============================================================================
-- 38. Waiver: one checkbox, and only the release is required
--   * The signer reads the whole agreement and ticks ONE box (final_text) instead of one box per clause.
--     The stored record says so honestly ({"single_checkbox": true, "final": true}) and still keeps a full copy of the
--     text that applied to this signer, its SHA-256 fingerprint, the typed signature and the server time.
--   * Health answers, phone, email and emergency contact are optional. Still required: swimmer name, date of birth
--     (decides which agreement applies), who is signing, parent/guardian name for a minor, the one box and the typed name.
-- Same signature as before, so the app and the owner view keep working.
-- =============================================================================
CREATE OR REPLACE FUNCTION public.sign_waiver(
  p_swimmer UUID, p_swimmer_name TEXT, p_dob DATE, p_relationship TEXT, p_signer_name TEXT, p_parent_name TEXT,
  p_phone TEXT, p_text_ok BOOLEAN, p_emergency TEXT, p_email TEXT, p_health JSONB, p_agreed JSONB, p_user_agent TEXT
) RETURNS UUID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v public.waiver_versions%ROWTYPE; v_age INT; v_doc JSONB; v_id UUID; v_who TEXT; v_clauses JSONB;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Please sign in first'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.swimmers WHERE id = p_swimmer AND client_id = auth.uid()) THEN
    RAISE EXCEPTION 'That swimmer is not on your account';
  END IF;
  SELECT * INTO v FROM public.waiver_versions WHERE is_current;
  IF NOT FOUND THEN RAISE EXCEPTION 'No waiver has been published yet'; END IF;

  IF btrim(COALESCE(p_swimmer_name, '')) = '' OR btrim(COALESCE(p_signer_name, '')) = '' THEN
    RAISE EXCEPTION 'Please fill in the swimmer name and type your name to sign';
  END IF;
  IF p_dob IS NULL OR p_dob > CURRENT_DATE OR p_dob < DATE '1900-01-01' THEN RAISE EXCEPTION 'Please enter a valid date of birth'; END IF;
  IF p_relationship NOT IN ('self', 'parent', 'guardian') THEN RAISE EXCEPTION 'Please say who is signing'; END IF;
  v_age := date_part('year', age(CURRENT_DATE, p_dob))::INT;
  IF v_age < 18 AND p_relationship = 'self' THEN RAISE EXCEPTION 'A parent or legal guardian must sign for a swimmer under 18'; END IF;
  IF v_age >= 18 AND p_relationship <> 'self' THEN RAISE EXCEPTION 'An adult swimmer signs for themselves'; END IF;
  IF v_age < 18 AND btrim(COALESCE(p_parent_name, '')) = '' THEN RAISE EXCEPTION 'Please enter the responsible parent or guardian name'; END IF;

  IF COALESCE(p_agreed ->> 'final', 'false') <> 'true' THEN
    RAISE EXCEPTION 'Please check the box to accept the agreement';
  END IF;

  v_who := CASE WHEN v_age >= 18 THEN 'adult' ELSE 'minor' END;
  SELECT COALESCE(jsonb_agg(c ORDER BY ord), '[]'::jsonb) INTO v_clauses
    FROM jsonb_array_elements(v.clauses) WITH ORDINALITY AS t(c, ord)
   WHERE COALESCE(c ->> 'for', 'all') IN ('all', v_who);

  v_doc := replace(jsonb_build_object(
      'title', v.title, 'released_party', v.released_party, 'notice', CASE WHEN v_age < 18 THEN v.notice ELSE NULL END, 'intro', v.intro, 'clauses', v_clauses,
      'adult_text', CASE WHEN v_age >= 18 THEN v.adult_text ELSE NULL END, 'minor_text', CASE WHEN v_age < 18 THEN v.minor_text ELSE NULL END,
      'final_text', v.final_text, 'version', v.version, 'signer_type', v_who, 'fees', public.waiver_fees()
    )::TEXT, '{{party}}', trim(both '"' from to_jsonb(v.released_party)::TEXT))::JSONB;

  INSERT INTO public.waiver_signatures (client_id, swimmer_id, waiver_version_id, waiver_version, swimmer_name, swimmer_dob, relationship,
      signer_name, parent_name, phone, text_ok, emergency_contact, email, health, agreed, document, document_hash, user_agent)
  VALUES (auth.uid(), p_swimmer, v.id, v.version, btrim(p_swimmer_name), p_dob, p_relationship,
      btrim(p_signer_name), NULLIF(btrim(COALESCE(p_parent_name, '')), ''), btrim(COALESCE(p_phone, '')), COALESCE(p_text_ok, FALSE),
      btrim(COALESCE(p_emergency, '')), btrim(COALESCE(p_email, '')),
      COALESCE(p_health, '{}'::jsonb), jsonb_build_object('single_checkbox', TRUE, 'final', TRUE), v_doc,
      encode(sha256(convert_to(v_doc::TEXT, 'UTF8')), 'hex'), left(p_user_agent, 300))
  RETURNING id INTO v_id;
  RETURN v_id;
EXCEPTION WHEN unique_violation THEN
  RAISE EXCEPTION 'This swimmer has already signed the current waiver';
END; $$;
REVOKE ALL ON FUNCTION public.sign_waiver(UUID, TEXT, DATE, TEXT, TEXT, TEXT, TEXT, BOOLEAN, TEXT, TEXT, JSONB, JSONB, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.sign_waiver(UUID, TEXT, DATE, TEXT, TEXT, TEXT, TEXT, BOOLEAN, TEXT, TEXT, JSONB, JSONB, TEXT) TO authenticated;
