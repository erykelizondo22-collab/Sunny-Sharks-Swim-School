-- =============================================================================
-- Monthly availability requests.
-- Instructors send the dates and hours they can work for an upcoming month (the app asks about a month ahead).
-- The owner approves it. Once a month is APPROVED, the dates the instructor sent are their schedule for that
-- month (a date with no hours means a day off). Months that aren't approved fall back to the weekly hours.
-- =============================================================================
CREATE TABLE IF NOT EXISTS public.instructor_availability_months (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  instructor_id UUID NOT NULL REFERENCES public.instructor_profiles(id) ON DELETE CASCADE,
  month         DATE NOT NULL CHECK (month = date_trunc('month', month)::DATE),
  status        TEXT NOT NULL DEFAULT 'submitted' CHECK (status IN ('submitted','approved')),
  note          TEXT,
  submitted_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  approved_at   TIMESTAMPTZ,
  UNIQUE (instructor_id, month)
);

CREATE TABLE IF NOT EXISTS public.instructor_availability_dates (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  instructor_id UUID NOT NULL REFERENCES public.instructor_profiles(id) ON DELETE CASCADE,
  work_date     DATE NOT NULL,
  start_time    TIME NOT NULL,
  end_time      TIME NOT NULL,
  CHECK (end_time > start_time)
);
CREATE INDEX IF NOT EXISTS idx_avail_dates_instructor_date ON public.instructor_availability_dates (instructor_id, work_date);

ALTER TABLE public.instructor_availability_months ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.instructor_availability_dates  ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "owner_all_avail_months" ON public.instructor_availability_months;
CREATE POLICY "owner_all_avail_months" ON public.instructor_availability_months FOR ALL USING (public.is_owner()) WITH CHECK (public.is_owner());
DROP POLICY IF EXISTS "instructor_read_own_avail_months" ON public.instructor_availability_months;
CREATE POLICY "instructor_read_own_avail_months" ON public.instructor_availability_months FOR SELECT USING (instructor_id = auth.uid());
DROP POLICY IF EXISTS "owner_all_avail_dates" ON public.instructor_availability_dates;
CREATE POLICY "owner_all_avail_dates" ON public.instructor_availability_dates FOR ALL USING (public.is_owner()) WITH CHECK (public.is_owner());
DROP POLICY IF EXISTS "instructor_read_own_avail_dates" ON public.instructor_availability_dates;
CREATE POLICY "instructor_read_own_avail_dates" ON public.instructor_availability_dates FOR SELECT USING (instructor_id = auth.uid());

CREATE OR REPLACE FUNCTION public.guard_avail_dates_overlap() RETURNS TRIGGER
LANGUAGE plpgsql SET search_path = public AS $$
BEGIN
  IF EXISTS (SELECT 1 FROM public.instructor_availability_dates o
              WHERE o.instructor_id = NEW.instructor_id AND o.work_date = NEW.work_date AND o.id IS DISTINCT FROM NEW.id
                AND NEW.start_time <= o.end_time AND NEW.end_time >= o.start_time) THEN
    RAISE EXCEPTION 'Hours on % overlap or touch another block that day. Merge them into one block.', NEW.work_date;
  END IF;
  RETURN NEW;
END; $$;
DROP TRIGGER IF EXISTS guard_avail_dates_overlap ON public.instructor_availability_dates;
CREATE TRIGGER guard_avail_dates_overlap BEFORE INSERT OR UPDATE ON public.instructor_availability_dates
  FOR EACH ROW EXECUTE FUNCTION public.guard_avail_dates_overlap();
REVOKE ALL ON FUNCTION public.guard_avail_dates_overlap() FROM PUBLIC, anon, authenticated;

-- Instructor sends (or re-sends) a month. p_blocks: [{"date":"2027-01-05","start":"09:00","end":"12:00"}, ...]
CREATE OR REPLACE FUNCTION public.submit_my_availability(p_month DATE, p_blocks JSONB, p_note TEXT DEFAULT NULL) RETURNS INT
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_uid UUID := auth.uid(); v_month DATE; v_today DATE := (NOW() AT TIME ZONE 'America/New_York')::DATE;
  r RECORD; v_day DATE := NULL; v_s TIME; v_e TIME; v_n INT := 0;
