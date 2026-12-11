-- =============================================================================
-- Booking windows: a client gives a 2-hour window they are free; the owner's planner
-- picks the exact start time inside it. Until then the booking is "time_pending" and
-- scheduled_start / scheduled_end hold a placeholder (window start + lesson length).
-- Also adds the start-time grid setting (lessons start on 5- or 10-minute marks).
-- =============================================================================
ALTER TABLE public.bookings
  ADD COLUMN IF NOT EXISTS window_start TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS window_end   TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS time_pending BOOLEAN NOT NULL DEFAULT FALSE;

ALTER TABLE public.bookings DROP CONSTRAINT IF EXISTS bookings_window_check;
ALTER TABLE public.bookings ADD CONSTRAINT bookings_window_check CHECK (
  (window_start IS NULL AND window_end IS NULL AND time_pending = FALSE)
  OR (window_start IS NOT NULL AND window_end IS NOT NULL
      AND window_end >= window_start + (scheduled_end - scheduled_start)
      AND window_end <= window_start + INTERVAL '4 hours')
);
CREATE INDEX IF NOT EXISTS idx_bookings_time_pending ON public.bookings(scheduled_start) WHERE time_pending;

-- Settings: start-time grid (5 or 10 minutes) alongside the buffer
INSERT INTO public.app_settings (key, value) VALUES ('start_grid_minutes', '5'::jsonb) ON CONFLICT (key) DO NOTHING;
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
  END IF;
  NEW.updated_at := NOW();
  RETURN NEW;
END; $$;

-- Clients: a booking may carry a window; they cannot pick an instructor and cannot fake "placed".
CREATE OR REPLACE FUNCTION public.guard_booking_insert() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_len INTERVAL;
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

  NEW.status := 'pending';
  SELECT ca.zone_id INTO NEW.zone_id FROM public.client_addresses ca WHERE ca.id = NEW.address_id;
  SELECT cc.package_id INTO NEW.package_id FROM public.client_credits cc WHERE cc.id = NEW.credit_id;
  NEW.reschedule_count := 0; NEW.last_rescheduled_at := NULL;
  NEW.actual_start := NULL; NEW.actual_end := NULL;
  NEW.cancellation_reason := NULL; NEW.cancelled_by := NULL; NEW.cancelled_at := NULL;
  NEW.weather_hold_reason := NULL;

  IF NEW.instructor_id IS NOT NULL AND
     NOT public.can_instructor_take_booking(NEW.instructor_id, NEW.scheduled_start, NEW.scheduled_end, NULL) THEN
    RAISE EXCEPTION 'Instructor is not available at that time';
  END IF;
  RETURN NEW;
END; $$;

CREATE OR REPLACE FUNCTION public.guard_booking_update() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_uid UUID := auth.uid(); v_len INTERVAL;
BEGIN
  IF v_uid IS NULL OR public.is_owner() THEN RETURN NEW; END IF;

  IF OLD.instructor_id = v_uid THEN
    IF NEW.client_id IS DISTINCT FROM OLD.client_id
       OR NEW.swimmer_id IS DISTINCT FROM OLD.swimmer_id
       OR NEW.instructor_id IS DISTINCT FROM OLD.instructor_id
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
       OR NEW.address_id IS DISTINCT FROM OLD.address_id
       OR NEW.package_id IS DISTINCT FROM OLD.package_id
       OR NEW.credit_id IS DISTINCT FROM OLD.credit_id
       OR NEW.zone_id IS DISTINCT FROM OLD.zone_id
       OR NEW.actual_start IS DISTINCT FROM OLD.actual_start
       OR NEW.actual_end IS DISTINCT FROM OLD.actual_end
       OR NEW.weather_hold_reason IS DISTINCT FROM OLD.weather_hold_reason THEN
      RAISE EXCEPTION 'Clients can only reschedule or cancel a booking';
    END IF;

    v_len := OLD.scheduled_end - OLD.scheduled_start;
    IF NEW.window_start IS DISTINCT FROM OLD.window_start OR NEW.window_end IS DISTINCT FROM OLD.window_end THEN
      -- Only a booking still waiting for its time can get a new window
      IF NOT OLD.time_pending OR NEW.window_start IS NULL OR NEW.window_end IS NULL
         OR NEW.window_end < NEW.window_start + v_len OR NEW.window_end > NEW.window_start + INTERVAL '3 hours'
         OR (NEW.window_start AT TIME ZONE 'America/New_York')::DATE <> (NEW.window_end AT TIME ZONE 'America/New_York')::DATE THEN
        RAISE EXCEPTION 'Choose a window of up to 3 hours within one day';
      END IF;
      NEW.scheduled_start := NEW.window_start;
      NEW.scheduled_end := NEW.window_start + v_len;
      NEW.time_pending := TRUE;
    ELSIF NEW.scheduled_start IS DISTINCT FROM OLD.scheduled_start OR NEW.scheduled_end IS DISTINCT FROM OLD.scheduled_end THEN
      -- An exact new time replaces any window
      NEW.window_start := NULL; NEW.window_end := NULL; NEW.time_pending := FALSE;
    ELSIF NEW.time_pending IS DISTINCT FROM OLD.time_pending THEN
      RAISE EXCEPTION 'Clients can only reschedule or cancel a booking';
    END IF;

    IF NEW.scheduled_start IS DISTINCT FROM OLD.scheduled_start
       OR NEW.scheduled_end IS DISTINCT FROM OLD.scheduled_end THEN
      IF NEW.scheduled_start <= NOW() + INTERVAL '24 hours' THEN
        RAISE EXCEPTION 'New time must be more than 24 hours away';
      END IF;
      IF NEW.instructor_id IS NOT NULL AND
         NOT public.can_instructor_take_booking(NEW.instructor_id, NEW.scheduled_start, NEW.scheduled_end, OLD.id) THEN
        RAISE EXCEPTION 'Instructor is not available at that time';
      END IF;
      NEW.reschedule_count := COALESCE(OLD.reschedule_count, 0) + 1;
      NEW.last_rescheduled_at := NOW();
    END IF;

    IF NEW.status = 'cancelled' AND OLD.status IS DISTINCT FROM 'cancelled' THEN
      NEW.cancelled_by := v_uid; NEW.cancelled_at := NOW();
    END IF;
    RETURN NEW;
  END IF;

  RAISE EXCEPTION 'Not allowed to update this booking';
END; $$;

-- Owner: give a booking its instructor and (for a window booking) its exact time, atomically.
-- A booking that already has its time keeps it: only the instructor changes.
CREATE OR REPLACE FUNCTION public.place_booking(p_booking UUID, p_instructor UUID, p_start TIMESTAMPTZ DEFAULT NULL, p_end TIMESTAMPTZ DEFAULT NULL)
RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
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
    RAISE EXCEPTION 'Instructor is unavailable then (outside their hours, a conflict, or the daily limit)';
  END IF;

  UPDATE public.bookings SET instructor_id = p_instructor, scheduled_start = v_start, scheduled_end = v_end,
         time_pending = FALSE, status = 'confirmed' WHERE id = p_booking;
END; $$;
REVOKE ALL ON FUNCTION public.place_booking(UUID, UUID, TIMESTAMPTZ, TIMESTAMPTZ) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.place_booking(UUID, UUID, TIMESTAMPTZ, TIMESTAMPTZ) TO authenticated, service_role;
