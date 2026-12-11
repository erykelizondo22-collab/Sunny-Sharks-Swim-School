-- =============================================================================
-- Pools (one per zone) with seasonal operating hours, month-ahead booking,
-- instructor age group (drives legal limits) and an optional break rule.
-- =============================================================================

-- 1. Operating hours: when lessons can be booked, by season. Several rows per season (one per weekday).
CREATE TABLE IF NOT EXISTS public.operating_hours (
  id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  label      TEXT NOT NULL DEFAULT 'Hours',
  start_date DATE NOT NULL,
  end_date   DATE NOT NULL,
  weekday    SMALLINT NOT NULL CHECK (weekday BETWEEN 0 AND 6),   -- 0 = Sunday
  open_time  TIME NOT NULL,
  close_time TIME NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CHECK (end_date >= start_date),
  CHECK (close_time > open_time)
);
CREATE INDEX IF NOT EXISTS idx_operating_hours_dates ON public.operating_hours(start_date, end_date);
ALTER TABLE public.operating_hours ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "read_operating_hours" ON public.operating_hours;
CREATE POLICY "read_operating_hours" ON public.operating_hours FOR SELECT TO authenticated USING (TRUE);
DROP POLICY IF EXISTS "owner_all_operating_hours" ON public.operating_hours;
CREATE POLICY "owner_all_operating_hours" ON public.operating_hours FOR ALL USING (public.is_owner()) WITH CHECK (public.is_owner());

-- Current school-year hours: Mon-Fri 2:00 PM - 6:30 PM
INSERT INTO public.operating_hours (label, start_date, end_date, weekday, open_time, close_time)
SELECT 'School year', DATE '2026-08-01', DATE '2027-06-01', d, TIME '14:00', TIME '18:30'
  FROM generate_series(1, 5) d
 WHERE NOT EXISTS (SELECT 1 FROM public.operating_hours);

-- 2. Settings
INSERT INTO public.app_settings (key, value) VALUES
  ('min_booking_lead_days', '30'::jsonb),
  ('max_booking_days', '90'::jsonb),
  ('break_rule', '{"enabled": false, "after_minutes": 240, "minutes": 30}'::jsonb)
ON CONFLICT (key) DO NOTHING;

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
  END IF;
  NEW.updated_at := NOW();
  RETURN NEW;
END; $$;

-- 3. Instructor age group: drives the legal limits applied by the planner
ALTER TABLE public.instructor_profiles ADD COLUMN IF NOT EXISTS age_group TEXT NOT NULL DEFAULT 'adult';
ALTER TABLE public.instructor_profiles DROP CONSTRAINT IF EXISTS instructor_profiles_age_group_check;
ALTER TABLE public.instructor_profiles ADD CONSTRAINT instructor_profiles_age_group_check CHECK (age_group IN ('adult', '16_17', 'under_16'));
CREATE OR REPLACE FUNCTION public.guard_instructor_profile_update() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NOT NULL AND NOT public.is_owner() THEN
    NEW.hourly_rate_cents := OLD.hourly_rate_cents;
    NEW.mileage_rate_cents_per_mile := OLD.mileage_rate_cents_per_mile;
    NEW.service_zones := OLD.service_zones;
    NEW.max_daily_lessons := OLD.max_daily_lessons;
    NEW.buffer_minutes := OLD.buffer_minutes;
    NEW.is_active := OLD.is_active;
    NEW.hire_date := OLD.hire_date;
    NEW.age_group := OLD.age_group;
  END IF;
  RETURN NEW;
END; $$;

-- 4. Clients book ahead: at least N days out (default 30) and no further than M days (default 90)
CREATE OR REPLACE FUNCTION public.guard_booking_insert() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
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
  NEW.instructor_id := NULL;   -- clients never choose their instructor; the owner assigns after the pool is built

  RETURN NEW;
END; $$;

-- 5. Pool demand: how many lessons are requested at each start time in a zone (counts only, no personal data)
CREATE OR REPLACE FUNCTION public.pool_slot_counts(p_zone TEXT, p_from DATE, p_to DATE)
RETURNS TABLE (slot_start TIMESTAMPTZ, n INT) LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Sign in first'; END IF;
  IF p_to < p_from OR p_to - p_from > 62 THEN RAISE EXCEPTION 'Choose a range of up to 62 days'; END IF;
  RETURN QUERY
    SELECT b.scheduled_start, COUNT(*)::INT
      FROM public.bookings b
     WHERE b.zone_id = p_zone AND b.status IN ('pending', 'confirmed')
       AND (b.scheduled_start AT TIME ZONE 'America/New_York')::DATE BETWEEN p_from AND p_to
     GROUP BY b.scheduled_start;
END; $$;
REVOKE ALL ON FUNCTION public.pool_slot_counts(TEXT, DATE, DATE) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.pool_slot_counts(TEXT, DATE, DATE) TO authenticated, service_role;

-- 6. Booking settings clients need to build the pool's times (app_settings itself is owner-only)
CREATE OR REPLACE FUNCTION public.pool_config() RETURNS JSONB
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT jsonb_build_object(
    'min_booking_lead_days', COALESCE((SELECT value FROM public.app_settings WHERE key = 'min_booking_lead_days'), '30'::jsonb),
    'max_booking_days',      COALESCE((SELECT value FROM public.app_settings WHERE key = 'max_booking_days'), '90'::jsonb),
    'buffer_minutes',        COALESCE((SELECT value FROM public.app_settings WHERE key = 'buffer_minutes'), '5'::jsonb),
    'start_grid_minutes',    COALESCE((SELECT value FROM public.app_settings WHERE key = 'start_grid_minutes'), '5'::jsonb),
    'break_rule',            COALESCE((SELECT value FROM public.app_settings WHERE key = 'break_rule'), '{"enabled": false, "after_minutes": 240, "minutes": 30}'::jsonb)
  )
$$;
REVOKE ALL ON FUNCTION public.pool_config() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.pool_config() TO authenticated, service_role;
