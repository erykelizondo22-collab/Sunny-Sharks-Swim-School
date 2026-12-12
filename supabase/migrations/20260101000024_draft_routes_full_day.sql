-- Full-day stacking can move a lesson anywhere inside the same day's open hours (up to 8 hours), still only for lessons with no instructor yet.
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
  UPDATE public.bookings b
     SET route_no = (r->>'route_no')::INT,
         scheduled_start = COALESCE((r->>'start')::TIMESTAMPTZ, b.scheduled_start),
         scheduled_end = COALESCE((r->>'start')::TIMESTAMPTZ, b.scheduled_start) + (b.scheduled_end - b.scheduled_start)
    FROM jsonb_array_elements(p_routes) r
   WHERE b.id = (r->>'id')::UUID AND b.instructor_id IS NULL AND b.status IN ('pending', 'confirmed') AND NOT b.time_pending
     AND (b.scheduled_start AT TIME ZONE 'America/New_York')::DATE BETWEEN p_from AND p_to
     AND (r->>'start' IS NULL OR (
           (((r->>'start')::TIMESTAMPTZ) AT TIME ZONE 'America/New_York')::DATE = (b.scheduled_start AT TIME ZONE 'America/New_York')::DATE
           AND ABS(EXTRACT(EPOCH FROM ((r->>'start')::TIMESTAMPTZ - b.scheduled_start))) <= 28800));
  GET DIAGNOSTICS v_n = ROW_COUNT;
  RETURN v_n;
END; $$;
REVOKE ALL ON FUNCTION public.save_draft_routes(DATE, DATE, JSONB) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.save_draft_routes(DATE, DATE, JSONB) TO authenticated, service_role;
