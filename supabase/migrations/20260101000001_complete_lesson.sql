-- =============================================================================
-- complete_lesson(): atomically log a lesson, update the booking, and spend a credit.
-- Called only by the complete-lesson Edge Function (service role).
-- Safe to run on its own in the SQL Editor if you already ran the initial migration.
-- =============================================================================
CREATE OR REPLACE FUNCTION public.complete_lesson(
    p_booking_id UUID,
    p_instructor_id UUID,
    p_status public.booking_status,
    p_started_at TIMESTAMPTZ DEFAULT NULL,
    p_ended_at TIMESTAMPTZ DEFAULT NULL,
    p_skills TEXT[] DEFAULT '{}',
    p_progress_notes TEXT DEFAULT NULL,
    p_next_focus TEXT DEFAULT NULL,
    p_mileage_miles NUMERIC DEFAULT 0,
    p_weather_flag BOOLEAN DEFAULT FALSE,
    p_safety_incident BOOLEAN DEFAULT FALSE,
    p_incident_notes TEXT DEFAULT NULL
) RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
    b public.bookings%ROWTYPE;
    ip public.instructor_profiles%ROWTYPE;
    v_start TIMESTAMPTZ;
    v_end TIMESTAMPTZ;
    v_duration INT;
    v_pay INT;
    v_mile_pay INT;
    v_log_id UUID;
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
    v_pay := ROUND(COALESCE(ip.hourly_rate_cents, 3500) * v_duration / 60.0)::INT;
    v_mile_pay := ROUND(COALESCE(p_mileage_miles, 0) * COALESCE(ip.mileage_rate_cents_per_mile, 65))::INT;

    INSERT INTO public.lesson_logs (
        booking_id, instructor_id, client_id, swimmer_id, status, started_at, ended_at,
        duration_minutes, skills_covered, progress_notes, next_focus, instructor_pay_cents,
        mileage_miles, mileage_pay_cents, weather_flag, safety_incident, incident_notes
    ) VALUES (
        p_booking_id, p_instructor_id, b.client_id, b.swimmer_id, p_status, v_start, v_end,
        v_duration, p_skills, p_progress_notes, p_next_focus, v_pay,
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
        'lessonLogId', v_log_id,
        'instructorPayCents', v_pay,
        'mileagePayCents', v_mile_pay,
        'durationMinutes', v_duration
    );
END; $$;

-- Only the service role (Edge Function) may call this; it trusts p_instructor_id.
REVOKE ALL ON FUNCTION public.complete_lesson(UUID, UUID, public.booking_status, TIMESTAMPTZ, TIMESTAMPTZ, TEXT[], TEXT, TEXT, NUMERIC, BOOLEAN, BOOLEAN, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.complete_lesson(UUID, UUID, public.booking_status, TIMESTAMPTZ, TIMESTAMPTZ, TEXT[], TEXT, TEXT, NUMERIC, BOOLEAN, BOOLEAN, TEXT) TO service_role;
