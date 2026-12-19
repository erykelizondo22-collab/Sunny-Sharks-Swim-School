-- A family can change the package on an UNPAID package the owner added (e.g. 1 lesson -> 8 lessons) before paying.
-- Only their own unpaid, active package; only to a normal paid package; never below lessons already used or booked.
CREATE OR REPLACE FUNCTION public.client_switch_unpaid_package(p_credit UUID, p_package TEXT) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE c public.client_credits%ROWTYPE; p public.packages%ROWTYPE; v_used INT; v_held INT;
BEGIN
  SELECT * INTO c FROM public.client_credits WHERE id = p_credit FOR UPDATE;
  IF NOT FOUND OR c.client_id IS DISTINCT FROM auth.uid() THEN RAISE EXCEPTION 'Package not found'; END IF;
  IF c.payment_status <> 'unpaid' OR c.is_active IS FALSE THEN RAISE EXCEPTION 'This package is no longer waiting for payment'; END IF;
  SELECT * INTO p FROM public.packages WHERE id = p_package AND is_active;
  IF NOT FOUND OR COALESCE(p.lesson_count, 0) <= 0 OR p.price_cents <= 0 OR p.id IN ('group_8', 'gift_lessons', 'referral_1') THEN
    RAISE EXCEPTION 'That package is not available';
  END IF;
  v_used := c.total_lessons - c.remaining_lessons;
  SELECT count(*) INTO v_held FROM public.bookings b
   WHERE b.credit_id = c.id AND b.status IN ('pending', 'confirmed') AND b.scheduled_end >= NOW();
  IF p.lesson_count < v_used + v_held THEN
    RAISE EXCEPTION 'You already have % lessons booked on this package, so choose a package with at least that many lessons', v_used + v_held;
  END IF;
  UPDATE public.client_credits
     SET package_id = p.id, total_lessons = p.lesson_count, remaining_lessons = p.lesson_count - v_used,
         amount_cents = p.price_cents,
         metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('switched_by_client', c.package_id)
   WHERE id = c.id;
END; $$;
REVOKE ALL ON FUNCTION public.client_switch_unpaid_package(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.client_switch_unpaid_package(UUID, TEXT) TO authenticated;
