-- =============================================================================
-- Owner manual entry: log a lesson on behalf of an instructor
-- (complete_lesson itself stays service-role only; this is a thin owner-checked wrapper).
-- Safe to re-run.
-- =============================================================================
CREATE OR REPLACE FUNCTION public.owner_complete_lesson(
    p_booking_id UUID,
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
DECLARE v_instructor UUID;
BEGIN
  IF auth.uid() IS NOT NULL AND NOT public.is_owner() THEN
    RAISE EXCEPTION 'Only the owner can log lessons for an instructor';
  END IF;

  SELECT instructor_id INTO v_instructor FROM public.bookings WHERE id = p_booking_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Booking not found'; END IF;
  IF v_instructor IS NULL THEN RAISE EXCEPTION 'Assign an instructor to this lesson first'; END IF;

  RETURN public.complete_lesson(
    p_booking_id, v_instructor, p_status, p_started_at, p_ended_at, p_skills,
    p_progress_notes, p_next_focus, p_mileage_miles, p_weather_flag, p_safety_incident, p_incident_notes);
END; $$;

REVOKE ALL ON FUNCTION public.owner_complete_lesson(UUID, public.booking_status, TIMESTAMPTZ, TIMESTAMPTZ, TEXT[], TEXT, TEXT, NUMERIC, BOOLEAN, BOOLEAN, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.owner_complete_lesson(UUID, public.booking_status, TIMESTAMPTZ, TIMESTAMPTZ, TEXT[], TEXT, TEXT, NUMERIC, BOOLEAN, BOOLEAN, TEXT) TO authenticated, service_role;
