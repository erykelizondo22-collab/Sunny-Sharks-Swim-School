-- =============================================================================
-- 29. Referrals: "refer a family, get a free lesson"
--   * Every client has a short referral code (created the first time they open the Refer page).
--   * A new family enters the code (or uses the ?ref= link) when they sign up -> a 'pending' referral is recorded.
--   * When that family's first PAID purchase arrives (a client_credits row with a Stripe session / payment intent,
--     which only the Stripe webhook creates), the referrer is automatically given a free lesson credit
--     and the referral becomes 'rewarded'. Owner-made comp credits never trigger a reward.
--   * Reward size is app_settings 'referral_reward_lessons' (default 1; 0 turns the program off).
--   * The owner can see every referral and void a pending one. A bug in this code can never block a signup
--     or a payment: both triggers swallow their own errors.
-- =============================================================================

-- 1. A hidden, zero-price package used only to label referral credits
INSERT INTO public.packages (id, name, lesson_count, price_cents, description, is_active, display_order)
VALUES ('referral_1', 'Free referral lesson', 1, 0, 'Free lesson earned by referring a family', FALSE, 99)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.app_settings (key, value) VALUES ('referral_reward_lessons', '1'::jsonb)
ON CONFLICT (key) DO NOTHING;

-- 2. Tables
CREATE TABLE IF NOT EXISTS public.referral_codes (
  client_id  UUID PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE,
  code       TEXT NOT NULL UNIQUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.referrals (
  id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  referrer_id      UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  referred_id      UUID NOT NULL UNIQUE REFERENCES public.profiles(id) ON DELETE CASCADE,
  code             TEXT NOT NULL,
  status           TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'rewarded', 'void')),
  reward_credit_id UUID REFERENCES public.client_credits(id) ON DELETE SET NULL,
  created_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  rewarded_at      TIMESTAMPTZ,
  CHECK (referrer_id <> referred_id)
);
CREATE INDEX IF NOT EXISTS idx_referrals_referrer ON public.referrals (referrer_id);

ALTER TABLE public.referral_codes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.referrals ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "referral_codes_select_own" ON public.referral_codes;
CREATE POLICY "referral_codes_select_own" ON public.referral_codes FOR SELECT USING (client_id = auth.uid());
DROP POLICY IF EXISTS "owner_all_referral_codes" ON public.referral_codes;
CREATE POLICY "owner_all_referral_codes" ON public.referral_codes FOR ALL USING (public.is_owner()) WITH CHECK (public.is_owner());

DROP POLICY IF EXISTS "referrals_select_own" ON public.referrals;
CREATE POLICY "referrals_select_own" ON public.referrals FOR SELECT USING (referrer_id = auth.uid());
DROP POLICY IF EXISTS "owner_all_referrals" ON public.referrals;
CREATE POLICY "owner_all_referrals" ON public.referrals FOR ALL USING (public.is_owner()) WITH CHECK (public.is_owner());

REVOKE ALL ON public.referral_codes, public.referrals FROM PUBLIC, anon;
REVOKE INSERT, UPDATE, DELETE ON public.referral_codes, public.referrals FROM authenticated;
GRANT SELECT ON public.referral_codes, public.referrals TO authenticated;

-- 3. Reward size (0 = program off)
CREATE OR REPLACE FUNCTION public.referral_reward_lessons() RETURNS INT
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE v_n INT;
BEGIN
  SELECT CASE WHEN jsonb_typeof(value) = 'number' AND (value)::TEXT ~ '^[0-9]+$' THEN (value)::TEXT::INT END
    INTO v_n FROM public.app_settings WHERE key = 'referral_reward_lessons';
  IF v_n IS NULL THEN RETURN 1; END IF;
  RETURN LEAST(10, GREATEST(0, v_n));
END; $$;
REVOKE ALL ON FUNCTION public.referral_reward_lessons() FROM PUBLIC, anon, authenticated;

-- 4. The client's own code + counts (creates the code on first use)
CREATE OR REPLACE FUNCTION public.get_my_referral() RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_uid UUID := auth.uid();
  v_code TEXT;
  v_try INT := 0;
  v_alphabet CONSTANT TEXT := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Please sign in first'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.profiles WHERE id = v_uid AND role = 'client') THEN
    RAISE EXCEPTION 'Referral codes are for client accounts';
  END IF;

  SELECT rc.code INTO v_code FROM public.referral_codes rc WHERE rc.client_id = v_uid;
  IF v_code IS NULL THEN
    LOOP
      v_try := v_try + 1;
      v_code := '';
      FOR i IN 1..7 LOOP
        v_code := v_code || substr(v_alphabet, 1 + floor(random() * 32)::INT, 1);
      END LOOP;
      BEGIN
        INSERT INTO public.referral_codes (client_id, code) VALUES (v_uid, v_code);
        EXIT;
      EXCEPTION WHEN unique_violation THEN
        SELECT rc.code INTO v_code FROM public.referral_codes rc WHERE rc.client_id = v_uid;
        IF v_code IS NOT NULL THEN EXIT; END IF;
        IF v_try > 10 THEN RAISE EXCEPTION 'Could not create your referral code, please try again'; END IF;
      END;
    END LOOP;
  END IF;

  RETURN jsonb_build_object(
    'code', v_code,
    'reward_lessons', public.referral_reward_lessons(),
    'rewarded', (SELECT COUNT(*) FROM public.referrals r WHERE r.referrer_id = v_uid AND r.status = 'rewarded'),
    'pending', (SELECT COUNT(*) FROM public.referrals r WHERE r.referrer_id = v_uid AND r.status = 'pending')
  );