BEGIN
  IF v_uid IS NULL OR NOT EXISTS (SELECT 1 FROM public.instructor_profiles WHERE id = v_uid AND is_active) THEN RAISE EXCEPTION 'Not authorized'; END IF;
  IF p_month IS NULL THEN RAISE EXCEPTION 'Choose a month'; END IF;
  v_month := date_trunc('month', p_month)::DATE;
  IF (v_month + INTERVAL '1 month')::DATE <= v_today THEN RAISE EXCEPTION 'That month is over'; END IF;
  IF v_month > v_today + 120 THEN RAISE EXCEPTION 'That month is too far ahead'; END IF;
  IF p_blocks IS NULL OR jsonb_typeof(p_blocks) <> 'array' THEN RAISE EXCEPTION 'Hours must be a list'; END IF;
  IF jsonb_array_length(p_blocks) > 400 THEN RAISE EXCEPTION 'Too many blocks'; END IF;
  IF EXISTS (SELECT 1 FROM public.instructor_availability_months WHERE instructor_id = v_uid AND month = v_month AND status = 'approved') THEN
    RAISE EXCEPTION 'This month is already approved. Ask the owner to reopen it if you need to change it.';
  END IF;

  DELETE FROM public.instructor_availability_dates WHERE instructor_id = v_uid AND work_date >= v_month AND work_date < (v_month + INTERVAL '1 month')::DATE;

  FOR r IN
    SELECT (b->>'date')::DATE AS d, (b->>'start')::TIME AS s, (b->>'end')::TIME AS e FROM jsonb_array_elements(p_blocks) b ORDER BY 1, 2, 3
  LOOP
    IF r.d < v_month OR r.d >= (v_month + INTERVAL '1 month')::DATE THEN RAISE EXCEPTION '% is not in the month you chose', r.d; END IF;
    IF r.d < v_today THEN RAISE EXCEPTION '% has already passed', r.d; END IF;
    IF r.e <= r.s THEN RAISE EXCEPTION 'Each block must end after it starts (%).', r.d; END IF;
    IF v_day IS NOT NULL AND r.d = v_day AND r.s <= v_e THEN
      v_e := GREATEST(v_e, r.e);
    ELSE
      IF v_day IS NOT NULL THEN
        INSERT INTO public.instructor_availability_dates (instructor_id, work_date, start_time, end_time) VALUES (v_uid, v_day, v_s, v_e); v_n := v_n + 1;
      END IF;
      v_day := r.d; v_s := r.s; v_e := r.e;
    END IF;
  END LOOP;
  IF v_day IS NOT NULL THEN
    INSERT INTO public.instructor_availability_dates (instructor_id, work_date, start_time, end_time) VALUES (v_uid, v_day, v_s, v_e); v_n := v_n + 1;
  END IF;

  INSERT INTO public.instructor_availability_months (instructor_id, month, status, note, submitted_at, approved_at)
  VALUES (v_uid, v_month, 'submitted', NULLIF(LEFT(TRIM(COALESCE(p_note, '')), 500), ''), NOW(), NULL)
  ON CONFLICT (instructor_id, month) DO UPDATE SET status = 'submitted', note = EXCLUDED.note, submitted_at = NOW(), approved_at = NULL;
  RETURN v_n;
END; $$;

CREATE OR REPLACE FUNCTION public.approve_availability_month(p_instructor UUID, p_month DATE) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT public.is_owner() THEN RAISE EXCEPTION 'Not authorized'; END IF;
  UPDATE public.instructor_availability_months SET status = 'approved', approved_at = NOW()
   WHERE instructor_id = p_instructor AND month = date_trunc('month', p_month)::DATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'That instructor has not sent this month yet'; END IF;
END; $$;

CREATE OR REPLACE FUNCTION public.reopen_availability_month(p_instructor UUID, p_month DATE) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT public.is_owner() THEN RAISE EXCEPTION 'Not authorized'; END IF;
  UPDATE public.instructor_availability_months SET status = 'submitted', approved_at = NULL
   WHERE instructor_id = p_instructor AND month = date_trunc('month', p_month)::DATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'That instructor has not sent this month yet'; END IF;
END; $$;

-- The availability rule: an approved month uses the dates the instructor sent; otherwise the weekly hours.
CREATE OR REPLACE FUNCTION public.can_instructor_take_booking(
    p_instructor_id UUID, p_start TIMESTAMPTZ, p_end TIMESTAMPTZ, p_exclude_booking_id UUID DEFAULT NULL
) RETURNS BOOLEAN LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE v_buffer INT; v_max_daily INT; v_conflict_count INT; v_day_bookings INT; v_ls TIMESTAMP; v_le TIMESTAMP;
BEGIN
  SELECT buffer_minutes, max_daily_lessons INTO v_buffer, v_max_daily
    FROM public.instructor_profiles WHERE id = p_instructor_id AND is_active = TRUE;
  IF v_buffer IS NULL THEN RETURN FALSE; END IF;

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

REVOKE ALL ON FUNCTION public.submit_my_availability(DATE, JSONB, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.approve_availability_month(UUID, DATE) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.reopen_availability_month(UUID, DATE) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_my_availability(DATE, JSONB, TEXT) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.approve_availability_month(UUID, DATE) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.reopen_availability_month(UUID, DATE) TO authenticated, service_role;
