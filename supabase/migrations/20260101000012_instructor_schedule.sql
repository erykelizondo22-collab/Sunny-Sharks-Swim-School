-- =============================================================================
-- Instructor weekly hours.
--   * Every instructor can teach in every zone (service_zones is no longer used to decide anything).
--   * The owner sets each instructor's weekly working hours. An instructor is "available" for a lesson
--     only if the lesson sits fully inside one of their hours for that weekday (Eastern time) AND the
--     existing rules still hold (no overlap, buffer, max lessons per day).
--   * An instructor with no hours set is not available for anything (set their hours first).
-- =============================================================================

CREATE TABLE IF NOT EXISTS public.instructor_availability (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  instructor_id UUID NOT NULL REFERENCES public.instructor_profiles(id) ON DELETE CASCADE,
  weekday       SMALLINT NOT NULL CHECK (weekday BETWEEN 0 AND 6),   -- 0 = Sunday ... 6 = Saturday
  start_time    TIME NOT NULL,
  end_time      TIME NOT NULL,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CHECK (end_time > start_time)
);
CREATE INDEX IF NOT EXISTS idx_instructor_availability_instructor ON public.instructor_availability (instructor_id, weekday);

ALTER TABLE public.instructor_availability ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "owner_all_availability" ON public.instructor_availability;
CREATE POLICY "owner_all_availability" ON public.instructor_availability FOR ALL USING (public.is_owner()) WITH CHECK (public.is_owner());
DROP POLICY IF EXISTS "instructor_read_own_availability" ON public.instructor_availability;
CREATE POLICY "instructor_read_own_availability" ON public.instructor_availability FOR SELECT USING (instructor_id = auth.uid());

-- Windows for one instructor and weekday may not overlap or touch (so "inside one window" is a complete test).
CREATE OR REPLACE FUNCTION public.guard_availability_overlap() RETURNS TRIGGER
LANGUAGE plpgsql SET search_path = public AS $$
BEGIN
  IF EXISTS (SELECT 1 FROM public.instructor_availability o
              WHERE o.instructor_id = NEW.instructor_id AND o.weekday = NEW.weekday
                AND o.id IS DISTINCT FROM NEW.id
                AND NEW.start_time <= o.end_time AND NEW.end_time >= o.start_time) THEN
    RAISE EXCEPTION 'Those hours overlap or touch another block on the same day. Merge them into one block.';
  END IF;
  RETURN NEW;
END; $$;
DROP TRIGGER IF EXISTS guard_availability_overlap ON public.instructor_availability;
CREATE TRIGGER guard_availability_overlap BEFORE INSERT OR UPDATE ON public.instructor_availability
  FOR EACH ROW EXECUTE FUNCTION public.guard_availability_overlap();

-- Replace one instructor's whole weekly schedule in one step. Overlapping or touching blocks are merged.
-- p_windows: [{"weekday":1,"start":"09:00","end":"12:00"}, ...]
CREATE OR REPLACE FUNCTION public.set_instructor_hours(p_instructor UUID, p_windows JSONB) RETURNS INT
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE r RECORD; v_day SMALLINT := NULL; v_s TIME; v_e TIME; v_n INT := 0;
BEGIN
  IF NOT public.is_owner() THEN RAISE EXCEPTION 'Not authorized'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.instructor_profiles WHERE id = p_instructor) THEN RAISE EXCEPTION 'Instructor not found'; END IF;
  IF p_windows IS NULL OR jsonb_typeof(p_windows) <> 'array' THEN RAISE EXCEPTION 'Hours must be a list'; END IF;
  IF jsonb_array_length(p_windows) > 200 THEN RAISE EXCEPTION 'Too many blocks'; END IF;

  DELETE FROM public.instructor_availability WHERE instructor_id = p_instructor;

  FOR r IN
    SELECT (w->>'weekday')::SMALLINT AS wd, (w->>'start')::TIME AS s, (w->>'end')::TIME AS e
      FROM jsonb_array_elements(p_windows) w
     ORDER BY 1, 2, 3
  LOOP
    IF r.wd NOT BETWEEN 0 AND 6 THEN RAISE EXCEPTION 'Weekday must be 0-6'; END IF;
    IF r.e <= r.s THEN RAISE EXCEPTION 'Each block must end after it starts'; END IF;
    IF v_day IS NOT NULL AND r.wd = v_day AND r.s <= v_e THEN
      v_e := GREATEST(v_e, r.e);                       -- overlaps or touches the open block: extend it
    ELSE
      IF v_day IS NOT NULL THEN
        INSERT INTO public.instructor_availability (instructor_id, weekday, start_time, end_time) VALUES (p_instructor, v_day, v_s, v_e); v_n := v_n + 1;
      END IF;
      v_day := r.wd; v_s := r.s; v_e := r.e;
    END IF;
  END LOOP;
  IF v_day IS NOT NULL THEN
    INSERT INTO public.instructor_availability (instructor_id, weekday, start_time, end_time) VALUES (p_instructor, v_day, v_s, v_e); v_n := v_n + 1;
  END IF;
  RETURN v_n;
