-- =============================================================================
-- 27. Late-cancellation fee + live prices in the waiver
--   * cancellation_fees: one row per late-cancelled lesson (owed / paid / waived). Written only by cancel_booking().
--   * cancel_booking(): free before the cutoff (site_config.policies.reschedule_cutoff_hours, min 24); inside the cutoff a
--     CONFIRMED lesson is cancelled and a fee of policies.late_cancel_fee_cents is recorded. Lessons the school has not
--     confirmed yet are always free to cancel. The credit is kept.
--   * waiver_fees(): the package prices and cancellation rule exactly as listed on the site right now. sign_waiver() stores
--     this snapshot inside the signed document, so the family signs the prices that were showing.
--   * guard_booking_insert(): optionally blocks new bookings while a fee is unpaid (policies.block_booking_when_fee_owed).
-- =============================================================================
CREATE TABLE IF NOT EXISTS public.cancellation_fees (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    booking_id UUID NOT NULL UNIQUE REFERENCES public.bookings(id) ON DELETE CASCADE,
    client_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    amount_cents INT NOT NULL CHECK (amount_cents > 0),
    hours_notice NUMERIC(6,2) NOT NULL,
    status TEXT NOT NULL DEFAULT 'owed' CHECK (status IN ('owed', 'paid', 'waived')),
    note TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    resolved_at TIMESTAMPTZ,
    resolved_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL
);
CREATE INDEX IF NOT EXISTS idx_cancel_fees_client ON public.cancellation_fees (client_id, status);
ALTER TABLE public.cancellation_fees ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "read_own_or_owner_cancel_fees" ON public.cancellation_fees;
CREATE POLICY "read_own_or_owner_cancel_fees" ON public.cancellation_fees FOR SELECT TO authenticated USING (client_id = auth.uid() OR public.is_owner());
REVOKE ALL ON public.cancellation_fees FROM PUBLIC, anon;
REVOKE INSERT, UPDATE, DELETE ON public.cancellation_fees FROM authenticated;
GRANT SELECT ON public.cancellation_fees TO authenticated;

CREATE OR REPLACE FUNCTION public.policy_value(p_key TEXT, p_default NUMERIC) RETURNS NUMERIC
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT COALESCE((SELECT NULLIF(value ->> p_key, '')::NUMERIC FROM public.site_config WHERE key = 'policies'), p_default);
$$;
REVOKE ALL ON FUNCTION public.policy_value(TEXT, NUMERIC) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.waiver_fees() RETURNS JSONB
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT jsonb_build_object(
    'packages', COALESCE((SELECT jsonb_agg(jsonb_build_object('name', name, 'lessons', lesson_count, 'price_cents', price_cents, 'group', is_group) ORDER BY display_order, price_cents)
                          FROM public.packages WHERE is_active AND price_cents > 0), '[]'::jsonb),
    'late_cancel_fee_cents', public.policy_value('late_cancel_fee_cents', 0)::INT,
    'cancel_cutoff_hours', GREATEST(24, public.policy_value('reschedule_cutoff_hours', 24))::INT
  );
$$;
REVOKE ALL ON FUNCTION public.waiver_fees() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.waiver_fees() TO authenticated;

CREATE OR REPLACE FUNCTION public.cancel_booking(p_booking UUID) RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE b public.bookings%ROWTYPE; v_hours NUMERIC; v_cut INT; v_fee INT; v_late BOOLEAN;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Please sign in first'; END IF;
  SELECT * INTO b FROM public.bookings WHERE id = p_booking AND client_id = auth.uid() FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Lesson not found'; END IF;
  IF b.status NOT IN ('pending', 'confirmed') THEN RAISE EXCEPTION 'This lesson can no longer be cancelled'; END IF;
  IF b.scheduled_start <= NOW() THEN RAISE EXCEPTION 'This lesson has already started. Please contact us.'; END IF;

  v_cut := GREATEST(24, public.policy_value('reschedule_cutoff_hours', 24))::INT;
  v_fee := GREATEST(0, public.policy_value('late_cancel_fee_cents', 0))::INT;
  v_hours := EXTRACT(EPOCH FROM (b.scheduled_start - NOW())) / 3600.0;
  v_late := b.status = 'confirmed' AND v_hours < v_cut AND v_fee > 0;

  UPDATE public.bookings SET status = 'cancelled',
         cancellation_reason = CASE WHEN v_late THEN 'Late cancellation by client (inside ' || v_cut || ' hours)' ELSE 'Cancelled by client' END
   WHERE id = p_booking;

  IF v_late THEN
    INSERT INTO public.cancellation_fees (booking_id, client_id, amount_cents, hours_notice)
    VALUES (b.id, b.client_id, v_fee, ROUND(v_hours::NUMERIC, 2))
    ON CONFLICT (booking_id) DO NOTHING;
  END IF;
  RETURN jsonb_build_object('late', v_late, 'fee_cents', CASE WHEN v_late THEN v_fee ELSE 0 END);
END; $$;
REVOKE ALL ON FUNCTION public.cancel_booking(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.cancel_booking(UUID) TO authenticated;

CREATE OR REPLACE FUNCTION public.resolve_cancellation_fee(p_fee UUID, p_status TEXT, p_note TEXT) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT public.is_owner() THEN RAISE EXCEPTION 'Owner only'; END IF;
  IF p_status NOT IN ('owed', 'paid', 'waived') THEN RAISE EXCEPTION 'Bad status'; END IF;
  UPDATE public.cancellation_fees SET status = p_status, note = NULLIF(btrim(COALESCE(p_note, '')), ''),
         resolved_at = CASE WHEN p_status = 'owed' THEN NULL ELSE NOW() END,
         resolved_by = CASE WHEN p_status = 'owed' THEN NULL ELSE auth.uid() END
   WHERE id = p_fee;
  IF NOT FOUND THEN RAISE EXCEPTION 'Fee not found'; END IF;
END; $$;
REVOKE ALL ON FUNCTION public.resolve_cancellation_fee(UUID, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.resolve_cancellation_fee(UUID, TEXT, TEXT) TO authenticated;

-- Waiver now stores the price list that was showing when it was signed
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

  v_doc := replace(jsonb_build_object(
      'title', v.title, 'released_party', v.released_party, 'notice', v.notice, 'intro', v.intro, 'clauses', v.clauses,
      'adult_text', v.adult_text, 'minor_text', v.minor_text, 'final_text', v.final_text, 'version', v.version,
      'fees', public.waiver_fees()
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

-- Booking guard: add "unpaid cancellation fee" block (waiver check already there)
CREATE OR REPLACE FUNCTION public.guard_booking_insert()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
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
  IF public.policy_value('block_booking_when_fee_owed', 1) > 0
     AND EXISTS (SELECT 1 FROM public.cancellation_fees f WHERE f.client_id = NEW.client_id AND f.status = 'owed') THEN
    RAISE EXCEPTION 'You have an unpaid late-cancellation fee. Please pay it (or contact us) before booking more lessons';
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

-- Turn the fee on: $20 per late cancellation (the amount in the owner's original form), block booking while unpaid
UPDATE public.site_config SET value = value || '{"late_cancel_fee_cents": 2000, "block_booking_when_fee_owed": 1}'::jsonb WHERE key = 'policies';
