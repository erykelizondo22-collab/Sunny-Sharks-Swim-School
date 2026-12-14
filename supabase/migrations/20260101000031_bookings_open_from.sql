-- Only accept new lessons starting on an owner-set date (2027-02-01)
-- Owner-editable "start accepting lessons on" date
CREATE OR REPLACE FUNCTION public.guard_app_settings() RETURNS TRIGGER
LANGUAGE plpgsql SET search_path = public AS $$
BEGIN
  IF NEW.key = 'buffer_minutes' THEN
    IF jsonb_typeof(NEW.value) <> 'number' OR (NEW.value)::TEXT !~ '^[0-9]+$' OR (NEW.value)::TEXT::INT > 60 THEN
      RAISE EXCEPTION 'Buffer must be a whole number of minutes from 0 to 60';
    END IF;
  ELSIF NEW.key = 'start_grid_minutes' THEN
    IF jsonb_typeof(NEW.value) <> 'number' OR (NEW.value)::TEXT NOT IN ('5', '10') THEN
      RAISE EXCEPTION 'Lessons can start every 5 or every 10 minutes';
    END IF;
  ELSIF NEW.key = 'min_booking_lead_days' THEN
    IF jsonb_typeof(NEW.value) <> 'number' OR (NEW.value)::TEXT !~ '^[0-9]+$' OR (NEW.value)::TEXT::INT > 120 THEN
      RAISE EXCEPTION 'Booking lead time must be a whole number of days from 0 to 120';
    END IF;
  ELSIF NEW.key = 'max_booking_days' THEN
    IF jsonb_typeof(NEW.value) <> 'number' OR (NEW.value)::TEXT !~ '^[0-9]+$' OR (NEW.value)::TEXT::INT NOT BETWEEN 1 AND 365 THEN
      RAISE EXCEPTION 'How far ahead clients can book must be 1 to 365 days';
    END IF;
  ELSIF NEW.key = 'break_rule' THEN
    IF jsonb_typeof(NEW.value) <> 'object' OR jsonb_typeof(NEW.value->'enabled') <> 'boolean'
       OR jsonb_typeof(NEW.value->'after_minutes') <> 'number' OR jsonb_typeof(NEW.value->'minutes') <> 'number'
       OR (NEW.value->>'after_minutes')::NUMERIC NOT BETWEEN 60 AND 600
       OR (NEW.value->>'minutes')::NUMERIC NOT BETWEEN 5 AND 120 THEN
      RAISE EXCEPTION 'Break rule: after 60-600 minutes of teaching, a break of 5-120 minutes';
    END IF;
  ELSIF NEW.key = 'bookings_open_from' THEN
    IF jsonb_typeof(NEW.value) <> 'string' OR (NEW.value #>> '{}') !~ '^\d{4}-\d{2}-\d{2}$' THEN
      RAISE EXCEPTION 'Start date must look like 2027-02-01';
    END IF;
    PERFORM (NEW.value #>> '{}')::DATE;
  END IF;
  NEW.updated_at := NOW();
  RETURN NEW;
END; $$;

-- Booking guard: refuse lessons before the start date
CREATE OR REPLACE FUNCTION public.guard_booking_insert()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE v_len INTERVAL; v_lead INT; v_max INT; v_open DATE;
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

  -- Owner-set date before which no new lessons are accepted (e.g. 2027-02-01)
  BEGIN
    SELECT (value #>> '{}')::DATE INTO v_open FROM public.app_settings WHERE key = 'bookings_open_from';
  EXCEPTION WHEN OTHERS THEN v_open := NULL;
  END;
  IF v_open IS NOT NULL AND (NEW.scheduled_start AT TIME ZONE 'America/New_York')::DATE < v_open THEN
    RAISE EXCEPTION 'We are accepting new lessons starting %', to_char(v_open, 'FMMonth FMDD, YYYY');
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

-- Clients' booking screen also needs the start date
CREATE OR REPLACE FUNCTION public.pool_config() RETURNS JSONB
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT jsonb_build_object(
    'min_booking_lead_days', COALESCE((SELECT value FROM public.app_settings WHERE key = 'min_booking_lead_days'), '30'::jsonb),
    'max_booking_days',      COALESCE((SELECT value FROM public.app_settings WHERE key = 'max_booking_days'), '90'::jsonb),
    'buffer_minutes',        COALESCE((SELECT value FROM public.app_settings WHERE key = 'buffer_minutes'), '5'::jsonb),
    'start_grid_minutes',    COALESCE((SELECT value FROM public.app_settings WHERE key = 'start_grid_minutes'), '5'::jsonb),
    'break_rule',            COALESCE((SELECT value FROM public.app_settings WHERE key = 'break_rule'), '{"enabled": false, "after_minutes": 240, "minutes": 30}'::jsonb),
    'bookings_open_from',    (SELECT value FROM public.app_settings WHERE key = 'bookings_open_from')
  )
$$;
REVOKE ALL ON FUNCTION public.pool_config() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.pool_config() TO authenticated, service_role;

INSERT INTO public.app_settings (key, value) VALUES ('bookings_open_from', '"2027-02-01"'::jsonb)
  ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value;
