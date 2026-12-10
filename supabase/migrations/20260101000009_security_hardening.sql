-- =============================================================================
-- Security hardening (safe to re-run)
--  * get_client_dashboard / get_instructor_schedule: only the person themself (or the owner) may read
--  * RPCs no longer callable without signing in
--  * every SECURITY DEFINER function pins its search_path
--  * public instructor list moves from a SECURITY DEFINER view to a narrow function
-- =============================================================================

CREATE OR REPLACE FUNCTION public.get_client_dashboard(p_client_id UUID) RETURNS JSONB
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NOT NULL AND auth.uid() <> p_client_id AND NOT public.is_owner() THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  RETURN jsonb_build_object(
    'credits', (
      SELECT COALESCE(jsonb_agg(jsonb_build_object(
               'id', cc.id, 'packageName', p.name, 'totalLessons', cc.total_lessons,
               'remainingLessons', cc.remaining_lessons, 'purchasedAt', cc.purchased_at,
               'expiresAt', cc.expires_at) ORDER BY cc.purchased_at), '[]'::jsonb)
      FROM public.client_credits cc
      JOIN public.packages p ON p.id = cc.package_id
      WHERE cc.client_id = p_client_id AND cc.is_active = TRUE AND cc.remaining_lessons > 0
    ),
    'upcomingBookings', (
      SELECT COALESCE(jsonb_agg(jsonb_build_object(
               'id', b.id, 'status', b.status,
               'scheduledStart', b.scheduled_start, 'scheduledEnd', b.scheduled_end,
               'swimmer', jsonb_build_object('nickname', s.nickname, 'skillLevel', s.skill_level),
               'instructor', jsonb_build_object('fullName', ipr.full_name),
               'address', jsonb_build_object('label', ca.label, 'city', ca.city, 'gateCode', ca.gate_code)
             ) ORDER BY b.scheduled_start), '[]'::jsonb)
      FROM public.bookings b
      JOIN public.swimmers s ON s.id = b.swimmer_id
      LEFT JOIN public.profiles ipr ON ipr.id = b.instructor_id
      LEFT JOIN public.client_addresses ca ON ca.id = b.address_id
      WHERE b.client_id = p_client_id AND b.status IN ('pending','confirmed') AND b.scheduled_start >= NOW()
    ),
    'swimmers', (
      SELECT COALESCE(jsonb_agg(jsonb_build_object(
               'id', s.id, 'nickname', s.nickname, 'ageGroup', s.age_group,
               'skillLevel', s.skill_level, 'comfortNotes', s.comfort_notes)), '[]'::jsonb)
      FROM public.swimmers s
      WHERE s.client_id = p_client_id AND s.is_active = TRUE
    ),
    'recentLogs', (
      SELECT COALESCE(jsonb_agg(x.j ORDER BY x.created_at DESC), '[]'::jsonb)
      FROM (
        SELECT ll.created_at,
               jsonb_build_object('id', ll.id, 'status', ll.status, 'date', ll.started_at,
                                  'durationMinutes', ll.duration_minutes, 'skillsCovered', ll.skills_covered,
                                  'progressNotes', ll.progress_notes, 'nextFocus', ll.next_focus) AS j
        FROM public.lesson_logs ll
        WHERE ll.client_id = p_client_id
        ORDER BY ll.created_at DESC
        LIMIT 10
      ) x
    )
  );
END; $$;

