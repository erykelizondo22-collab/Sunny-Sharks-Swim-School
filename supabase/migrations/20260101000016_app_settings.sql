-- =============================================================================
-- Owner-editable business settings. First one: the buffer (minutes) added to the drive between lessons.
-- =============================================================================
CREATE TABLE IF NOT EXISTS public.app_settings (
  key        TEXT PRIMARY KEY,
  value      JSONB NOT NULL,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
ALTER TABLE public.app_settings ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "owner_all_app_settings" ON public.app_settings;
CREATE POLICY "owner_all_app_settings" ON public.app_settings FOR ALL USING (public.is_owner()) WITH CHECK (public.is_owner());
INSERT INTO public.app_settings (key, value) VALUES ('buffer_minutes', '5'::jsonb) ON CONFLICT (key) DO NOTHING;

-- Buffer is a whole number from 0 to 60
CREATE OR REPLACE FUNCTION public.guard_app_settings() RETURNS TRIGGER
LANGUAGE plpgsql SET search_path = public AS $$
BEGIN
  IF NEW.key = 'buffer_minutes' THEN
    IF jsonb_typeof(NEW.value) <> 'number' OR (NEW.value)::TEXT !~ '^[0-9]+$' OR (NEW.value)::TEXT::INT > 60 THEN
      RAISE EXCEPTION 'Buffer must be a whole number of minutes from 0 to 60';
    END IF;
  END IF;
  NEW.updated_at := NOW();
  RETURN NEW;
END; $$;
DROP TRIGGER IF EXISTS guard_app_settings ON public.app_settings;
CREATE TRIGGER guard_app_settings BEFORE INSERT OR UPDATE ON public.app_settings FOR EACH ROW EXECUTE FUNCTION public.guard_app_settings();
REVOKE ALL ON FUNCTION public.guard_app_settings() FROM PUBLIC, anon, authenticated;

-- The availability rule now reads the buffer from the setting (default 5; 0 at the same address)
CREATE OR REPLACE FUNCTION public.can_instructor_take_booking(
    p_instructor_id UUID, p_start TIMESTAMPTZ, p_end TIMESTAMPTZ, p_exclude_booking_id UUID DEFAULT NULL, p_address_id UUID DEFAULT NULL
) RETURNS BOOLEAN LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE v_max_daily INT; v_active BOOLEAN; v_conflict_count INT; v_day_bookings INT; v_ls TIMESTAMP; v_le TIMESTAMP; v_addr UUID; v_buf INT;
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

  RETURN TRUE;
END; $$;
