-- =============================================================================
-- Gap between an instructor's lessons: drive time + a 5 minute buffer, and no gap at all at the same address.
-- The planner works out the drive time itself (with Google Maps when it is set up). The database enforces the
-- part it can always know: lessons can't overlap, a different address needs at least 5 minutes between lessons,
-- and the same address (for example two siblings) may run back to back.
-- The per-instructor "buffer_minutes" setting is no longer used.
-- =============================================================================
DROP FUNCTION IF EXISTS public.can_instructor_take_booking(UUID, TIMESTAMPTZ, TIMESTAMPTZ, UUID);

CREATE OR REPLACE FUNCTION public.can_instructor_take_booking(
    p_instructor_id UUID, p_start TIMESTAMPTZ, p_end TIMESTAMPTZ, p_exclude_booking_id UUID DEFAULT NULL, p_address_id UUID DEFAULT NULL
) RETURNS BOOLEAN LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE v_max_daily INT; v_active BOOLEAN; v_conflict_count INT; v_day_bookings INT; v_ls TIMESTAMP; v_le TIMESTAMP; v_addr UUID;
BEGIN
  SELECT max_daily_lessons, is_active INTO v_max_daily, v_active
    FROM public.instructor_profiles WHERE id = p_instructor_id;
  IF v_active IS NOT TRUE THEN RETURN FALSE; END IF;

  v_ls := p_start AT TIME ZONE 'America/New_York';
  v_le := p_end   AT TIME ZONE 'America/New_York';
  IF v_ls::DATE <> v_le::DATE THEN RETURN FALSE; END IF;

  IF EXISTS (SELECT 1 FROM public.instructor_availability_months m
              WHERE m.instructor_id = p_instructor_id AND m.month = date_trunc('month', v_ls)::DATE AND m.status = 'approved') THEN
    IF NOT EXISTS (SELECT 1 FROM public.instructor_availability_dates d
                    WHERE d.instructor_id = p_instructor_id AND d.work_date = v_ls::DATE
                      AND d.start_time <= v_ls::TIME AND d.end_time >= v_le::TIME) THEN
      RETURN FALSE;
    END IF;
  ELSIF NOT EXISTS (SELECT 1 FROM public.instructor_availability a
                     WHERE a.instructor_id = p_instructor_id
                       AND a.weekday = EXTRACT(DOW FROM v_ls)::SMALLINT
                       AND a.start_time <= v_ls::TIME AND a.end_time >= v_le::TIME) THEN
    RETURN FALSE;
  END IF;

  -- Where is this lesson? (given, or looked up from the booking being moved)
  v_addr := COALESCE(p_address_id, (SELECT address_id FROM public.bookings WHERE id = p_exclude_booking_id));

  SELECT COUNT(*) INTO v_conflict_count FROM public.bookings b
   WHERE b.instructor_id = p_instructor_id
     AND b.id IS DISTINCT FROM p_exclude_booking_id
     AND b.status IN ('pending','confirmed')
     AND b.scheduled_start < p_end   + make_interval(mins => CASE WHEN v_addr IS NOT NULL AND b.address_id = v_addr THEN 0 ELSE 5 END)
     AND b.scheduled_end   > p_start - make_interval(mins => CASE WHEN v_addr IS NOT NULL AND b.address_id = v_addr THEN 0 ELSE 5 END);
  IF v_conflict_count > 0 THEN RETURN FALSE; END IF;

  SELECT COUNT(*) INTO v_day_bookings FROM public.bookings b
   WHERE b.instructor_id = p_instructor_id
     AND b.id IS DISTINCT FROM p_exclude_booking_id
     AND b.status IN ('pending','confirmed')
     AND (b.scheduled_start AT TIME ZONE 'America/New_York')::DATE = v_ls::DATE;
  IF v_day_bookings >= COALESCE(v_max_daily, 6) THEN RETURN FALSE; END IF;

  RETURN TRUE;
END; $$;

REVOKE ALL ON FUNCTION public.can_instructor_take_booking(UUID, TIMESTAMPTZ, TIMESTAMPTZ, UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.can_instructor_take_booking(UUID, TIMESTAMPTZ, TIMESTAMPTZ, UUID, UUID) TO authenticated, service_role;
