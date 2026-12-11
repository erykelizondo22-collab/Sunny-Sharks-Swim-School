-- =============================================================================
-- 19. Employees only: pay by experience level, paid working time between lessons
--   * pay_levels: named hourly rates (never below the minimum wage in payroll_settings.pay.min_wage_cents)
--   * instructor_profiles.pay_level_id: choosing a level sets the instructor's hourly rate
--   * lesson_logs.paid_gap_minutes: driving/waiting before a lesson is paid; a break of
--     `unpaid_break_minutes` or longer is not (owner setting, default 30)
--   * new instructors default to employee, mileage reimbursement defaults to 0
-- Safe to re-run.
-- =============================================================================

-- 1. Pay rules (owner-editable, in payroll_settings.settings.pay)
UPDATE public.payroll_settings
   SET settings = settings || jsonb_build_object('pay', COALESCE(settings->'pay', '{}'::jsonb) ||
        jsonb_build_object(
          'pay_gaps', COALESCE(settings->'pay'->'pay_gaps', 'true'::jsonb),
          'unpaid_break_minutes', COALESCE(settings->'pay'->'unpaid_break_minutes', '30'::jsonb),
          'min_wage_cents', COALESCE(settings->'pay'->'min_wage_cents', '1500'::jsonb),
          'overtime_after_hours', COALESCE(settings->'pay'->'overtime_after_hours', '40'::jsonb)))
 WHERE id = TRUE;

CREATE OR REPLACE FUNCTION public.pay_rule(p_key TEXT, p_default NUMERIC) RETURNS NUMERIC
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT COALESCE((SELECT (settings->'pay'->>p_key)::numeric FROM public.payroll_settings WHERE id = TRUE), p_default);
$$;
REVOKE ALL ON FUNCTION public.pay_rule(TEXT, NUMERIC) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.pay_rule(TEXT, NUMERIC) TO authenticated, service_role;

-- 2. Pay levels
CREATE TABLE IF NOT EXISTS public.pay_levels (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL CHECK (length(btrim(name)) BETWEEN 1 AND 60),
    hourly_rate_cents INT NOT NULL CHECK (hourly_rate_cents > 0 AND hourly_rate_cents <= 100000),
    sort_order INT NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ DEFAULT NOW()
);
CREATE UNIQUE INDEX IF NOT EXISTS uq_pay_levels_name ON public.pay_levels (lower(btrim(name)));
ALTER TABLE public.pay_levels ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "owner_all_pay_levels" ON public.pay_levels;
CREATE POLICY "owner_all_pay_levels" ON public.pay_levels FOR ALL USING (public.is_owner()) WITH CHECK (public.is_owner());

CREATE OR REPLACE FUNCTION public.guard_pay_level() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_min INT := public.pay_rule('min_wage_cents', 1500)::INT;
BEGIN
  IF NEW.hourly_rate_cents < v_min THEN
    RAISE EXCEPTION 'A pay level can''t be below the minimum wage ($% an hour)', to_char(v_min / 100.0, 'FM990.00');
  END IF;
  NEW.name := btrim(NEW.name);
  RETURN NEW;
END; $$;
DROP TRIGGER IF EXISTS trg_guard_pay_level ON public.pay_levels;
CREATE TRIGGER trg_guard_pay_level BEFORE INSERT OR UPDATE ON public.pay_levels FOR EACH ROW EXECUTE FUNCTION public.guard_pay_level();

INSERT INTO public.pay_levels (name, hourly_rate_cents, sort_order)
SELECT 'Entry level', 2000, 1 WHERE NOT EXISTS (SELECT 1 FROM public.pay_levels);

-- 3. Instructors: level, employee default, no mileage by default
ALTER TABLE public.instructor_profiles ADD COLUMN IF NOT EXISTS pay_level_id UUID REFERENCES public.pay_levels(id) ON DELETE SET NULL;
ALTER TABLE public.instructor_profiles ALTER COLUMN worker_type SET DEFAULT 'employee';
ALTER TABLE public.instructor_profiles ALTER COLUMN mileage_rate_cents_per_mile SET DEFAULT 0;
UPDATE public.instructor_profiles SET worker_type = 'employee' WHERE worker_type <> 'employee';
UPDATE public.instructor_profiles SET mileage_rate_cents_per_mile = 0 WHERE mileage_rate_cents_per_mile IS DISTINCT FROM 0;

