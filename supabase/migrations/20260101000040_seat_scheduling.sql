-- =============================================================================
-- 40. Seat scheduling.
--   * A SEAT is one instructor's schedule: a named instructor, or an open "fill schedule" seat (no one assigned yet).
--     Each seat covers chosen zones and has weekly hours (its own, or the assigned instructor's availability).
--   * Clients only see times that fit a seat: lessons start on the 5 minute grid, and between two lessons the
--     instructor needs drive time (zone to zone, max 15 minutes) + a buffer (5 minutes). The same address needs none.
--       Example: lesson 2:30-3:00, 15 minutes driving + 5 minute buffer -> the next lesson can start at 3:20.
--   * No time for their zone -> the client joins a waitlist, which the owner sees.
--   * Bookings are saved straight into a seat. The old "free for all" insert and the client reschedule are closed.
-- Safe to re-run.
-- =============================================================================

-- ---- Tables ----------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.seats (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name          TEXT NOT NULL,
  instructor_id UUID REFERENCES public.instructor_profiles(id) ON DELETE SET NULL,
  hours_source  TEXT NOT NULL DEFAULT 'seat' CHECK (hours_source IN ('seat', 'instructor')),
  is_active     BOOLEAN NOT NULL DEFAULT TRUE,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE TABLE IF NOT EXISTS public.seat_zones (
  seat_id UUID NOT NULL REFERENCES public.seats(id) ON DELETE CASCADE,
  zone_id TEXT NOT NULL REFERENCES public.zones(id) ON DELETE CASCADE,
  PRIMARY KEY (seat_id, zone_id)
);
CREATE TABLE IF NOT EXISTS public.seat_hours (
  id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  seat_id    UUID NOT NULL REFERENCES public.seats(id) ON DELETE CASCADE,
  weekday    SMALLINT NOT NULL CHECK (weekday BETWEEN 0 AND 6),   -- 0 = Sunday
  start_time TIME NOT NULL,
  end_time   TIME NOT NULL,
  CHECK (end_time > start_time)
);
CREATE INDEX IF NOT EXISTS idx_seat_hours_seat ON public.seat_hours (seat_id, weekday);
CREATE INDEX IF NOT EXISTS idx_seats_instructor ON public.seats (instructor_id);

CREATE TABLE IF NOT EXISTS public.waitlist (
  id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  client_id  UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  address_id UUID NOT NULL REFERENCES public.client_addresses(id) ON DELETE CASCADE,
  swimmer_id UUID REFERENCES public.swimmers(id) ON DELETE SET NULL,
  zone_id    TEXT,
  weekdays   SMALLINT[] NOT NULL DEFAULT '{}',
  note       TEXT,
  status     TEXT NOT NULL DEFAULT 'waiting' CHECK (status IN ('waiting', 'booked', 'cancelled')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_waitlist_zone ON public.waitlist (zone_id, status);
CREATE UNIQUE INDEX IF NOT EXISTS uq_waitlist_one_waiting ON public.waitlist (address_id) WHERE status = 'waiting';

ALTER TABLE public.bookings ADD COLUMN IF NOT EXISTS seat_id UUID REFERENCES public.seats(id) ON DELETE SET NULL;
CREATE INDEX IF NOT EXISTS idx_bookings_seat_start ON public.bookings (seat_id, scheduled_start);

ALTER TABLE public.seats      ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.seat_zones ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.seat_hours ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.waitlist   ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS owner_all_seats ON public.seats;
CREATE POLICY owner_all_seats ON public.seats FOR ALL USING (public.is_owner()) WITH CHECK (public.is_owner());
DROP POLICY IF EXISTS owner_all_seat_zones ON public.seat_zones;
CREATE POLICY owner_all_seat_zones ON public.seat_zones FOR ALL USING (public.is_owner()) WITH CHECK (public.is_owner());
DROP POLICY IF EXISTS owner_all_seat_hours ON public.seat_hours;
CREATE POLICY owner_all_seat_hours ON public.seat_hours FOR ALL USING (public.is_owner()) WITH CHECK (public.is_owner());
DROP POLICY IF EXISTS owner_all_waitlist ON public.waitlist;
CREATE POLICY owner_all_waitlist ON public.waitlist FOR ALL USING (public.is_owner()) WITH CHECK (public.is_owner());
DROP POLICY IF EXISTS client_own_waitlist ON public.waitlist;
CREATE POLICY client_own_waitlist ON public.waitlist FOR SELECT USING (client_id = auth.uid());

-- ---- Settings: drive cap, same-zone drive, buffer ----------------------------
INSERT INTO public.app_settings (key, value) VALUES
  ('max_drive_minutes', '15'::jsonb),
  ('same_zone_drive_minutes', '10'::jsonb)
ON CONFLICT (key) DO NOTHING;
UPDATE public.app_settings SET value = '5'::jsonb WHERE key = 'buffer_minutes';

-- ---- Helpers ---------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.setting_int(p_key TEXT, p_default INT) RETURNS INT
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE v INT;
BEGIN
  BEGIN SELECT (value #>> '{}')::INT INTO v FROM public.app_settings WHERE key = p_key;
  EXCEPTION WHEN OTHERS THEN v := NULL; END;
  RETURN COALESCE(v, p_default);
END; $$;

-- Minutes of driving between two zones (same zone = the same-zone setting); NULL if unknown
CREATE OR REPLACE FUNCTION public.drive_minutes(p_from TEXT, p_to TEXT) RETURNS INT
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT CASE WHEN p_from IS NULL OR p_to IS NULL THEN NULL
              WHEN p_from = p_to THEN public.setting_int('same_zone_drive_minutes', 10)
              ELSE COALESCE((SELECT (drive_time_minutes_to ->> p_to)::INT FROM public.zones WHERE id = p_from),
                            (SELECT (drive_time_minutes_to ->> p_from)::INT FROM public.zones WHERE id = p_to)) END
$$;

-- The hours a seat works on one date: the instructor's own availability, or the hours set on the seat
CREATE OR REPLACE FUNCTION public.seat_windows(p_seat UUID, p_date DATE) RETURNS TABLE (w_start TIME, w_end TIME)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE s public.seats%ROWTYPE;
BEGIN
  SELECT * INTO s FROM public.seats WHERE id = p_seat;
  IF NOT FOUND THEN RETURN; END IF;
  IF s.hours_source = 'instructor' AND s.instructor_id IS NOT NULL THEN
    IF EXISTS (SELECT 1 FROM public.instructor_availability_months m
                WHERE m.instructor_id = s.instructor_id AND m.month = date_trunc('month', p_date)::DATE AND m.status = 'approved') THEN
      RETURN QUERY SELECT d.start_time, d.end_time FROM public.instructor_availability_dates d
                    WHERE d.instructor_id = s.instructor_id AND d.work_date = p_date;
    ELSE
      RETURN QUERY SELECT a.start_time, a.end_time FROM public.instructor_availability a
                    WHERE a.instructor_id = s.instructor_id AND a.weekday = EXTRACT(DOW FROM p_date)::SMALLINT;
    END IF;
  ELSE
    RETURN QUERY SELECT h.start_time, h.end_time FROM public.seat_hours h
                  WHERE h.seat_id = s.id AND h.weekday = EXTRACT(DOW FROM p_date)::SMALLINT;
  END IF;
END; $$;

-- The one rule book. Returns -1 if the lesson does not fit this seat, otherwise how many spare minutes it leaves
-- next to the nearest lesson (0 = perfectly tight; 9999 = the seat has no other lesson that day).
CREATE OR REPLACE FUNCTION public.seat_slot_check(p_seat UUID, p_address UUID, p_start TIMESTAMPTZ, p_end TIMESTAMPTZ, p_exclude UUID DEFAULT NULL)
RETURNS INT LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE
  s public.seats%ROWTYPE; a public.client_addresses%ROWTYPE; ins public.instructor_profiles%ROWTYPE;
  v_ls TIMESTAMP; v_le TIMESTAMP; v_date DATE; v_buf INT; v_cap INT; v_grid INT; v_drive INT; v_n INT; v_days INT; v_wk DATE;
  prv RECORD; nxt RECORD; v_slack INT := 9999; v_need INT;
BEGIN
  SELECT * INTO s FROM public.seats WHERE id = p_seat AND is_active;
  IF NOT FOUND THEN RETURN -1; END IF;
  SELECT * INTO a FROM public.client_addresses WHERE id = p_address;
  IF NOT FOUND OR a.zone_id IS NULL THEN RETURN -1; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.seat_zones z WHERE z.seat_id = s.id AND z.zone_id = a.zone_id) THEN RETURN -1; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.zones WHERE id = a.zone_id AND is_active) THEN RETURN -1; END IF;

  v_ls := p_start AT TIME ZONE 'America/New_York';
  v_le := p_end   AT TIME ZONE 'America/New_York';
  IF v_ls::DATE <> v_le::DATE OR p_end <= p_start THEN RETURN -1; END IF;
  v_date := v_ls::DATE;
  v_grid := GREATEST(1, public.setting_int('start_grid_minutes', 5));
  IF v_ls <> date_trunc('minute', v_ls) OR (EXTRACT(MINUTE FROM v_ls)::INT % v_grid) <> 0 THEN RETURN -1; END IF;

  IF s.instructor_id IS NOT NULL THEN
    SELECT * INTO ins FROM public.instructor_profiles WHERE id = s.instructor_id;
    IF NOT FOUND OR ins.is_active IS NOT TRUE OR ins.taking_lessons IS NOT TRUE THEN RETURN -1; END IF;
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.seat_windows(s.id, v_date) w WHERE w.w_start <= v_ls::TIME AND w.w_end >= v_le::TIME) THEN RETURN -1; END IF;

  v_buf := public.setting_int('buffer_minutes', 5);
  v_cap := public.setting_int('max_drive_minutes', 15);

  -- No overlap with any lesson of this seat (or of its instructor), buffer included unless it is the same address
  IF EXISTS (
    SELECT 1 FROM public.bookings b
     WHERE (b.seat_id = s.id OR (s.instructor_id IS NOT NULL AND b.instructor_id = s.instructor_id))
       AND b.id IS DISTINCT FROM p_exclude AND b.status IN ('pending', 'confirmed') AND NOT b.time_pending
       AND (b.scheduled_start AT TIME ZONE 'America/New_York')::DATE = v_date
       AND b.scheduled_start < p_end   + make_interval(mins => CASE WHEN b.address_id = p_address THEN 0 ELSE v_buf END)
       AND b.scheduled_end   > p_start - make_interval(mins => CASE WHEN b.address_id = p_address THEN 0 ELSE v_buf END)
  ) THEN RETURN -1; END IF;

  -- Daily limit
  SELECT COUNT(*) INTO v_n FROM public.bookings b
   WHERE (b.seat_id = s.id OR (s.instructor_id IS NOT NULL AND b.instructor_id = s.instructor_id))
     AND b.id IS DISTINCT FROM p_exclude AND b.status IN ('pending', 'confirmed')
     AND (b.scheduled_start AT TIME ZONE 'America/New_York')::DATE = v_date;
  IF v_n >= COALESCE(ins.max_daily_lessons, 8) THEN RETURN -1; END IF;

  -- Everyone needs a day off: at most N working days in a Monday-Sunday week
  IF s.instructor_id IS NOT NULL THEN
    v_wk := date_trunc('week', v_date)::DATE;
    SELECT COUNT(DISTINCT (b.scheduled_start AT TIME ZONE 'America/New_York')::DATE) INTO v_days FROM public.bookings b
     WHERE b.instructor_id = s.instructor_id AND b.id IS DISTINCT FROM p_exclude AND b.status IN ('pending', 'confirmed')
       AND (b.scheduled_start AT TIME ZONE 'America/New_York')::DATE BETWEEN v_wk AND v_wk + 6
       AND (b.scheduled_start AT TIME ZONE 'America/New_York')::DATE <> v_date;
    IF v_days + 1 > public.setting_int('max_work_days_per_week', 6) THEN RETURN -1; END IF;
  END IF;

  -- The lesson right before: enough time to drive there (max drive minutes) plus the buffer
  SELECT b.address_id, b.scheduled_end AS t, COALESCE(b.zone_id, (SELECT ca.zone_id FROM public.client_addresses ca WHERE ca.id = b.address_id)) AS zone
    INTO prv FROM public.bookings b
   WHERE (b.seat_id = s.id OR (s.instructor_id IS NOT NULL AND b.instructor_id = s.instructor_id))
     AND b.id IS DISTINCT FROM p_exclude AND b.status IN ('pending', 'confirmed') AND NOT b.time_pending
     AND (b.scheduled_start AT TIME ZONE 'America/New_York')::DATE = v_date AND b.scheduled_end <= p_start
   ORDER BY b.scheduled_end DESC LIMIT 1;
  IF FOUND THEN
    IF prv.address_id = p_address THEN v_need := 0;
    ELSE
      v_drive := public.drive_minutes(prv.zone, a.zone_id);
      IF v_drive IS NULL OR v_drive > v_cap THEN RETURN -1; END IF;
      v_need := v_drive + v_buf;
    END IF;
    IF p_start < prv.t + make_interval(mins => v_need) THEN RETURN -1; END IF;
    v_slack := LEAST(v_slack, (EXTRACT(EPOCH FROM (p_start - prv.t)) / 60)::INT - v_need);
  END IF;

  -- The lesson right after
  SELECT b.address_id, b.scheduled_start AS t, COALESCE(b.zone_id, (SELECT ca.zone_id FROM public.client_addresses ca WHERE ca.id = b.address_id)) AS zone
    INTO nxt FROM public.bookings b
   WHERE (b.seat_id = s.id OR (s.instructor_id IS NOT NULL AND b.instructor_id = s.instructor_id))
     AND b.id IS DISTINCT FROM p_exclude AND b.status IN ('pending', 'confirmed') AND NOT b.time_pending
     AND (b.scheduled_start AT TIME ZONE 'America/New_York')::DATE = v_date AND b.scheduled_start >= p_end
   ORDER BY b.scheduled_start ASC LIMIT 1;
  IF FOUND THEN
    IF nxt.address_id = p_address THEN v_need := 0;
    ELSE
      v_drive := public.drive_minutes(a.zone_id, nxt.zone);
      IF v_drive IS NULL OR v_drive > v_cap THEN RETURN -1; END IF;
      v_need := v_drive + v_buf;
    END IF;
    IF p_end + make_interval(mins => v_need) > nxt.t THEN RETURN -1; END IF;
    v_slack := LEAST(v_slack, (EXTRACT(EPOCH FROM (nxt.t - p_end)) / 60)::INT - v_need);
  END IF;

  RETURN v_slack;
END; $$;

-- Open times for an address (up to 31 days). One row per start time; "best" = sits right next to a lesson already booked.
CREATE OR REPLACE FUNCTION public.get_open_slots(p_address UUID, p_from DATE, p_to DATE DEFAULT NULL, p_minutes INT DEFAULT 30, p_exclude UUID DEFAULT NULL)
RETURNS TABLE (slot_start TIMESTAMPTZ, slot_end TIMESTAMPTZ, seat_id UUID, best BOOLEAN)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE a public.client_addresses%ROWTYPE; v_to DATE := COALESCE(p_to, p_from); v_grid INT; v_lead INT; v_max INT; v_open DATE; v_today DATE := (NOW() AT TIME ZONE 'America/New_York')::DATE;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Sign in first'; END IF;
  SELECT * INTO a FROM public.client_addresses WHERE id = p_address;
  IF NOT FOUND OR (a.client_id <> auth.uid() AND NOT public.is_owner()) THEN RAISE EXCEPTION 'Address not found'; END IF;
  IF v_to < p_from OR v_to - p_from > 31 THEN RAISE EXCEPTION 'Choose a range of up to 31 days'; END IF;
  IF p_minutes NOT BETWEEN 15 AND 120 THEN RAISE EXCEPTION 'Lesson length must be 15 to 120 minutes'; END IF;
  v_grid := GREATEST(1, public.setting_int('start_grid_minutes', 5));
  v_lead := public.setting_int('min_booking_lead_days', 30);
  v_max  := public.setting_int('max_booking_days', 90);
  BEGIN SELECT (value #>> '{}')::DATE INTO v_open FROM public.app_settings WHERE key = 'bookings_open_from';
  EXCEPTION WHEN OTHERS THEN v_open := NULL; END;

  RETURN QUERY
  WITH days AS (
    SELECT g::DATE AS d FROM generate_series(p_from::TIMESTAMP, v_to::TIMESTAMP, INTERVAL '1 day') g
     WHERE g::DATE >= v_today + v_lead AND g::DATE <= v_today + v_max AND (v_open IS NULL OR g::DATE >= v_open)
  ), cand AS (
    SELECT dd.d, s.id AS sid, s.created_at AS sc, w.w_start, w.w_end
      FROM days dd
      JOIN public.seats s ON s.is_active
      JOIN public.seat_zones z ON z.seat_id = s.id AND z.zone_id = a.zone_id
      CROSS JOIN LATERAL public.seat_windows(s.id, dd.d) w
     WHERE (w.w_end - w.w_start) >= make_interval(mins => p_minutes)
  ), starts AS (
    SELECT c.sid, c.sc, (g AT TIME ZONE 'America/New_York') AS st
      FROM cand c
      CROSS JOIN LATERAL generate_series((c.d + c.w_start)::TIMESTAMP, ((c.d + c.w_end) - make_interval(mins => p_minutes))::TIMESTAMP, make_interval(mins => v_grid)) g
  ), checked AS (
    SELECT st.sid, st.sc, st.st, public.seat_slot_check(st.sid, p_address, st.st, st.st + make_interval(mins => p_minutes), p_exclude) AS slack
      FROM starts st
  )
  SELECT DISTINCT ON (k.st) k.st, k.st + make_interval(mins => p_minutes), k.sid, (k.slack <= 10)
    FROM checked k
   WHERE k.slack >= 0
   ORDER BY k.st, k.slack ASC, k.sc ASC;
END; $$;

-- Which of these exact start times can be booked (used to preview a weekly plan)
CREATE OR REPLACE FUNCTION public.slots_ok(p_address UUID, p_starts TIMESTAMPTZ[], p_minutes INT DEFAULT 30, p_exclude UUID DEFAULT NULL)
RETURNS TABLE (slot_start TIMESTAMPTZ, ok BOOLEAN)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE a public.client_addresses%ROWTYPE; v_today DATE := (NOW() AT TIME ZONE 'America/New_York')::DATE;
        v_lead INT; v_max INT; v_open DATE; t TIMESTAMPTZ; d DATE; v_ok BOOLEAN;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Sign in first'; END IF;
  SELECT * INTO a FROM public.client_addresses WHERE id = p_address;
  IF NOT FOUND OR (a.client_id <> auth.uid() AND NOT public.is_owner()) THEN RAISE EXCEPTION 'Address not found'; END IF;
  IF COALESCE(array_length(p_starts, 1), 0) > 60 THEN RAISE EXCEPTION 'Too many times at once'; END IF;
  v_lead := public.setting_int('min_booking_lead_days', 30); v_max := public.setting_int('max_booking_days', 90);
  BEGIN SELECT (value #>> '{}')::DATE INTO v_open FROM public.app_settings WHERE key = 'bookings_open_from';
  EXCEPTION WHEN OTHERS THEN v_open := NULL; END;
  FOREACH t IN ARRAY COALESCE(p_starts, '{}') LOOP
    d := (t AT TIME ZONE 'America/New_York')::DATE;
    v_ok := d >= v_today + v_lead AND d <= v_today + v_max AND (v_open IS NULL OR d >= v_open)
            AND EXISTS (SELECT 1 FROM public.seats s WHERE s.is_active
                          AND public.seat_slot_check(s.id, p_address, t, t + make_interval(mins => p_minutes), p_exclude) >= 0);
    slot_start := t; ok := v_ok; RETURN NEXT;
  END LOOP;
END; $$;

-- ---- Booking: straight into a seat -------------------------------------------
CREATE OR REPLACE FUNCTION public.book_lesson_slot(p_swimmer UUID, p_address UUID, p_credit UUID, p_start TIMESTAMPTZ, p_minutes INT DEFAULT 30)
RETURNS UUID LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE a public.client_addresses%ROWTYPE; cr public.client_credits%ROWTYPE; v_end TIMESTAMPTZ; v_seat UUID; v_best INT; v_c INT; v_instr UUID; v_id UUID; v_held INT; s RECORD;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Sign in first'; END IF;
  IF p_minutes NOT BETWEEN 15 AND 120 THEN RAISE EXCEPTION 'Lesson length must be 15 to 120 minutes'; END IF;
  v_end := p_start + make_interval(mins => p_minutes);
  SELECT * INTO a FROM public.client_addresses WHERE id = p_address AND client_id = auth.uid() AND is_active;
  IF NOT FOUND THEN RAISE EXCEPTION 'Please choose one of your pool addresses'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.swimmers WHERE id = p_swimmer AND client_id = auth.uid() AND is_active) THEN RAISE EXCEPTION 'Please choose one of your swimmers'; END IF;
  SELECT * INTO cr FROM public.client_credits WHERE id = p_credit AND client_id = auth.uid() AND is_active AND remaining_lessons > 0 AND (expires_at IS NULL OR expires_at > NOW());
  IF NOT FOUND THEN RAISE EXCEPTION 'That lesson credit is not available'; END IF;
  SELECT COUNT(*) INTO v_held FROM public.bookings WHERE credit_id = p_credit AND status IN ('pending', 'confirmed') AND scheduled_start >= NOW();
  IF v_held >= cr.remaining_lessons THEN RAISE EXCEPTION 'That credit is already used up by your upcoming lessons'; END IF;

  PERFORM pg_advisory_xact_lock(hashtext('seat-day-' || (p_start AT TIME ZONE 'America/New_York')::DATE::TEXT));
  FOR s IN SELECT st.id FROM public.seats st WHERE st.is_active ORDER BY st.created_at LOOP
    v_c := public.seat_slot_check(s.id, p_address, p_start, v_end, NULL);
    IF v_c >= 0 AND (v_best IS NULL OR v_c < v_best) THEN v_best := v_c; v_seat := s.id; END IF;
  END LOOP;
  IF v_seat IS NULL THEN RAISE EXCEPTION 'That time was just taken. Please pick another time.'; END IF;
  SELECT instructor_id INTO v_instr FROM public.seats WHERE id = v_seat;

  PERFORM set_config('app.seat_booking', '1', TRUE);
  INSERT INTO public.bookings (client_id, swimmer_id, address_id, credit_id, package_id, status, scheduled_start, scheduled_end, seat_id, instructor_id)
  VALUES (auth.uid(), p_swimmer, p_address, p_credit, cr.package_id, 'pending', p_start, v_end, v_seat, v_instr)
  RETURNING id INTO v_id;
  PERFORM set_config('app.seat_booking', '', TRUE);

  UPDATE public.waitlist SET status = 'booked' WHERE client_id = auth.uid() AND address_id = p_address AND status = 'waiting';
  RETURN v_id;
END; $$;

-- Move one lesson to another open time (client)
CREATE OR REPLACE FUNCTION public.reschedule_lesson_slot(p_booking UUID, p_start TIMESTAMPTZ)
RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE b public.bookings%ROWTYPE; v_end TIMESTAMPTZ; v_seat UUID; v_best INT; v_c INT; v_instr UUID; s RECORD; v_hours INT;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Sign in first'; END IF;
  SELECT * INTO b FROM public.bookings WHERE id = p_booking AND client_id = auth.uid() FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Booking not found'; END IF;
  IF b.status NOT IN ('pending', 'confirmed') THEN RAISE EXCEPTION 'This lesson cannot be rescheduled'; END IF;
  v_hours := public.setting_int('reschedule_cutoff_hours', 24);
  IF b.scheduled_start <= NOW() + make_interval(hours => v_hours) THEN RAISE EXCEPTION 'Lessons can only be changed more than % hours ahead', v_hours; END IF;
  IF p_start <= NOW() + make_interval(hours => v_hours) THEN RAISE EXCEPTION 'The new time must be more than % hours away', v_hours; END IF;
  v_end := p_start + (b.scheduled_end - b.scheduled_start);

  PERFORM pg_advisory_xact_lock(hashtext('seat-day-' || (p_start AT TIME ZONE 'America/New_York')::DATE::TEXT));
  FOR s IN SELECT st.id FROM public.seats st WHERE st.is_active ORDER BY st.created_at LOOP
    v_c := public.seat_slot_check(s.id, b.address_id, p_start, v_end, b.id);
    IF v_c >= 0 AND (v_best IS NULL OR v_c < v_best) THEN v_best := v_c; v_seat := s.id; END IF;
  END LOOP;
  IF v_seat IS NULL THEN RAISE EXCEPTION 'That time is not available. Please pick another time.'; END IF;
  SELECT instructor_id INTO v_instr FROM public.seats WHERE id = v_seat;

  PERFORM set_config('app.seat_booking', '1', TRUE);
  UPDATE public.bookings SET scheduled_start = p_start, scheduled_end = v_end, seat_id = v_seat, instructor_id = v_instr,
         status = CASE WHEN v_instr IS NULL THEN 'pending'::booking_status ELSE 'confirmed'::booking_status END,
         reschedule_count = COALESCE(reschedule_count, 0) + 1, last_rescheduled_at = NOW()
   WHERE id = b.id;
  PERFORM set_config('app.seat_booking', '', TRUE);
END; $$;

-- Waitlist
CREATE OR REPLACE FUNCTION public.join_waitlist(p_address UUID, p_swimmer UUID DEFAULT NULL, p_weekdays SMALLINT[] DEFAULT '{}', p_note TEXT DEFAULT NULL)
RETURNS UUID LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE a public.client_addresses%ROWTYPE; v_id UUID;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Sign in first'; END IF;
  SELECT * INTO a FROM public.client_addresses WHERE id = p_address AND client_id = auth.uid() AND is_active;
  IF NOT FOUND THEN RAISE EXCEPTION 'Please choose one of your pool addresses'; END IF;
  SELECT id INTO v_id FROM public.waitlist WHERE address_id = p_address AND status = 'waiting';
  IF FOUND THEN
    UPDATE public.waitlist SET weekdays = COALESCE(p_weekdays, '{}'), note = NULLIF(LEFT(TRIM(COALESCE(p_note, '')), 500), ''), swimmer_id = COALESCE(p_swimmer, swimmer_id) WHERE id = v_id;
    RETURN v_id;
  END IF;
  INSERT INTO public.waitlist (client_id, address_id, swimmer_id, zone_id, weekdays, note)
  VALUES (auth.uid(), p_address, p_swimmer, a.zone_id, COALESCE(p_weekdays, '{}'), NULLIF(LEFT(TRIM(COALESCE(p_note, '')), 500), ''))
  RETURNING id INTO v_id;
  RETURN v_id;
END; $$;

CREATE OR REPLACE FUNCTION public.leave_waitlist(p_address UUID) RETURNS VOID
LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  UPDATE public.waitlist SET status = 'cancelled' WHERE address_id = p_address AND client_id = auth.uid() AND status = 'waiting'
$$;

-- Owner: put a real instructor into a seat (or take them out). Lessons already booked in the seat move with it.
CREATE OR REPLACE FUNCTION public.assign_seat_instructor(p_seat UUID, p_instructor UUID) RETURNS INT
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE r RECORD; v_n INT := 0; v_buf INT := public.setting_int('buffer_minutes', 5);
BEGIN
  IF NOT public.is_owner() THEN RAISE EXCEPTION 'Owner only'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.seats WHERE id = p_seat) THEN RAISE EXCEPTION 'Seat not found'; END IF;
  IF p_instructor IS NOT NULL THEN
    IF NOT EXISTS (SELECT 1 FROM public.instructor_profiles WHERE id = p_instructor AND is_active AND taking_lessons) THEN
      RAISE EXCEPTION 'That instructor is not active or is fully booked';
    END IF;
    FOR r IN SELECT b.id, b.scheduled_start, b.scheduled_end FROM public.bookings b
              WHERE b.seat_id = p_seat AND b.status IN ('pending', 'confirmed') AND b.scheduled_start > NOW() LOOP
      IF EXISTS (SELECT 1 FROM public.bookings o WHERE o.instructor_id = p_instructor AND o.seat_id IS DISTINCT FROM p_seat
                  AND o.status IN ('pending', 'confirmed') AND o.id <> r.id
                  AND o.scheduled_start < r.scheduled_end + make_interval(mins => v_buf) AND o.scheduled_end > r.scheduled_start - make_interval(mins => v_buf)) THEN
        RAISE EXCEPTION 'That instructor already has a lesson that clashes with one in this seat on %', to_char(r.scheduled_start AT TIME ZONE 'America/New_York', 'Mon DD');
      END IF;
    END LOOP;
  END IF;
  UPDATE public.seats SET instructor_id = p_instructor, hours_source = CASE WHEN p_instructor IS NULL THEN 'seat' ELSE hours_source END WHERE id = p_seat;
  UPDATE public.bookings SET instructor_id = p_instructor,
         status = CASE WHEN p_instructor IS NULL THEN 'pending'::booking_status ELSE 'confirmed'::booking_status END
   WHERE seat_id = p_seat AND status IN ('pending', 'confirmed') AND scheduled_start > NOW();
  GET DIAGNOSTICS v_n = ROW_COUNT;
  RETURN v_n;
END; $$;

-- ---- Close the free-for-all ---------------------------------------------------
-- Clients can only create lessons through book_lesson_slot (which sets app.seat_booking), and only move them through reschedule_lesson_slot.
CREATE OR REPLACE FUNCTION public.guard_booking_insert()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $function$
DECLARE v_len INTERVAL; v_lead INT; v_max INT; v_open DATE; v_seat BOOLEAN := COALESCE(current_setting('app.seat_booking', TRUE), '') = '1';
BEGIN
  IF auth.uid() IS NULL OR public.is_owner() THEN RETURN NEW; END IF;
  IF NOT v_seat THEN
    RAISE EXCEPTION 'Please pick one of the available times on the Book page';
  END IF;

  v_len := NEW.scheduled_end - NEW.scheduled_start;
  NEW.window_start := NULL; NEW.window_end := NULL; NEW.time_pending := FALSE; NEW.route_no := NULL;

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
    RAISE EXCEPTION 'Lessons must be booked at least % days ahead', v_lead;
  END IF;
  IF (NEW.scheduled_start AT TIME ZONE 'America/New_York')::DATE > ((NOW() AT TIME ZONE 'America/New_York')::DATE + v_max) THEN
    RAISE EXCEPTION 'Lessons can be booked up to % days ahead', v_max;
  END IF;

  BEGIN
    SELECT (value #>> '{}')::DATE INTO v_open FROM public.app_settings WHERE key = 'bookings_open_from';
  EXCEPTION WHEN OTHERS THEN v_open := NULL;
  END;
  IF v_open IS NOT NULL AND (NEW.scheduled_start AT TIME ZONE 'America/New_York')::DATE < v_open THEN
    RAISE EXCEPTION 'We are accepting new lessons starting %', to_char(v_open, 'FMMonth FMDD, YYYY');
  END IF;

  NEW.status := CASE WHEN NEW.instructor_id IS NULL THEN 'pending'::booking_status ELSE 'confirmed'::booking_status END;
  SELECT ca.zone_id INTO NEW.zone_id FROM public.client_addresses ca WHERE ca.id = NEW.address_id;
  SELECT cc.package_id INTO NEW.package_id FROM public.client_credits cc WHERE cc.id = NEW.credit_id;
  NEW.reschedule_count := 0; NEW.last_rescheduled_at := NULL;
  NEW.actual_start := NULL; NEW.actual_end := NULL;
  NEW.cancellation_reason := NULL; NEW.cancelled_by := NULL; NEW.cancelled_at := NULL;
  NEW.weather_hold_reason := NULL;
  RETURN NEW;
END; $function$;

CREATE OR REPLACE FUNCTION public.guard_booking_update()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $function$
DECLARE v_uid UUID := auth.uid(); v_len INTERVAL;
BEGIN
  IF v_uid IS NULL OR public.is_owner() THEN RETURN NEW; END IF;
  IF COALESCE(current_setting('app.seat_booking', TRUE), '') = '1' THEN RETURN NEW; END IF;   -- reschedule_lesson_slot

  IF OLD.instructor_id = v_uid THEN
    IF NEW.client_id IS DISTINCT FROM OLD.client_id
       OR NEW.swimmer_id IS DISTINCT FROM OLD.swimmer_id
       OR NEW.instructor_id IS DISTINCT FROM OLD.instructor_id
       OR NEW.seat_id IS DISTINCT FROM OLD.seat_id
       OR NEW.address_id IS DISTINCT FROM OLD.address_id
       OR NEW.package_id IS DISTINCT FROM OLD.package_id
       OR NEW.credit_id IS DISTINCT FROM OLD.credit_id
       OR NEW.zone_id IS DISTINCT FROM OLD.zone_id
       OR NEW.scheduled_start IS DISTINCT FROM OLD.scheduled_start
       OR NEW.scheduled_end IS DISTINCT FROM OLD.scheduled_end
       OR NEW.window_start IS DISTINCT FROM OLD.window_start
       OR NEW.window_end IS DISTINCT FROM OLD.window_end
       OR NEW.time_pending IS DISTINCT FROM OLD.time_pending THEN
      RAISE EXCEPTION 'Instructors cannot change booking assignment or schedule';
    END IF;
    RETURN NEW;

  ELSIF OLD.client_id = v_uid THEN
    IF NEW.client_id IS DISTINCT FROM OLD.client_id
       OR NEW.swimmer_id IS DISTINCT FROM OLD.swimmer_id
       OR NEW.instructor_id IS DISTINCT FROM OLD.instructor_id
       OR NEW.seat_id IS DISTINCT FROM OLD.seat_id
       OR NEW.address_id IS DISTINCT FROM OLD.address_id
       OR NEW.package_id IS DISTINCT FROM OLD.package_id
       OR NEW.credit_id IS DISTINCT FROM OLD.credit_id
       OR NEW.zone_id IS DISTINCT FROM OLD.zone_id
       OR NEW.actual_start IS DISTINCT FROM OLD.actual_start
       OR NEW.actual_end IS DISTINCT FROM OLD.actual_end
       OR NEW.weather_hold_reason IS DISTINCT FROM OLD.weather_hold_reason THEN
      RAISE EXCEPTION 'Clients can only reschedule or cancel a booking';
    END IF;

    IF NEW.status IS DISTINCT FROM OLD.status AND NEW.status <> 'cancelled' THEN
      RAISE EXCEPTION 'Clients can only reschedule or cancel a booking';
    END IF;

    IF NEW.scheduled_start IS DISTINCT FROM OLD.scheduled_start OR NEW.scheduled_end IS DISTINCT FROM OLD.scheduled_end
       OR NEW.window_start IS DISTINCT FROM OLD.window_start OR NEW.window_end IS DISTINCT FROM OLD.window_end
       OR NEW.time_pending IS DISTINCT FROM OLD.time_pending THEN
      RAISE EXCEPTION 'Please use Change time and pick one of the available times';
    END IF;

    IF NEW.status = 'cancelled' AND OLD.status IS DISTINCT FROM 'cancelled' THEN
      NEW.cancelled_by := v_uid; NEW.cancelled_at := NOW();
    END IF;
    RETURN NEW;
  END IF;

  RAISE EXCEPTION 'Not allowed to update this booking';
END; $function$;

-- ---- Grants -----------------------------------------------------------------
REVOKE ALL ON FUNCTION public.setting_int(TEXT, INT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.drive_minutes(TEXT, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.seat_windows(UUID, DATE) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.seat_slot_check(UUID, UUID, TIMESTAMPTZ, TIMESTAMPTZ, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.get_open_slots(UUID, DATE, DATE, INT, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.slots_ok(UUID, TIMESTAMPTZ[], INT, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.book_lesson_slot(UUID, UUID, UUID, TIMESTAMPTZ, INT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.reschedule_lesson_slot(UUID, TIMESTAMPTZ) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.join_waitlist(UUID, UUID, SMALLINT[], TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.leave_waitlist(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.assign_seat_instructor(UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_open_slots(UUID, DATE, DATE, INT, UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.slots_ok(UUID, TIMESTAMPTZ[], INT, UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.book_lesson_slot(UUID, UUID, UUID, TIMESTAMPTZ, INT) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.reschedule_lesson_slot(UUID, TIMESTAMPTZ) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.join_waitlist(UUID, UUID, SMALLINT[], TEXT) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.leave_waitlist(UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.assign_seat_instructor(UUID, UUID) TO authenticated, service_role;
