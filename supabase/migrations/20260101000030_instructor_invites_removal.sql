-- =============================================================================
-- 30. Text-a-link instructor invites + removing (firing) an instructor
--   * instructor_invites: one-time, expiring invite links. Only a hash of the secret link token is stored. The owner creates
--     invites through the instructor-invite edge function; the person opens the link and sets up their own login there.
--   * is_instructor() now also requires an ACTIVE instructor record, so a removed instructor loses access to data
--     immediately, even while an old login token is still valid.
--   * owner_remove_instructor(): deactivates the instructor, hides them from the public site, bans the login, ends every
--     session, unassigns their upcoming lessons (back to 'pending' for re-assigning) and releases their packages.
--     Completed lessons, pay and history stay untouched.
--   * owner_reinstate_instructor(): the reverse (they sign in again with their old password).
-- =============================================================================

CREATE TABLE IF NOT EXISTS public.instructor_invites (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  token_hash   TEXT NOT NULL UNIQUE,
  full_name    TEXT NOT NULL,
  phone        TEXT,
  pay_level_id UUID REFERENCES public.pay_levels(id) ON DELETE SET NULL,
  worker_type  TEXT NOT NULL DEFAULT 'employee' CHECK (worker_type IN ('employee', 'contractor')),
  created_by   UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  expires_at   TIMESTAMPTZ NOT NULL DEFAULT NOW() + INTERVAL '7 days',
  accepted_at  TIMESTAMPTZ,
  accepted_by  UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  revoked_at   TIMESTAMPTZ
);

ALTER TABLE public.instructor_invites ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "owner_all_instructor_invites" ON public.instructor_invites;
CREATE POLICY "owner_all_instructor_invites" ON public.instructor_invites FOR ALL USING (public.is_owner()) WITH CHECK (public.is_owner());
REVOKE ALL ON public.instructor_invites FROM PUBLIC, anon;
REVOKE INSERT, DELETE ON public.instructor_invites FROM authenticated;
GRANT SELECT, UPDATE ON public.instructor_invites TO authenticated;

-- An instructor must have an active instructor record (security definer so the check can't recurse through RLS)
CREATE OR REPLACE FUNCTION public.is_instructor() RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT COALESCE(public.current_user_role() = 'instructor', FALSE)
     AND EXISTS (SELECT 1 FROM public.instructor_profiles ip WHERE ip.id = auth.uid() AND ip.is_active IS NOT FALSE)
$$;

CREATE OR REPLACE FUNCTION public.owner_remove_instructor(p_id UUID) RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_lessons INT; v_packages INT;
BEGIN
  IF NOT public.is_owner() THEN RAISE EXCEPTION 'Owner only'; END IF;
  IF p_id = auth.uid() THEN RAISE EXCEPTION 'You cannot remove your own account'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.instructor_profiles WHERE id = p_id) THEN RAISE EXCEPTION 'Instructor not found'; END IF;

  UPDATE public.instructor_profiles SET is_active = FALSE, show_on_site = FALSE WHERE id = p_id;

  WITH u AS (
    UPDATE public.bookings SET instructor_id = NULL, route_no = NULL, status = 'pending'
     WHERE instructor_id = p_id AND scheduled_start > NOW() AND status IN ('pending', 'confirmed', 'weather_hold')
     RETURNING 1)
  SELECT COUNT(*) INTO v_lessons FROM u;

  WITH u AS (
    UPDATE public.client_credits SET instructor_id = NULL WHERE instructor_id = p_id RETURNING 1)
  SELECT COUNT(*) INTO v_packages FROM u;

  -- Block sign-in and end every session
  UPDATE auth.users SET banned_until = NOW() + INTERVAL '100 years' WHERE id = p_id;
  DELETE FROM auth.sessions WHERE user_id = p_id;

  RETURN jsonb_build_object('lessons_unassigned', v_lessons, 'packages_released', v_packages);
END; $$;
REVOKE ALL ON FUNCTION public.owner_remove_instructor(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.owner_remove_instructor(UUID) TO authenticated;

CREATE OR REPLACE FUNCTION public.owner_reinstate_instructor(p_id UUID) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT public.is_owner() THEN RAISE EXCEPTION 'Owner only'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.instructor_profiles WHERE id = p_id) THEN RAISE EXCEPTION 'Instructor not found'; END IF;
  UPDATE auth.users SET banned_until = NULL WHERE id = p_id;
  UPDATE public.instructor_profiles SET is_active = TRUE WHERE id = p_id;
END; $$;
REVOKE ALL ON FUNCTION public.owner_reinstate_instructor(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.owner_reinstate_instructor(UUID) TO authenticated;