-- choosing a level sets the rate (only the owner can change either)
CREATE OR REPLACE FUNCTION public.sync_instructor_level_rate() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_rate INT;
BEGIN
  IF NEW.pay_level_id IS NOT NULL AND (TG_OP = 'INSERT' OR NEW.pay_level_id IS DISTINCT FROM OLD.pay_level_id) THEN
    SELECT hourly_rate_cents INTO v_rate FROM public.pay_levels WHERE id = NEW.pay_level_id;
    IF v_rate IS NOT NULL THEN NEW.hourly_rate_cents := v_rate; END IF;
  END IF;
  RETURN NEW;
END; $$;
DROP TRIGGER IF EXISTS trg_sync_instructor_level_rate ON public.instructor_profiles;
CREATE TRIGGER trg_sync_instructor_level_rate BEFORE INSERT OR UPDATE ON public.instructor_profiles FOR EACH ROW EXECUTE FUNCTION public.sync_instructor_level_rate();

-- a level's rate change moves everyone on that level (past lessons keep the rate they were logged at)
CREATE OR REPLACE FUNCTION public.propagate_level_rate() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NEW.hourly_rate_cents IS DISTINCT FROM OLD.hourly_rate_cents THEN
    UPDATE public.instructor_profiles SET hourly_rate_cents = NEW.hourly_rate_cents WHERE pay_level_id = NEW.id;
  END IF;
  RETURN NEW;
END; $$;
DROP TRIGGER IF EXISTS trg_propagate_level_rate ON public.pay_levels;
CREATE TRIGGER trg_propagate_level_rate AFTER UPDATE ON public.pay_levels FOR EACH ROW EXECUTE FUNCTION public.propagate_level_rate();

CREATE OR REPLACE FUNCTION public.guard_instructor_profile_update() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_min INT := public.pay_rule('min_wage_cents', 1500)::INT;
BEGIN
  IF auth.uid() IS NOT NULL AND NOT public.is_owner() THEN
    NEW.hourly_rate_cents := OLD.hourly_rate_cents;
    NEW.mileage_rate_cents_per_mile := OLD.mileage_rate_cents_per_mile;
    NEW.service_zones := OLD.service_zones;
    NEW.max_daily_lessons := OLD.max_daily_lessons;
    NEW.buffer_minutes := OLD.buffer_minutes;
    NEW.is_active := OLD.is_active;
    NEW.hire_date := OLD.hire_date;
    NEW.show_on_site := OLD.show_on_site;
    NEW.public_title := OLD.public_title;
    NEW.photo_path := OLD.photo_path;
    NEW.worker_type := OLD.worker_type;
    NEW.zelle_contact := OLD.zelle_contact;
    NEW.income_tax_override_pct := OLD.income_tax_override_pct;
    NEW.age_group := OLD.age_group;
    NEW.pay_level_id := OLD.pay_level_id;
  ELSIF NEW.worker_type = 'employee' AND NEW.hourly_rate_cents < v_min THEN
    RAISE EXCEPTION 'An employee can''t be paid below the minimum wage ($% an hour)', to_char(v_min / 100.0, 'FM990.00');
  END IF;
  RETURN NEW;
END; $$;

-- 4. Paid driving/waiting time before a lesson
ALTER TABLE public.lesson_logs ADD COLUMN IF NOT EXISTS paid_gap_minutes INT NOT NULL DEFAULT 0 CHECK (paid_gap_minutes >= 0);

-- Minutes since this instructor's previous lesson that day (ET). 0 for the first lesson of the day,
-- for back to back lessons, and for a gap long enough to be an unpaid break.
CREATE OR REPLACE FUNCTION public.paid_gap_minutes(p_instructor UUID, p_booking UUID, p_start TIMESTAMPTZ)
RETURNS INT LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE v_prev_end TIMESTAMPTZ; v_gap INT; v_break INT := public.pay_rule('unpaid_break_minutes', 30)::INT;
BEGIN
  IF COALESCE((SELECT settings->'pay'->>'pay_gaps' FROM public.payroll_settings WHERE id = TRUE), 'true') = 'false' THEN RETURN 0; END IF;
  SELECT MAX(COALESCE(b.actual_end, b.scheduled_end)) INTO v_prev_end
    FROM public.bookings b
   WHERE b.instructor_id = p_instructor AND b.id <> p_booking
     AND b.status IN ('pending', 'confirmed', 'completed', 'no_show', 'weather_hold')
     AND COALESCE(b.actual_end, b.scheduled_end) <= p_start
     AND (COALESCE(b.actual_end, b.scheduled_end) AT TIME ZONE 'America/New_York')::date = (p_start AT TIME ZONE 'America/New_York')::date;
  IF v_prev_end IS NULL THEN RETURN 0; END IF;
  v_gap := ROUND(EXTRACT(EPOCH FROM (p_start - v_prev_end)) / 60)::INT;
  IF v_gap <= 0 THEN RETURN 0; END IF;
  IF v_break > 0 AND v_gap >= v_break THEN RETURN 0; END IF;
  RETURN v_gap;
