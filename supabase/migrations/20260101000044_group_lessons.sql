-- Group lessons: a "crew" of exactly 4 kids (any families) books one 30-minute lesson together.
--  * Each kid uses their own paid group_8 credit (one lesson each).
--  * Toddlers (age 3 and under) only mix with toddlers; kids 4 and up must share a skill level.
--  * The lesson is only booked when all 4 kids are in the crew (nothing is held half-full).
--  * The instructor is paid for ONE lesson, not four.

ALTER TABLE public.bookings ADD COLUMN IF NOT EXISTS group_lesson_id UUID;
ALTER TABLE public.bookings ADD COLUMN IF NOT EXISTS group_crew_id UUID;
CREATE INDEX IF NOT EXISTS bookings_group_lesson_idx ON public.bookings (group_lesson_id) WHERE group_lesson_id IS NOT NULL;

CREATE TABLE IF NOT EXISTS public.group_crews (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  host_client_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  host_address_id UUID NOT NULL REFERENCES public.client_addresses(id) ON DELETE CASCADE,
  invite_code TEXT NOT NULL UNIQUE DEFAULT upper(substr(md5(random()::TEXT || clock_timestamp()::TEXT), 1, 6)),
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.group_crew_members (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  crew_id UUID NOT NULL REFERENCES public.group_crews(id) ON DELETE CASCADE,
  client_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  swimmer_id UUID NOT NULL REFERENCES public.swimmers(id) ON DELETE CASCADE,
  credit_id UUID NOT NULL REFERENCES public.client_credits(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (swimmer_id),
  UNIQUE (credit_id)
);
CREATE INDEX IF NOT EXISTS group_crew_members_crew_idx ON public.group_crew_members (crew_id);

ALTER TABLE public.group_crews ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.group_crew_members ENABLE ROW LEVEL SECURITY;

CREATE OR REPLACE FUNCTION public.is_crew_member(p_crew UUID) RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public' AS $$
  SELECT EXISTS (SELECT 1 FROM public.group_crews c WHERE c.id = p_crew AND c.host_client_id = auth.uid())
      OR EXISTS (SELECT 1 FROM public.group_crew_members m WHERE m.crew_id = p_crew AND m.client_id = auth.uid());
$$;

DROP POLICY IF EXISTS group_crews_select ON public.group_crews;
CREATE POLICY group_crews_select ON public.group_crews FOR SELECT TO authenticated
  USING (public.is_owner() OR public.is_crew_member(id));
DROP POLICY IF EXISTS group_crew_members_select ON public.group_crew_members;
CREATE POLICY group_crew_members_select ON public.group_crew_members FOR SELECT TO authenticated
  USING (public.is_owner() OR client_id = auth.uid() OR public.is_crew_member(crew_id));
-- No direct INSERT/UPDATE/DELETE: everything goes through the functions below.

-- ---------------------------------------------------------------------------
-- Which group a kid belongs in on a given day: 'toddler' (3 and under) or their skill level
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.swimmer_band(p_swimmer UUID, p_on DATE DEFAULT NULL) RETURNS TEXT
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE s public.swimmers%ROWTYPE; v_age INT; v_on DATE := COALESCE(p_on, (NOW() AT TIME ZONE 'America/New_York')::DATE);
BEGIN
  SELECT * INTO s FROM public.swimmers WHERE id = p_swimmer;
  IF NOT FOUND THEN RAISE EXCEPTION 'Swimmer not found'; END IF;
  IF s.date_of_birth IS NOT NULL THEN
    v_age := EXTRACT(YEAR FROM age(v_on, s.date_of_birth))::INT;
    IF v_age <= 3 THEN RETURN 'toddler'; END IF;
    RETURN 'skill:' || s.skill_level::TEXT;
  END IF;
  IF s.age_group = 'Under 3' THEN RETURN 'toddler'; END IF;
  IF s.age_group = '3–5' THEN
    RAISE EXCEPTION 'Please add % birthday on the Swimmers page so we can tell whether they are a toddler (3 and under) or 4 and up', s.nickname || '''s';
  END IF;
  RETURN 'skill:' || s.skill_level::TEXT;
END; $$;

CREATE OR REPLACE FUNCTION public.band_label(p_band TEXT) RETURNS TEXT
LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE WHEN p_band = 'toddler' THEN 'Toddlers (3 and under)'
              ELSE initcap(replace(replace(p_band, 'skill:', ''), '_', ' ')) END;
$$;

-- ---------------------------------------------------------------------------
-- Crew management
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.create_group_crew(p_address UUID) RETURNS UUID
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE v_id UUID;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Sign in first'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.client_addresses WHERE id = p_address AND client_id = auth.uid() AND is_active) THEN
    RAISE EXCEPTION 'Please choose one of your pool addresses';
  END IF;
  INSERT INTO public.group_crews (host_client_id, host_address_id) VALUES (auth.uid(), p_address) RETURNING id INTO v_id;
  RETURN v_id;
END; $$;

CREATE OR REPLACE FUNCTION public.crew_add_swimmer(p_code TEXT, p_swimmer UUID, p_credit UUID) RETURNS UUID
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE c public.group_crews%ROWTYPE; cr public.client_credits%ROWTYPE; v_n INT; v_band TEXT; v_other TEXT; v_held INT; v_id UUID; sw public.swimmers%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Sign in first'; END IF;
  SELECT * INTO c FROM public.group_crews WHERE invite_code = upper(trim(p_code)) AND is_active FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'That group code was not found'; END IF;
  SELECT * INTO sw FROM public.swimmers WHERE id = p_swimmer AND client_id = auth.uid() AND is_active;
  IF NOT FOUND THEN RAISE EXCEPTION 'Please choose your own swimmer'; END IF;
  IF NOT public.waiver_ok(p_swimmer) THEN RAISE EXCEPTION 'Please sign the liability waiver for % first', sw.nickname; END IF;
  SELECT * INTO cr FROM public.client_credits WHERE id = p_credit AND client_id = auth.uid() AND is_active
     AND remaining_lessons > 0 AND (expires_at IS NULL OR expires_at > NOW());
  IF NOT FOUND THEN RAISE EXCEPTION 'That lesson credit is not available'; END IF;
  IF cr.package_id IS DISTINCT FROM 'group_8' THEN RAISE EXCEPTION 'Group lessons need a Group Lessons package (one for each child)'; END IF;
  IF public.credit_needs_payment(cr.payment_status) THEN RAISE EXCEPTION 'That package is waiting for payment. Once it is paid you can join a group.'; END IF;
  SELECT COUNT(*) INTO v_held FROM public.bookings WHERE credit_id = p_credit AND status IN ('pending','confirmed') AND scheduled_start >= NOW();
  IF v_held >= cr.remaining_lessons THEN RAISE EXCEPTION 'All of that package''s lessons are already booked'; END IF;
  IF EXISTS (SELECT 1 FROM public.group_crew_members WHERE swimmer_id = p_swimmer) THEN RAISE EXCEPTION '% is already in a group. Leave it first to join another.', sw.nickname; END IF;
  IF EXISTS (SELECT 1 FROM public.group_crew_members WHERE credit_id = p_credit) THEN RAISE EXCEPTION 'That package is already used by a group'; END IF;

  SELECT COUNT(*) INTO v_n FROM public.group_crew_members WHERE crew_id = c.id;
  IF v_n >= 4 THEN RAISE EXCEPTION 'This group already has 4 kids'; END IF;

  v_band := public.swimmer_band(p_swimmer, NULL);
  SELECT public.swimmer_band(m.swimmer_id, NULL) INTO v_other FROM public.group_crew_members m WHERE m.crew_id = c.id ORDER BY m.created_at LIMIT 1;
  IF v_other IS NOT NULL AND v_other <> v_band THEN
    RAISE EXCEPTION 'This group is for % and % is in %. Kids are grouped by age and skill so everyone gets the right lesson.', public.band_label(v_other), sw.nickname, public.band_label(v_band);
  END IF;

  INSERT INTO public.group_crew_members (crew_id, client_id, swimmer_id, credit_id) VALUES (c.id, auth.uid(), p_swimmer, p_credit) RETURNING id INTO v_id;
  RETURN c.id;
END; $$;

CREATE OR REPLACE FUNCTION public.crew_remove_member(p_member UUID) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE m public.group_crew_members%ROWTYPE; c public.group_crews%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Sign in first'; END IF;
  SELECT * INTO m FROM public.group_crew_members WHERE id = p_member;
  IF NOT FOUND THEN RAISE EXCEPTION 'Member not found'; END IF;
  SELECT * INTO c FROM public.group_crews WHERE id = m.crew_id;
  IF m.client_id <> auth.uid() AND c.host_client_id <> auth.uid() AND NOT public.is_owner() THEN RAISE EXCEPTION 'Not allowed'; END IF;
  DELETE FROM public.group_crew_members WHERE id = p_member;
END; $$;

CREATE OR REPLACE FUNCTION public.crew_close(p_crew UUID) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.group_crews WHERE id = p_crew AND (host_client_id = auth.uid() OR public.is_owner())) THEN RAISE EXCEPTION 'Only the host can close this group'; END IF;
  DELETE FROM public.group_crew_members WHERE crew_id = p_crew;
  UPDATE public.group_crews SET is_active = FALSE WHERE id = p_crew;
END; $$;

-- What a family sees: their groups, the kids in them (first name + level only) and booked sessions
CREATE OR REPLACE FUNCTION public.my_crews() RETURNS JSONB
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE v JSONB;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Sign in first'; END IF;
  SELECT COALESCE(jsonb_agg(x ORDER BY (x->>'created_at')), '[]'::JSONB) INTO v FROM (
    SELECT jsonb_build_object(
      'id', c.id, 'code', c.invite_code, 'created_at', c.created_at,
      'is_host', c.host_client_id = auth.uid(),
      'address_label', CASE WHEN c.host_client_id = auth.uid() THEN a.label ELSE NULL END,
      'city', a.city,
      'host_name', split_part(COALESCE(p.full_name, 'A family'), ' ', 1),
      'members', COALESCE((SELECT jsonb_agg(jsonb_build_object(
                  'id', m.id, 'nickname', s.nickname, 'mine', m.client_id = auth.uid(),
                  'level', public.band_label(public.swimmer_band(m.swimmer_id, NULL)),
                  'lessons_left', cc.remaining_lessons) ORDER BY m.created_at)
                FROM public.group_crew_members m
                JOIN public.swimmers s ON s.id = m.swimmer_id
                JOIN public.client_credits cc ON cc.id = m.credit_id
               WHERE m.crew_id = c.id), '[]'::JSONB),
      'sessions', COALESCE((SELECT jsonb_agg(jsonb_build_object('group_lesson_id', g.gid, 'start', g.st, 'kids', g.n, 'status', g.stat) ORDER BY g.st)
                FROM (SELECT b.group_lesson_id AS gid, MIN(b.scheduled_start) AS st, COUNT(*) FILTER (WHERE b.status <> 'cancelled') AS n, MIN(b.status::TEXT) AS stat
                        FROM public.bookings b WHERE b.group_crew_id = c.id AND b.scheduled_start >= NOW() - INTERVAL '1 day' AND b.status IN ('pending','confirmed')
                       GROUP BY b.group_lesson_id) g), '[]'::JSONB)
    ) AS x
    FROM public.group_crews c
    JOIN public.client_addresses a ON a.id = c.host_address_id
    LEFT JOIN public.profiles p ON p.id = c.host_client_id
    WHERE c.is_active AND public.is_crew_member(c.id)
  ) q;
  RETURN v;
END; $$;

-- ---------------------------------------------------------------------------
-- Book one group lesson (all 4 kids at once, at the host's pool)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.book_group_lesson(p_crew UUID, p_start TIMESTAMPTZ) RETURNS UUID
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE c public.group_crews%ROWTYPE; m RECORD; v_n INT; v_band TEXT; v_b TEXT; v_end TIMESTAMPTZ := p_start + INTERVAL '30 minutes';
        v_seat UUID; v_instr UUID; v_gid UUID := gen_random_uuid(); v_held INT; v_day DATE := (p_start AT TIME ZONE 'America/New_York')::DATE;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Sign in first'; END IF;
  SELECT * INTO c FROM public.group_crews WHERE id = p_crew AND is_active FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Group not found'; END IF;
  IF c.host_client_id <> auth.uid() THEN RAISE EXCEPTION 'Only the host family can choose the time'; END IF;
  SELECT COUNT(*) INTO v_n FROM public.group_crew_members WHERE crew_id = c.id;
  IF v_n <> 4 THEN RAISE EXCEPTION 'A group lesson needs exactly 4 kids. You have % so far.', v_n; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.group_crew_members WHERE crew_id = c.id AND client_id = auth.uid()) THEN
    RAISE EXCEPTION 'The host family needs at least one child in the group';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.client_addresses WHERE id = c.host_address_id AND is_active) THEN RAISE EXCEPTION 'The host pool address is no longer active'; END IF;

  FOR m IN SELECT gm.*, s.nickname FROM public.group_crew_members gm JOIN public.swimmers s ON s.id = gm.swimmer_id WHERE gm.crew_id = c.id LOOP
    v_b := public.swimmer_band(m.swimmer_id, v_day);
    IF v_band IS NULL THEN v_band := v_b;
    ELSIF v_band <> v_b THEN
      RAISE EXCEPTION '% is now in a different level than the rest of the group (%). Please update the group.', m.nickname, public.band_label(v_b);
    END IF;
    IF NOT public.waiver_ok(m.swimmer_id) THEN RAISE EXCEPTION '% needs a signed waiver first', m.nickname; END IF;
    PERFORM 1 FROM public.client_credits cc WHERE cc.id = m.credit_id AND cc.is_active AND cc.remaining_lessons > 0
       AND (cc.expires_at IS NULL OR cc.expires_at > NOW()) AND cc.package_id = 'group_8' AND NOT public.credit_needs_payment(cc.payment_status);
    IF NOT FOUND THEN RAISE EXCEPTION '%''s group package is unpaid, used up or expired', m.nickname; END IF;
    SELECT COUNT(*) INTO v_held FROM public.bookings WHERE credit_id = m.credit_id AND status IN ('pending','confirmed') AND scheduled_start >= NOW();
    IF v_held >= (SELECT remaining_lessons FROM public.client_credits WHERE id = m.credit_id) THEN
      RAISE EXCEPTION '% has no group lessons left to book', m.nickname;
    END IF;
    IF EXISTS (SELECT 1 FROM public.bookings b WHERE b.swimmer_id = m.swimmer_id AND b.status IN ('pending','confirmed')
                AND b.scheduled_start < v_end AND b.scheduled_end > p_start) THEN
      RAISE EXCEPTION '% already has a lesson at that time', m.nickname;
    END IF;
  END LOOP;

  PERFORM pg_advisory_xact_lock(hashtext('seat-day-' || v_day::TEXT));
  SELECT o.seat_id INTO v_seat FROM public.get_open_slots(c.host_address_id, v_day, v_day, 30, NULL) o WHERE o.slot_start = p_start LIMIT 1;
  IF v_seat IS NULL OR public.seat_slot_check(v_seat, c.host_address_id, p_start, v_end, NULL) < 0 THEN
    RAISE EXCEPTION 'That time is not available. Please pick another time.';
  END IF;
  SELECT instructor_id INTO v_instr FROM public.seats WHERE id = v_seat;

  PERFORM set_config('app.seat_booking', '1', TRUE);
  FOR m IN SELECT * FROM public.group_crew_members WHERE crew_id = c.id ORDER BY created_at LOOP
    INSERT INTO public.bookings (client_id, swimmer_id, address_id, credit_id, package_id, status, scheduled_start, scheduled_end, seat_id, instructor_id, group_lesson_id, group_crew_id)
    VALUES (m.client_id, m.swimmer_id, c.host_address_id, m.credit_id, 'group_8', 'pending', p_start, v_end, v_seat, v_instr, v_gid, c.id);
  END LOOP;
  PERFORM set_config('app.seat_booking', '', TRUE);
  RETURN v_gid;
END; $$;

-- ---------------------------------------------------------------------------
-- Existing rules that must understand a group lesson
-- ---------------------------------------------------------------------------
-- 1) The seat's daily cap counts one group lesson as one lesson
DO $$
DECLARE d TEXT := pg_get_functiondef('public.seat_slot_check(uuid,uuid,timestamptz,timestamptz,uuid)'::regprocedure);
BEGIN
  IF position('SELECT COUNT(*) INTO v_n FROM public.bookings b' IN d) = 0 THEN RAISE EXCEPTION 'seat_slot_check changed shape'; END IF;
  EXECUTE replace(d, 'SELECT COUNT(*) INTO v_n FROM public.bookings b', 'SELECT COUNT(DISTINCT COALESCE(b.group_lesson_id, b.id)) INTO v_n FROM public.bookings b');
END $$;

-- 2) Pay the instructor once per group lesson (owner/instructor completion path)
DO $$
DECLARE d TEXT := pg_get_functiondef('public.complete_lesson(uuid,uuid,booking_status,timestamptz,timestamptz,text[],text,text,numeric,boolean,boolean,text)'::regprocedure);
BEGIN
  IF position('INSERT INTO public.lesson_logs (' IN d) = 0 THEN RAISE EXCEPTION 'complete_lesson changed shape'; END IF;
  EXECUTE replace(d, 'INSERT INTO public.lesson_logs (',
    'IF b.group_lesson_id IS NOT NULL AND p_status = ''completed'' AND EXISTS (
         SELECT 1 FROM public.lesson_logs l JOIN public.bookings gb ON gb.id = l.booking_id
          WHERE gb.group_lesson_id = b.group_lesson_id AND l.booking_id <> b.id AND l.status = ''completed'') THEN
       v_pay := 0; v_mile_pay := 0; v_gap := 0;
     END IF;
     INSERT INTO public.lesson_logs (');
END $$;

-- 3) ...and when an instructor logs it themselves, the log trigger recalculates pay: same rule
DO $$
DECLARE d TEXT := pg_get_functiondef('public.guard_lesson_log_insert()'::regprocedure);
        k TEXT := 'NEW.mileage_pay_cents := ROUND(COALESCE(NEW.mileage_miles, 0) * COALESCE(v_mile_rate, 0))::INT;';
BEGIN
  IF position(k IN d) = 0 THEN RAISE EXCEPTION 'guard_lesson_log_insert changed shape'; END IF;
  EXECUTE replace(d, k, k || '
  IF NEW.status = ''completed'' AND EXISTS (
       SELECT 1 FROM public.bookings mb WHERE mb.id = NEW.booking_id AND mb.group_lesson_id IS NOT NULL
          AND EXISTS (SELECT 1 FROM public.lesson_logs l JOIN public.bookings gb ON gb.id = l.booking_id
                       WHERE gb.group_lesson_id = mb.group_lesson_id AND l.booking_id <> mb.id AND l.status = ''completed'')) THEN
    NEW.instructor_pay_cents := 0; NEW.mileage_pay_cents := 0;
  END IF;');
END $$;

-- 4) A group lesson moves only as a whole, so families cannot move one kid out of it
DO $$
DECLARE d TEXT := pg_get_functiondef('public.reschedule_lesson_slot(uuid,timestamptz)'::regprocedure);
        k TEXT := 'IF NOT FOUND THEN RAISE EXCEPTION ''Booking not found''; END IF;';
BEGIN
  IF position(k IN d) = 0 THEN RAISE EXCEPTION 'reschedule_lesson_slot changed shape'; END IF;
  EXECUTE replace(d, k, k || '
  IF b.group_lesson_id IS NOT NULL THEN RAISE EXCEPTION ''Group lessons cannot be moved. Cancel your child''''s spot, or ask us to change the group time.''; END IF;');
END $$;

-- 5) Nobody but the owner or the booking functions can change which group a booking belongs to
DO $$
DECLARE d TEXT := pg_get_functiondef('public.guard_booking_update()'::regprocedure);
        k TEXT := '  IF OLD.instructor_id = v_uid THEN';
BEGIN
  IF position(k IN d) = 0 THEN RAISE EXCEPTION 'guard_booking_update changed shape'; END IF;
  EXECUTE replace(d, k, '  IF NEW.group_lesson_id IS DISTINCT FROM OLD.group_lesson_id OR NEW.group_crew_id IS DISTINCT FROM OLD.group_crew_id THEN
    RAISE EXCEPTION ''Group lesson details cannot be changed here'';
  END IF;
' || k);
END $$;

-- live refresh
DO $$ BEGIN
  BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.group_crews; EXCEPTION WHEN duplicate_object THEN NULL; END;
  BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.group_crew_members; EXCEPTION WHEN duplicate_object THEN NULL; END;
END $$;

GRANT EXECUTE ON FUNCTION public.create_group_crew(UUID), public.crew_add_swimmer(TEXT, UUID, UUID), public.crew_remove_member(UUID),
  public.crew_close(UUID), public.my_crews(), public.book_group_lesson(UUID, TIMESTAMPTZ), public.swimmer_band(UUID, DATE) TO authenticated;
