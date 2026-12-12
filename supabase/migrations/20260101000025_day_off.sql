-- =============================================================================
-- 25. Every instructor gets a day off: at most 6 working days in a Monday-Sunday week
--   * app_settings 'max_work_days_per_week' (optional, 1-7, default 6)
--   * can_instructor_take_booking() refuses a lesson that would be the instructor's 7th day that week,
--     so assigning a route, placing a lesson or any other assignment can never break the rule
--   * the "unavailable" error from place_booking now mentions the weekly day off
-- Safe to re-run.
-- =============================================================================
CREATE OR REPLACE FUNCTION public.can_instructor_take_booking(
  p_instructor_id uuid, p_start timestamptz, p_end timestamptz,
  p_exclude_booking_id uuid DEFAULT NULL, p_address_id uuid DEFAULT NULL
) RETURNS boolean
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'public'
AS $function$
DECLARE v_max_daily INT; v_active BOOLEAN; v_conflict_count INT; v_day_bookings INT; v_ls TIMESTAMP; v_le TIMESTAMP; v_addr UUID; v_buf INT;
        v_max_days INT; v_week_days INT;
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

  v_addr := COALESCE(p_address_id, (SELECT address_id FROM public.bookings WHERE id = p_exclude_booking_id));
  SELECT LEAST(60, GREATEST(0, (value)::TEXT::INT)) INTO v_buf FROM public.app_settings WHERE key = 'buffer_minutes';
  v_buf := COALESCE(v_buf, 5);

  SELECT COUNT(*) INTO v_conflict_count FROM public.bookings b
   WHERE b.instructor_id = p_instructor_id
     AND b.id IS DISTINCT FROM p_exclude_booking_id
     AND b.status IN ('pending','confirmed')
     AND b.scheduled_start < p_end   + make_interval(mins => CASE WHEN v_addr IS NOT NULL AND b.address_id = v_addr THEN 0 ELSE v_buf END)
     AND b.scheduled_end   > p_start - make_interval(mins => CASE WHEN v_addr IS NOT NULL AND b.address_id = v_addr THEN 0 ELSE v_buf END);
  IF v_conflict_count > 0 THEN RETURN FALSE; END IF;

  SELECT COUNT(*) INTO v_day_bookings FROM public.bookings b
   WHERE b.instructor_id = p_instructor_id
     AND b.id IS DISTINCT FROM p_exclude_booking_id
     AND b.status IN ('pending','confirmed')
     AND (b.scheduled_start AT TIME ZONE 'America/New_York')::DATE = v_ls::DATE;
  IF v_day_bookings >= COALESCE(v_max_daily, 6) THEN RETURN FALSE; END IF;

  -- Day off: no more than v_max_days different working days in this Monday-Sunday week
  SELECT COALESCE(LEAST(7, GREATEST(1, (value)::TEXT::INT)), 6) INTO v_max_days FROM public.app_settings WHERE key = 'max_work_days_per_week';
  v_max_days := COALESCE(v_max_days, 6);
  SELECT COUNT(DISTINCT (b.scheduled_start AT TIME ZONE 'America/New_York')::DATE) INTO v_week_days FROM public.bookings b
   WHERE b.instructor_id = p_instructor_id
     AND b.id IS DISTINCT FROM p_exclude_booking_id
     AND b.status IN ('pending','confirmed','completed')
     AND date_trunc('week', b.scheduled_start AT TIME ZONE 'America/New_York')::DATE = date_trunc('week', v_ls)::DATE
     AND (b.scheduled_start AT TIME ZONE 'America/New_York')::DATE <> v_ls::DATE;
  IF v_week_days >= v_max_days THEN RETURN FALSE; END IF;

  RETURN TRUE;
END; $function$;

CREATE OR REPLACE FUNCTION public.place_booking(p_booking uuid, p_instructor uuid, p_start timestamptz DEFAULT NULL, p_end timestamptz DEFAULT NULL)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
DECLARE b public.bookings%ROWTYPE; v_start TIMESTAMPTZ; v_end TIMESTAMPTZ;
BEGIN
  IF NOT public.is_owner() THEN RAISE EXCEPTION 'Owner only'; END IF;
  SELECT * INTO b FROM public.bookings WHERE id = p_booking FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Booking not found'; END IF;
  IF b.status NOT IN ('pending', 'confirmed') THEN RAISE EXCEPTION 'This lesson can no longer be assigned'; END IF;

  v_start := b.scheduled_start; v_end := b.scheduled_end;
  IF b.time_pending THEN
    IF p_start IS NULL OR p_end IS NULL THEN RAISE EXCEPTION 'Pick a start time inside the client''s window'; END IF;
    IF p_end - p_start <> b.scheduled_end - b.scheduled_start THEN RAISE EXCEPTION 'The lesson length cannot change'; END IF;
    IF p_start < b.window_start OR p_end > b.window_end THEN RAISE EXCEPTION 'That time is outside the client''s window'; END IF;
    v_start := p_start; v_end := p_end;
  END IF;

  IF NOT public.can_instructor_take_booking(p_instructor, v_start, v_end, p_booking, b.address_id) THEN
    RAISE EXCEPTION 'Instructor is unavailable then (outside their hours, a conflict, the daily limit, or it would be their 7th working day that week: everyone needs a day off)';
  END IF;

  UPDATE public.bookings SET instructor_id = p_instructor, scheduled_start = v_start, scheduled_end = v_end,
         time_pending = FALSE, status = 'confirmed' WHERE id = p_booking;
END; $function$;