END; $$;
REVOKE ALL ON FUNCTION public.paid_gap_minutes(UUID, UUID, TIMESTAMPTZ) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.paid_gap_minutes(UUID, UUID, TIMESTAMPTZ) TO authenticated, service_role;

-- complete_lesson: pay = rate x (lesson minutes + paid gap before it)
CREATE OR REPLACE FUNCTION public.complete_lesson(
    p_booking_id UUID, p_instructor_id UUID, p_status public.booking_status,
    p_started_at TIMESTAMPTZ DEFAULT NULL, p_ended_at TIMESTAMPTZ DEFAULT NULL,
    p_skills TEXT[] DEFAULT '{}', p_progress_notes TEXT DEFAULT NULL, p_next_focus TEXT DEFAULT NULL,
    p_mileage_miles NUMERIC DEFAULT 0, p_weather_flag BOOLEAN DEFAULT FALSE,
    p_safety_incident BOOLEAN DEFAULT FALSE, p_incident_notes TEXT DEFAULT NULL
) RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
    b public.bookings%ROWTYPE;
    ip public.instructor_profiles%ROWTYPE;
    v_start TIMESTAMPTZ; v_end TIMESTAMPTZ;
    v_duration INT; v_gap INT := 0; v_pay INT; v_mile_pay INT; v_log_id UUID;
BEGIN
    IF p_status NOT IN ('completed', 'weather_hold', 'no_show') THEN
        RAISE EXCEPTION 'Invalid status';
    END IF;

    SELECT * INTO b FROM public.bookings
     WHERE id = p_booking_id AND instructor_id = p_instructor_id
     FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'Booking not found'; END IF;
    IF b.status NOT IN ('pending', 'confirmed') THEN
        RAISE EXCEPTION 'Booking cannot be completed in its current state';
    END IF;

    SELECT * INTO ip FROM public.instructor_profiles WHERE id = p_instructor_id;

    v_start := COALESCE(p_started_at, b.scheduled_start);
    v_end := COALESCE(p_ended_at, b.scheduled_end);
    v_duration := GREATEST(ROUND(EXTRACT(EPOCH FROM (v_end - v_start)) / 60)::INT, 0);
    IF p_status = 'completed' AND ip.worker_type = 'employee' THEN
        v_gap := public.paid_gap_minutes(p_instructor_id, p_booking_id, v_start);
    END IF;
    v_pay := ROUND(COALESCE(ip.hourly_rate_cents, 2000) * (v_duration + v_gap) / 60.0)::INT;
    v_mile_pay := ROUND(COALESCE(p_mileage_miles, 0) * COALESCE(ip.mileage_rate_cents_per_mile, 0))::INT;

    INSERT INTO public.lesson_logs (
        booking_id, instructor_id, client_id, swimmer_id, status, started_at, ended_at,
        duration_minutes, paid_gap_minutes, skills_covered, progress_notes, next_focus, instructor_pay_cents,
        mileage_miles, mileage_pay_cents, weather_flag, safety_incident, incident_notes
    ) VALUES (
        p_booking_id, p_instructor_id, b.client_id, b.swimmer_id, p_status, v_start, v_end,
        v_duration, v_gap, p_skills, p_progress_notes, p_next_focus, v_pay,
        COALESCE(p_mileage_miles, 0), v_mile_pay, COALESCE(p_weather_flag, FALSE),
        COALESCE(p_safety_incident, FALSE), p_incident_notes
    ) RETURNING id INTO v_log_id;

    UPDATE public.bookings
       SET status = p_status, actual_start = v_start, actual_end = v_end
     WHERE id = p_booking_id;

    IF p_status = 'completed' THEN
        PERFORM public.decrement_credit(b.credit_id);
    END IF;

    RETURN jsonb_build_object(
        'lessonLogId', v_log_id, 'instructorPayCents', v_pay, 'mileagePayCents', v_mile_pay,
        'durationMinutes', v_duration, 'paidGapMinutes', v_gap
    );
END; $$;
REVOKE ALL ON FUNCTION public.complete_lesson(UUID, UUID, public.booking_status, TIMESTAMPTZ, TIMESTAMPTZ, TEXT[], TEXT, TEXT, NUMERIC, BOOLEAN, BOOLEAN, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.complete_lesson(UUID, UUID, public.booking_status, TIMESTAMPTZ, TIMESTAMPTZ, TEXT[], TEXT, TEXT, NUMERIC, BOOLEAN, BOOLEAN, TEXT) TO service_role;
