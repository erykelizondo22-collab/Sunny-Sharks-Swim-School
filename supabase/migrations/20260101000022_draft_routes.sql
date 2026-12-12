-- =============================================================================
-- 22. Draft routes: group requested lessons into "Route 1, Route 2 ..." per day BEFORE any instructor is chosen,
--     then attach one instructor to a whole route (a route-day) in one step.
--   * bookings.route_no (owner only; clients can't change it)
--   * save_draft_routes(from, to, routes)  clears and re-saves draft routes for unassigned lessons in a date range
--   * assign_route_day(date, route_no, instructor)  all-or-nothing: every lesson of that route on that day
-- Safe to re-run.
-- =============================================================================
ALTER TABLE public.bookings ADD COLUMN IF NOT EXISTS route_no INT CHECK (route_no IS NULL OR (route_no BETWEEN 1 AND 99));

CREATE OR REPLACE FUNCTION public.guard_route_no() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NOT NULL AND NOT public.is_owner() THEN
    IF TG_OP = 'INSERT' THEN NEW.route_no := NULL; ELSE NEW.route_no := OLD.route_no; END IF;
  END IF;
  RETURN NEW;
END; $$;
DROP TRIGGER IF EXISTS trg_guard_route_no ON public.bookings;
CREATE TRIGGER trg_guard_route_no BEFORE INSERT OR UPDATE ON public.bookings FOR EACH ROW EXECUTE FUNCTION public.guard_route_no();

-- p_routes: [{"id": "<booking uuid>", "route_no": 1}, ...]. Only lessons with no instructor are touched.
CREATE OR REPLACE FUNCTION public.save_draft_routes(p_from DATE, p_to DATE, p_routes JSONB) RETURNS INT
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_n INT;
BEGIN
  IF NOT public.is_owner() THEN RAISE EXCEPTION 'Owner only'; END IF;
  IF p_from IS NULL OR p_to IS NULL OR p_to < p_from OR p_to - p_from > 124 THEN RAISE EXCEPTION 'Choose a date range of up to 4 months'; END IF;
  IF p_routes IS NULL OR jsonb_typeof(p_routes) <> 'array' OR jsonb_array_length(p_routes) > 2000 THEN RAISE EXCEPTION 'Routes must be a list'; END IF;
  UPDATE public.bookings SET route_no = NULL
   WHERE instructor_id IS NULL AND route_no IS NOT NULL
     AND (scheduled_start AT TIME ZONE 'America/New_York')::DATE BETWEEN p_from AND p_to;
  UPDATE public.bookings b SET route_no = (r->>'route_no')::INT
    FROM jsonb_array_elements(p_routes) r
   WHERE b.id = (r->>'id')::UUID AND b.instructor_id IS NULL AND b.status IN ('pending', 'confirmed')
     AND (b.scheduled_start AT TIME ZONE 'America/New_York')::DATE BETWEEN p_from AND p_to;
  GET DIAGNOSTICS v_n = ROW_COUNT;
  RETURN v_n;
END; $$;

CREATE OR REPLACE FUNCTION public.assign_route_day(p_date DATE, p_route INT, p_instructor UUID) RETURNS INT
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE r RECORD; v_n INT := 0;
BEGIN
  IF NOT public.is_owner() THEN RAISE EXCEPTION 'Owner only'; END IF;
  FOR r IN SELECT id FROM public.bookings
            WHERE route_no = p_route AND instructor_id IS NULL AND status IN ('pending', 'confirmed') AND NOT time_pending
              AND (scheduled_start AT TIME ZONE 'America/New_York')::DATE = p_date
            ORDER BY scheduled_start
  LOOP
    PERFORM public.place_booking(r.id, p_instructor);   -- raises (and undoes the whole route) if any lesson doesn't fit
    v_n := v_n + 1;
  END LOOP;
  IF v_n = 0 THEN RAISE EXCEPTION 'No unassigned lessons on that route and day'; END IF;
  RETURN v_n;
END; $$;

REVOKE ALL ON FUNCTION public.save_draft_routes(DATE, DATE, JSONB) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.assign_route_day(DATE, INT, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.save_draft_routes(DATE, DATE, JSONB) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.assign_route_day(DATE, INT, UUID) TO authenticated, service_role;
