-- =============================================================================
-- 20. Driving/waiting time can be paid at its own hourly rate (default: the minimum wage),
--     and each pay level has its own drive/wait rate that rises with the level.
--   * pay_levels.travel_rate_cents, instructor_profiles.travel_rate_cents (NULL = same as hourly pay)
--   * pay = hourly rate x lesson minutes + travel rate x paid gap minutes
-- Safe to re-run.
-- =============================================================================
ALTER TABLE public.pay_levels ADD COLUMN IF NOT EXISTS travel_rate_cents INT;
UPDATE public.pay_levels SET travel_rate_cents = GREATEST(public.pay_rule('min_wage_cents', 1500)::INT, 1) WHERE travel_rate_cents IS NULL;
ALTER TABLE public.pay_levels ALTER COLUMN travel_rate_cents SET NOT NULL;
ALTER TABLE public.pay_levels DROP CONSTRAINT IF EXISTS pay_levels_travel_rate_check;
ALTER TABLE public.pay_levels ADD CONSTRAINT pay_levels_travel_rate_check CHECK (travel_rate_cents > 0 AND travel_rate_cents <= 100000);
ALTER TABLE public.instructor_profiles ADD COLUMN IF NOT EXISTS travel_rate_cents INT CHECK (travel_rate_cents IS NULL OR (travel_rate_cents > 0 AND travel_rate_cents <= 100000));
-- instructors already on a level pick up its travel rate
UPDATE public.instructor_profiles ip SET travel_rate_cents = pl.travel_rate_cents FROM public.pay_levels pl WHERE ip.pay_level_id = pl.id;

CREATE OR REPLACE FUNCTION public.guard_pay_level() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_min INT := public.pay_rule('min_wage_cents', 1500)::INT;
BEGIN
  IF NEW.hourly_rate_cents < v_min THEN
    RAISE EXCEPTION 'A pay level can''t be below the minimum wage ($% an hour)', to_char(v_min / 100.0, 'FM990.00');
  END IF;
  IF NEW.travel_rate_cents < v_min THEN
    RAISE EXCEPTION 'Driving and waiting pay can''t be below the minimum wage ($% an hour)', to_char(v_min / 100.0, 'FM990.00');
  END IF;
  NEW.name := btrim(NEW.name);
  RETURN NEW;
END; $$;

CREATE OR REPLACE FUNCTION public.sync_instructor_level_rate() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_rate INT; v_travel INT;
BEGIN
  IF NEW.pay_level_id IS NOT NULL AND (TG_OP = 'INSERT' OR NEW.pay_level_id IS DISTINCT FROM OLD.pay_level_id) THEN
    SELECT hourly_rate_cents, travel_rate_cents INTO v_rate, v_travel FROM public.pay_levels WHERE id = NEW.pay_level_id;
    IF v_rate IS NOT NULL THEN NEW.hourly_rate_cents := v_rate; NEW.travel_rate_cents := v_travel; END IF;
  END IF;
  RETURN NEW;
END; $$;

CREATE OR REPLACE FUNCTION public.propagate_level_rate() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NEW.hourly_rate_cents IS DISTINCT FROM OLD.hourly_rate_cents OR NEW.travel_rate_cents IS DISTINCT FROM OLD.travel_rate_cents THEN
    UPDATE public.instructor_profiles SET hourly_rate_cents = NEW.hourly_rate_cents, travel_rate_cents = NEW.travel_rate_cents WHERE pay_level_id = NEW.id;
  END IF;
  RETURN NEW;
END; $$;

CREATE OR REPLACE FUNCTION public.guard_instructor_profile_update() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_min INT := public.pay_rule('min_wage_cents', 1500)::INT;
BEGIN
  IF auth.uid() IS NOT NULL AND NOT public.is_owner() THEN
    NEW.hourly_rate_cents := OLD.hourly_rate_cents;
    NEW.travel_rate_cents := OLD.travel_rate_cents;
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
  ELSIF NEW.worker_type = 'employee' AND (NEW.hourly_rate_cents < v_min OR COALESCE(NEW.travel_rate_cents, NEW.hourly_rate_cents) < v_min) THEN
    RAISE EXCEPTION 'An employee can''t be paid below the minimum wage ($% an hour)', to_char(v_min / 100.0, 'FM990.00');
  END IF;
  RETURN NEW;
END; $$;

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
    v_duration INT; v_gap INT := 0; v_pay INT; v_mile_pay INT; v_log_id UUID; v_rate INT;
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
    v_rate := COALESCE(ip.hourly_rate_cents, 2000);

    v_start := COALESCE(p_started_at, b.scheduled_start);
    v_end := COALESCE(p_ended_at, b.scheduled_end);
    v_duration := GREATEST(ROUND(EXTRACT(EPOCH FROM (v_end - v_start)) / 60)::INT, 0);
    IF p_status = 'completed' AND ip.worker_type = 'employee' THEN
        v_gap := public.paid_gap_minutes(p_instructor_id, p_booking_id, v_start);
    END IF;
    v_pay := ROUND(v_rate * v_duration / 60.0 + COALESCE(ip.travel_rate_cents, v_rate) * v_gap / 60.0)::INT;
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
