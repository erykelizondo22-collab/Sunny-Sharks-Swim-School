-- =============================================================================
-- Group lessons with split pay: a self-formed group of up to 4 families, each
-- family pays its own share (package group_8) and gets its own 8-lesson credit.
-- =============================================================================

CREATE TABLE IF NOT EXISTS public.lesson_groups (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name         TEXT NOT NULL CHECK (char_length(name) BETWEEN 1 AND 60),
  organizer_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  package_id   TEXT NOT NULL DEFAULT 'group_8' REFERENCES public.packages(id) ON UPDATE CASCADE,
  group_size   INT  NOT NULL DEFAULT 4 CHECK (group_size BETWEEN 2 AND 8),
  invite_code  TEXT NOT NULL UNIQUE,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.lesson_group_members (
  group_id  UUID NOT NULL REFERENCES public.lesson_groups(id) ON DELETE CASCADE,
  client_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  credit_id UUID REFERENCES public.client_credits(id) ON DELETE SET NULL,
  paid      BOOLEAN NOT NULL DEFAULT FALSE,
  joined_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (group_id, client_id)
);
CREATE INDEX IF NOT EXISTS idx_lgm_client ON public.lesson_group_members(client_id);

ALTER TABLE public.lesson_groups ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.lesson_group_members ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS owner_all_lesson_groups ON public.lesson_groups;
CREATE POLICY owner_all_lesson_groups ON public.lesson_groups FOR ALL TO authenticated
  USING (public.is_owner()) WITH CHECK (public.is_owner());
DROP POLICY IF EXISTS owner_all_lesson_group_members ON public.lesson_group_members;
CREATE POLICY owner_all_lesson_group_members ON public.lesson_group_members FOR ALL TO authenticated
  USING (public.is_owner()) WITH CHECK (public.is_owner());
-- Members may see only their own membership row (the group itself is read through my_lesson_groups())
DROP POLICY IF EXISTS member_read_own_membership ON public.lesson_group_members;
CREATE POLICY member_read_own_membership ON public.lesson_group_members FOR SELECT TO authenticated
  USING (client_id = auth.uid());

-- Create a group; the creator joins automatically
CREATE OR REPLACE FUNCTION public.create_lesson_group(p_name TEXT) RETURNS UUID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_id UUID; v_size INT; v_code TEXT; n INT := 0;
BEGIN
  IF auth.uid() IS NULL OR NOT public.is_client() THEN RAISE EXCEPTION 'Only client accounts can create groups'; END IF;
  IF p_name IS NULL OR btrim(p_name) = '' THEN RAISE EXCEPTION 'Give your group a name'; END IF;
  SELECT COALESCE(group_size, 4) INTO v_size FROM public.packages WHERE id = 'group_8' AND is_active;
  IF v_size IS NULL THEN RAISE EXCEPTION 'Group lessons are not available right now'; END IF;
  LOOP
    v_code := upper(substr(md5(random()::text || clock_timestamp()::text), 1, 6));
    EXIT WHEN NOT EXISTS (SELECT 1 FROM public.lesson_groups WHERE invite_code = v_code);
    n := n + 1; IF n > 20 THEN RAISE EXCEPTION 'Could not create a code, try again'; END IF;
  END LOOP;
  INSERT INTO public.lesson_groups (name, organizer_id, group_size, invite_code)
    VALUES (btrim(p_name), auth.uid(), v_size, v_code) RETURNING id INTO v_id;
  INSERT INTO public.lesson_group_members (group_id, client_id) VALUES (v_id, auth.uid());
  RETURN v_id;
END; $$;

CREATE OR REPLACE FUNCTION public.join_lesson_group(p_code TEXT) RETURNS UUID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE g public.lesson_groups%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL OR NOT public.is_client() THEN RAISE EXCEPTION 'Only client accounts can join groups'; END IF;
  SELECT * INTO g FROM public.lesson_groups WHERE invite_code = upper(btrim(p_code)) FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'No group found with that code'; END IF;
  IF EXISTS (SELECT 1 FROM public.lesson_group_members WHERE group_id = g.id AND client_id = auth.uid()) THEN
    RETURN g.id;
  END IF;
  IF (SELECT count(*) FROM public.lesson_group_members WHERE group_id = g.id) >= g.group_size THEN
    RAISE EXCEPTION 'This group is already full';
  END IF;
  INSERT INTO public.lesson_group_members (group_id, client_id) VALUES (g.id, auth.uid());
  RETURN g.id;
END; $$;

CREATE OR REPLACE FUNCTION public.leave_lesson_group(p_group UUID) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Not authorized'; END IF;
  IF EXISTS (SELECT 1 FROM public.lesson_group_members WHERE group_id = p_group AND client_id = auth.uid() AND paid) THEN
    RAISE EXCEPTION 'You have already paid your share. Contact us to change your spot.';
  END IF;
  DELETE FROM public.lesson_group_members WHERE group_id = p_group AND client_id = auth.uid();
  -- empty groups disappear
  DELETE FROM public.lesson_groups g WHERE g.id = p_group
    AND NOT EXISTS (SELECT 1 FROM public.lesson_group_members m WHERE m.group_id = g.id);
END; $$;

-- Groups the caller belongs to. Other members show first name only.
CREATE OR REPLACE FUNCTION public.my_lesson_groups() RETURNS JSONB
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT COALESCE(jsonb_agg(jsonb_build_object(
      'id', g.id, 'name', g.name, 'inviteCode', g.invite_code, 'groupSize', g.group_size,
      'packageId', g.package_id, 'isOrganizer', g.organizer_id = auth.uid(),
      'members', (SELECT COALESCE(jsonb_agg(jsonb_build_object(
                    'name', COALESCE(NULLIF(split_part(p.full_name, ' ', 1), ''), 'Family'),
                    'paid', m.paid, 'isMe', m.client_id = auth.uid()) ORDER BY m.joined_at), '[]'::jsonb)
                  FROM public.lesson_group_members m JOIN public.profiles p ON p.id = m.client_id
                  WHERE m.group_id = g.id)
    ) ORDER BY g.created_at DESC), '[]'::jsonb)
  FROM public.lesson_groups g
  WHERE auth.uid() IS NOT NULL
    AND EXISTS (SELECT 1 FROM public.lesson_group_members me WHERE me.group_id = g.id AND me.client_id = auth.uid())
$$;

-- Owner overview: every group with full member names and payment status
CREATE OR REPLACE FUNCTION public.owner_lesson_groups() RETURNS JSONB
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT public.is_owner() THEN RAISE EXCEPTION 'Not authorized'; END IF;
  RETURN (SELECT COALESCE(jsonb_agg(jsonb_build_object(
      'id', g.id, 'name', g.name, 'inviteCode', g.invite_code, 'groupSize', g.group_size,
      'createdAt', g.created_at,
      'members', (SELECT COALESCE(jsonb_agg(jsonb_build_object(
                    'clientId', m.client_id, 'name', p.full_name, 'email', p.email,
                    'paid', m.paid, 'creditId', m.credit_id) ORDER BY m.joined_at), '[]'::jsonb)
                  FROM public.lesson_group_members m JOIN public.profiles p ON p.id = m.client_id
                  WHERE m.group_id = g.id)
    ) ORDER BY g.created_at DESC), '[]'::jsonb) FROM public.lesson_groups g);
END; $$;

-- Called by the stripe webhook (service role) once a share is paid
CREATE OR REPLACE FUNCTION public.mark_group_member_paid(p_group UUID, p_client UUID, p_credit UUID) RETURNS VOID
LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  UPDATE public.lesson_group_members SET paid = TRUE, credit_id = p_credit
  WHERE group_id = p_group AND client_id = p_client
$$;

REVOKE ALL ON FUNCTION public.create_lesson_group(text), public.join_lesson_group(text),
  public.leave_lesson_group(uuid), public.my_lesson_groups(), public.owner_lesson_groups(),
  public.mark_group_member_paid(uuid, uuid, uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.create_lesson_group(text), public.join_lesson_group(text),
  public.leave_lesson_group(uuid), public.my_lesson_groups(), public.owner_lesson_groups() TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.mark_group_member_paid(uuid, uuid, uuid) TO service_role;