CREATE OR REPLACE FUNCTION public.get_instructor_schedule(p_instructor_id UUID, p_date DATE) RETURNS JSONB
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NOT NULL AND auth.uid() <> p_instructor_id AND NOT public.is_owner() THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  RETURN jsonb_build_object(
    'date', p_date,
    'instructor', (
      SELECT jsonb_build_object('serviceZones', ip.service_zones, 'bufferMinutes', ip.buffer_minutes,
                                'maxDailyLessons', ip.max_daily_lessons)
      FROM public.instructor_profiles ip WHERE ip.id = p_instructor_id
    ),
    'schedule', (
      SELECT COALESCE(jsonb_agg(jsonb_build_object(
               'id', b.id, 'status', b.status, 'startTime', b.scheduled_start, 'endTime', b.scheduled_end,
               'notes', b.notes,
               'swimmer', jsonb_build_object('nickname', s.nickname, 'skillLevel', s.skill_level, 'ageGroup', s.age_group),
               'address', jsonb_build_object('label', ca.label, 'addressLine1', ca.address_line1,
                                             'addressLine2', ca.address_line2, 'city', ca.city,
                                             'zipCode', ca.zip_code, 'gateCode', ca.gate_code,
                                             'parkingNotes', ca.parking_notes, 'poolType', ca.pool_type),
               'creditRemaining', cc.remaining_lessons
             ) ORDER BY b.scheduled_start), '[]'::jsonb)
      FROM public.bookings b
      JOIN public.swimmers s ON s.id = b.swimmer_id
      LEFT JOIN public.client_addresses ca ON ca.id = b.address_id
      LEFT JOIN public.client_credits cc ON cc.id = b.credit_id
      WHERE b.instructor_id = p_instructor_id
        AND (b.scheduled_start AT TIME ZONE 'America/New_York')::DATE = p_date
    ),
    'alerts', jsonb_build_object(
      'expiringCredentials', (
        SELECT COALESCE(jsonb_agg(jsonb_build_object('type', ic.type, 'expiryDate', ic.expiry_date)), '[]'::jsonb)
        FROM public.instructor_credentials ic
        WHERE ic.instructor_id = p_instructor_id
          AND ic.expiry_date BETWEEN CURRENT_DATE AND CURRENT_DATE + 30
      ),
      'expiredCredentials', (
        SELECT COALESCE(jsonb_agg(jsonb_build_object('type', ic.type, 'expiryDate', ic.expiry_date)), '[]'::jsonb)
        FROM public.instructor_credentials ic
        WHERE ic.instructor_id = p_instructor_id AND ic.expiry_date < CURRENT_DATE
      )
    )
  );
END; $$;


-- Pin search_path on every SECURITY DEFINER function that does not set one (stops schema-shadowing attacks)
DO $$
DECLARE r record;
BEGIN
  FOR r IN SELECT p.oid::regprocedure AS sig FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
            WHERE n.nspname = 'public' AND p.prokind = 'f' AND p.prosecdef
              AND NOT EXISTS (SELECT 1 FROM unnest(COALESCE(p.proconfig, '{}'::text[])) c WHERE c LIKE 'search_path=%')
  LOOP
    EXECUTE format('ALTER FUNCTION %s SET search_path = public', r.sig);
  END LOOP;
END $$;

-- Signed-in only
REVOKE ALL ON FUNCTION public.get_client_dashboard(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_instructor_schedule(uuid, date) FROM PUBLIC, anon;
DO $$ BEGIN
  IF to_regprocedure('public.get_instructor_availability(uuid,date,date)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION public.get_instructor_availability(uuid, date, date) FROM PUBLIC, anon;
    GRANT EXECUTE ON FUNCTION public.get_instructor_availability(uuid, date, date) TO authenticated, service_role;
  END IF;
END $$;
REVOKE ALL ON FUNCTION public.can_instructor_take_booking(uuid, timestamptz, timestamptz, uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.current_user_role() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_client_dashboard(uuid), public.get_instructor_schedule(uuid, date),
  public.can_instructor_take_booking(uuid, timestamptz, timestamptz, uuid),
  public.current_user_role() TO authenticated, service_role;
-- decrement_credit stays service-role only (see migration 8)

-- Public instructor list: a narrow function instead of a SECURITY DEFINER view
DROP VIEW IF EXISTS public.public_instructors;
CREATE OR REPLACE FUNCTION public.get_public_instructors()
RETURNS TABLE (id uuid, full_name text, public_title text, bio text, specialties text[], photo_path text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT ip.id, p.full_name, ip.public_title, ip.bio, ip.specialties, ip.photo_path
  FROM public.instructor_profiles ip JOIN public.profiles p ON p.id = ip.id
  WHERE ip.is_active = TRUE AND ip.show_on_site = TRUE
  ORDER BY p.full_name
$$;
REVOKE ALL ON FUNCTION public.get_public_instructors() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_public_instructors() TO anon, authenticated, service_role;

-- Also pin search_path on the (non-definer) RLS helper functions
DO $$
DECLARE r record;
BEGIN
  FOR r IN SELECT p.oid::regprocedure AS sig FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
            WHERE n.nspname = 'public' AND p.prokind = 'f'
              AND p.proname IN ('handle_updated_at','is_instructor','is_client','current_instructor_id','is_owner')
              AND NOT EXISTS (SELECT 1 FROM unnest(COALESCE(p.proconfig, '{}'::text[])) c WHERE c LIKE 'search_path=%')
  LOOP
    EXECUTE format('ALTER FUNCTION %s SET search_path = public', r.sig);
  END LOOP;
END $$;