END; $$;

-- The availability rule (also used by the booking triggers): hours + no overlap + buffer + daily max.
CREATE OR REPLACE FUNCTION public.can_instructor_take_booking(
    p_instructor_id UUID, p_start TIMESTAMPTZ, p_end TIMESTAMPTZ, p_exclude_booking_id UUID DEFAULT NULL
) RETURNS BOOLEAN LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE v_buffer INT; v_max_daily INT; v_conflict_count INT; v_day_bookings INT; v_ls TIMESTAMP; v_le TIMESTAMP;
BEGIN
  SELECT buffer_minutes, max_daily_lessons INTO v_buffer, v_max_daily
    FROM public.instructor_profiles WHERE id = p_instructor_id AND is_active = TRUE;
  IF v_buffer IS NULL THEN RETURN FALSE; END IF;

  -- Must sit inside one of the instructor's weekly blocks (Eastern time)
  v_ls := p_start AT TIME ZONE 'America/New_York';
  v_le := p_end   AT TIME ZONE 'America/New_York';
  IF v_ls::DATE <> v_le::DATE THEN RETURN FALSE; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.instructor_availability a
                  WHERE a.instructor_id = p_instructor_id
                    AND a.weekday = EXTRACT(DOW FROM v_ls)::SMALLINT
                    AND a.start_time <= v_ls::TIME AND a.end_time >= v_le::TIME) THEN
    RETURN FALSE;
  END IF;

  SELECT COUNT(*) INTO v_conflict_count FROM public.bookings b
   WHERE b.instructor_id = p_instructor_id
     AND b.id IS DISTINCT FROM p_exclude_booking_id
     AND b.status IN ('pending','confirmed')
     AND b.scheduled_start < p_end + make_interval(mins => v_buffer)
     AND b.scheduled_end   > p_start - make_interval(mins => v_buffer);
  IF v_conflict_count > 0 THEN RETURN FALSE; END IF;

  SELECT COUNT(*) INTO v_day_bookings FROM public.bookings b
   WHERE b.instructor_id = p_instructor_id
     AND b.id IS DISTINCT FROM p_exclude_booking_id
     AND b.status IN ('pending','confirmed')
     AND (b.scheduled_start AT TIME ZONE 'America/New_York')::DATE = v_ls::DATE;
  IF v_day_bookings >= v_max_daily THEN RETURN FALSE; END IF;

  RETURN TRUE;
END; $$;

-- Who is free for a lesson time? (owner only)
CREATE OR REPLACE FUNCTION public.available_instructors(p_start TIMESTAMPTZ, p_end TIMESTAMPTZ, p_exclude_booking_id UUID DEFAULT NULL)
RETURNS TABLE (instructor_id UUID, full_name TEXT)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT public.is_owner() THEN RAISE EXCEPTION 'Not authorized'; END IF;
  RETURN QUERY
    SELECT ip.id, pr.full_name FROM public.instructor_profiles ip
      JOIN public.profiles pr ON pr.id = ip.id
     WHERE ip.is_active AND public.can_instructor_take_booking(ip.id, p_start, p_end, p_exclude_booking_id)
     ORDER BY pr.full_name;
END; $$;

-- Instructors can read every zone (they teach everywhere), including ones switched off.
DROP POLICY IF EXISTS "instructor_own_zones" ON public.zones;
DROP POLICY IF EXISTS "instructor_read_zones" ON public.zones;
CREATE POLICY "instructor_read_zones" ON public.zones FOR SELECT USING (public.is_instructor());

REVOKE ALL ON FUNCTION public.set_instructor_hours(UUID, JSONB) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.available_instructors(TIMESTAMPTZ, TIMESTAMPTZ, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.guard_availability_overlap() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.set_instructor_hours(UUID, JSONB) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.available_instructors(TIMESTAMPTZ, TIMESTAMPTZ, UUID) TO authenticated, service_role;