END; $$;
REVOKE ALL ON FUNCTION public.get_my_referral() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_my_referral() TO authenticated;

-- 5. Record the referral when a new account is created (reads the code the sign-up form put in user metadata)
CREATE OR REPLACE FUNCTION public.record_signup_referral() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_code TEXT; v_ref UUID;
BEGIN
  BEGIN
    IF NEW.role <> 'client' THEN RETURN NEW; END IF;
    SELECT upper(regexp_replace(COALESCE(u.raw_user_meta_data ->> 'referral_code', ''), '[^A-Za-z0-9]', '', 'g'))
      INTO v_code FROM auth.users u WHERE u.id = NEW.id;
    IF v_code IS NULL OR v_code = '' THEN RETURN NEW; END IF;

    SELECT rc.client_id INTO v_ref
      FROM public.referral_codes rc JOIN public.profiles p ON p.id = rc.client_id
     WHERE rc.code = v_code AND p.role = 'client';
    IF v_ref IS NULL OR v_ref = NEW.id THEN RETURN NEW; END IF;

    INSERT INTO public.referrals (referrer_id, referred_id, code)
    VALUES (v_ref, NEW.id, v_code)
    ON CONFLICT (referred_id) DO NOTHING;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'record_signup_referral failed: %', SQLERRM;
  END;
  RETURN NEW;
END; $$;
REVOKE ALL ON FUNCTION public.record_signup_referral() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS record_signup_referral ON public.profiles;
CREATE TRIGGER record_signup_referral AFTER INSERT ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.record_signup_referral();

-- 6. Reward the referrer on the referred family's first PAID purchase
CREATE OR REPLACE FUNCTION public.reward_referral_on_purchase() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_ref public.referrals%ROWTYPE; v_n INT; v_credit UUID;
BEGIN
  BEGIN
    IF NEW.stripe_checkout_session_id IS NULL AND NEW.stripe_payment_intent_id IS NULL THEN RETURN NEW; END IF;
    IF NEW.package_id = 'referral_1' OR NEW.total_lessons <= 0 THEN RETURN NEW; END IF;
    v_n := public.referral_reward_lessons();
    IF v_n <= 0 THEN RETURN NEW; END IF;

    SELECT * INTO v_ref FROM public.referrals r WHERE r.referred_id = NEW.client_id AND r.status = 'pending' FOR UPDATE;
    IF NOT FOUND THEN RETURN NEW; END IF;

    INSERT INTO public.client_credits (client_id, package_id, total_lessons, remaining_lessons, metadata)
    VALUES (v_ref.referrer_id, 'referral_1', v_n, v_n,
            jsonb_build_object('source', 'referral', 'referral_id', v_ref.id, 'referred_client_id', NEW.client_id))
    RETURNING id INTO v_credit;

    UPDATE public.referrals SET status = 'rewarded', rewarded_at = NOW(), reward_credit_id = v_credit WHERE id = v_ref.id;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'reward_referral_on_purchase failed: %', SQLERRM;
  END;
  RETURN NEW;
END; $$;
REVOKE ALL ON FUNCTION public.reward_referral_on_purchase() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS reward_referral_on_purchase ON public.client_credits;
CREATE TRIGGER reward_referral_on_purchase AFTER INSERT ON public.client_credits
  FOR EACH ROW EXECUTE FUNCTION public.reward_referral_on_purchase();

-- 7. Owner: cancel a referral that has not been rewarded yet (e.g. someone referring their own household)
CREATE OR REPLACE FUNCTION public.owner_void_referral(p_id UUID) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT public.is_owner() THEN RAISE EXCEPTION 'Owner only'; END IF;
  UPDATE public.referrals SET status = 'void' WHERE id = p_id AND status = 'pending';
  IF NOT FOUND THEN RAISE EXCEPTION 'Only a referral that is still waiting for a first purchase can be voided'; END IF;
END; $$;
REVOKE ALL ON FUNCTION public.owner_void_referral(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.owner_void_referral(UUID) TO authenticated;
