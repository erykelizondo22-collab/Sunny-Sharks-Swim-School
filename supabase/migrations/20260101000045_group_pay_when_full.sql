-- Group lessons: kids join a group for free. Once all 4 kids are in, each family is asked to pay for its own kids
-- (one Group package per child). The host can then book a time once all 4 are paid.

ALTER TABLE public.group_crew_members ALTER COLUMN credit_id DROP NOT NULL;
DROP FUNCTION IF EXISTS public.crew_add_swimmer(TEXT, UUID, UUID);

-- Give every kid in a full group a package to pay for (reuse a paid, unused Group package the family already has)
CREATE OR REPLACE FUNCTION public.crew_assign_credits(p_crew UUID) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE m RECORD; v_credit UUID; v_price INT; v_count INT;
BEGIN
  SELECT price_cents, lesson_count INTO v_price, v_count FROM public.packages WHERE id = 'group_8';
  FOR m IN SELECT * FROM public.group_crew_members WHERE crew_id = p_crew AND credit_id IS NULL ORDER BY created_at LOOP
    SELECT cc.id INTO v_credit FROM public.client_credits cc
     WHERE cc.client_id = m.client_id AND cc.package_id = 'group_8' AND cc.is_active AND cc.remaining_lessons > 0
       AND NOT public.credit_needs_payment(cc.payment_status) AND (cc.expires_at IS NULL OR cc.expires_at > NOW())
       AND NOT EXISTS (SELECT 1 FROM public.group_crew_members x WHERE x.credit_id = cc.id)
     ORDER BY cc.purchased_at LIMIT 1;
    IF v_credit IS NULL THEN
      INSERT INTO public.client_credits (client_id, package_id, total_lessons, remaining_lessons, payment_status, amount_cents, is_active, metadata)
      VALUES (m.client_id, 'group_8', COALESCE(v_count, 8), COALESCE(v_count, 8), 'unpaid', COALESCE(v_price, 28000), TRUE,
              jsonb_build_object('crew_id', p_crew, 'swimmer_id', m.swimmer_id))
      RETURNING id INTO v_credit;
    END IF;
    UPDATE public.group_crew_members SET credit_id = v_credit WHERE id = m.id;
    v_credit := NULL;
  END LOOP;
END; $$;

CREATE OR REPLACE FUNCTION public.crew_add_swimmer(p_code TEXT, p_swimmer UUID) RETURNS UUID
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE c public.group_crews%ROWTYPE; v_n INT; v_band TEXT; v_other TEXT; sw public.swimmers%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Sign in first'; END IF;
  SELECT * INTO c FROM public.group_crews WHERE invite_code = upper(trim(p_code)) AND is_active FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'That group code was not found'; END IF;
  SELECT * INTO sw FROM public.swimmers WHERE id = p_swimmer AND client_id = auth.uid() AND is_active;
  IF NOT FOUND THEN RAISE EXCEPTION 'Please choose your own swimmer'; END IF;
  IF NOT public.waiver_ok(p_swimmer) THEN RAISE EXCEPTION 'Please sign the liability waiver for % first', sw.nickname; END IF;
  IF EXISTS (SELECT 1 FROM public.group_crew_members WHERE swimmer_id = p_swimmer) THEN RAISE EXCEPTION '% is already in a group. Leave it first to join another.', sw.nickname; END IF;

  SELECT COUNT(*) INTO v_n FROM public.group_crew_members WHERE crew_id = c.id;
  IF v_n >= 4 THEN RAISE EXCEPTION 'This group already has 4 kids'; END IF;

  v_band := public.swimmer_band(p_swimmer, NULL);
  SELECT public.swimmer_band(m.swimmer_id, NULL) INTO v_other FROM public.group_crew_members m WHERE m.crew_id = c.id ORDER BY m.created_at LIMIT 1;
  IF v_other IS NOT NULL AND v_other <> v_band THEN
    RAISE EXCEPTION 'This group is for % and % is in %. Kids are grouped by age and skill so everyone gets the right lesson.', public.band_label(v_other), sw.nickname, public.band_label(v_band);
  END IF;

  INSERT INTO public.group_crew_members (crew_id, client_id, swimmer_id) VALUES (c.id, auth.uid(), p_swimmer);
  IF v_n + 1 = 4 THEN PERFORM public.crew_assign_credits(c.id); END IF;
  RETURN c.id;
END; $$;

-- Taking a kid out also removes the unpaid package that was made for them (a paid one is kept)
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
  IF m.credit_id IS NOT NULL THEN
    DELETE FROM public.client_credits WHERE id = m.credit_id AND public.credit_needs_payment(payment_status)
       AND metadata->>'crew_id' = m.crew_id::TEXT AND NOT EXISTS (SELECT 1 FROM public.bookings b WHERE b.credit_id = client_credits.id);
  END IF;
END; $$;

CREATE OR REPLACE FUNCTION public.crew_close(p_crew UUID) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE v_credits UUID[];
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.group_crews WHERE id = p_crew AND (host_client_id = auth.uid() OR public.is_owner())) THEN RAISE EXCEPTION 'Only the host can close this group'; END IF;
  SELECT array_agg(credit_id) INTO v_credits FROM public.group_crew_members WHERE crew_id = p_crew AND credit_id IS NOT NULL;
  DELETE FROM public.group_crew_members WHERE crew_id = p_crew;
  UPDATE public.group_crews SET is_active = FALSE WHERE id = p_crew;
  DELETE FROM public.client_credits WHERE id = ANY (COALESCE(v_credits, ARRAY[]::UUID[])) AND public.credit_needs_payment(payment_status)
     AND metadata->>'crew_id' = p_crew::TEXT AND NOT EXISTS (SELECT 1 FROM public.bookings b WHERE b.credit_id = client_credits.id);
END; $$;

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
                  'paid', cc.id IS NOT NULL AND NOT public.credit_needs_payment(cc.payment_status),
                  'credit_id', CASE WHEN m.client_id = auth.uid() THEN m.credit_id ELSE NULL END,
                  'amount_cents', CASE WHEN m.client_id = auth.uid() THEN cc.amount_cents ELSE NULL END,
                  'lessons_left', cc.remaining_lessons) ORDER BY m.created_at)
                FROM public.group_crew_members m
                JOIN public.swimmers s ON s.id = m.swimmer_id
                LEFT JOIN public.client_credits cc ON cc.id = m.credit_id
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

GRANT EXECUTE ON FUNCTION public.crew_add_swimmer(TEXT, UUID), public.crew_remove_member(UUID), public.crew_close(UUID), public.my_crews() TO authenticated;
