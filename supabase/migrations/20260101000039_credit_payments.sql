-- =============================================================================
-- 39. Paid / not paid on every lesson credit (so cash and Zelle sales can be tracked)
--   * client_credits.payment_status: 'paid' | 'unpaid' | 'free'. Card purchases (Stripe) are 'paid' automatically,
--     referral rewards and owner-given lessons are 'free', packages the owner adds are 'unpaid' until marked paid.
--   * payment_method: card | cash | zelle | other | referral | gift. paid_at, amount_cents, payment_note.
--   * Unpaid does NOT stop a family from using their lessons. It only shows you who still owes you.
--   * 'gift_lessons' is a hidden $0 package used to label free lessons, so revenue and margin count them as $0.
--   * owner_mark_credit_paid / owner_mark_credit_unpaid: the owner records or undoes a cash / Zelle / other payment.
-- =============================================================================
INSERT INTO public.packages (id, name, lesson_count, price_cents, description, is_active, display_order)
VALUES ('gift_lessons', 'Free lessons', 1, 0, 'Complimentary lessons given by the owner', FALSE, 98)
ON CONFLICT (id) DO NOTHING;

ALTER TABLE public.client_credits
  ADD COLUMN IF NOT EXISTS payment_status TEXT,
  ADD COLUMN IF NOT EXISTS payment_method TEXT,
  ADD COLUMN IF NOT EXISTS paid_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS amount_cents INT,
  ADD COLUMN IF NOT EXISTS payment_note TEXT;

UPDATE public.client_credits c SET
  payment_status = CASE WHEN c.stripe_checkout_session_id IS NOT NULL OR c.stripe_payment_intent_id IS NOT NULL THEN 'paid' ELSE 'free' END,
  payment_method = CASE WHEN c.stripe_checkout_session_id IS NOT NULL OR c.stripe_payment_intent_id IS NOT NULL THEN 'card'
                        WHEN c.package_id = 'referral_1' THEN 'referral' ELSE 'gift' END,
  paid_at        = CASE WHEN c.stripe_checkout_session_id IS NOT NULL OR c.stripe_payment_intent_id IS NOT NULL THEN c.purchased_at END,
  amount_cents   = CASE WHEN c.stripe_checkout_session_id IS NOT NULL OR c.stripe_payment_intent_id IS NOT NULL
                        THEN (SELECT p.price_cents FROM public.packages p WHERE p.id = c.package_id) ELSE 0 END
WHERE c.payment_status IS NULL;

ALTER TABLE public.client_credits ALTER COLUMN payment_status SET NOT NULL;
ALTER TABLE public.client_credits DROP CONSTRAINT IF EXISTS client_credits_payment_status_check;
ALTER TABLE public.client_credits ADD CONSTRAINT client_credits_payment_status_check CHECK (payment_status IN ('paid', 'unpaid', 'free'));
ALTER TABLE public.client_credits DROP CONSTRAINT IF EXISTS client_credits_payment_method_check;
ALTER TABLE public.client_credits ADD CONSTRAINT client_credits_payment_method_check
  CHECK (payment_method IS NULL OR payment_method IN ('card', 'cash', 'zelle', 'other', 'referral', 'gift'));

-- Rows inserted without a status (the Stripe webhook, the referral reward, an old browser tab) still get a sensible one
CREATE OR REPLACE FUNCTION public.credit_payment_defaults() RETURNS TRIGGER
LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.payment_status IS NULL THEN
    IF NEW.stripe_checkout_session_id IS NOT NULL OR NEW.stripe_payment_intent_id IS NOT NULL THEN
      NEW.payment_status := 'paid'; NEW.payment_method := 'card'; NEW.paid_at := COALESCE(NEW.paid_at, NOW());
    ELSIF NEW.package_id IN ('referral_1', 'gift_lessons') THEN
      NEW.payment_status := 'free'; NEW.payment_method := CASE WHEN NEW.package_id = 'referral_1' THEN 'referral' ELSE 'gift' END;
    ELSE
      NEW.payment_status := 'unpaid';
    END IF;
  END IF;
  IF NEW.amount_cents IS NULL THEN
    NEW.amount_cents := CASE WHEN NEW.payment_status = 'free' THEN 0
                             ELSE COALESCE((SELECT p.price_cents FROM public.packages p WHERE p.id = NEW.package_id), 0) END;
  END IF;
  RETURN NEW;
END; $$;
DROP TRIGGER IF EXISTS credit_payment_defaults ON public.client_credits;
CREATE TRIGGER credit_payment_defaults BEFORE INSERT ON public.client_credits
  FOR EACH ROW EXECUTE FUNCTION public.credit_payment_defaults();

CREATE INDEX IF NOT EXISTS idx_client_credits_unpaid ON public.client_credits (client_id) WHERE payment_status = 'unpaid';

CREATE OR REPLACE FUNCTION public.owner_mark_credit_paid(
  p_credit UUID, p_method TEXT, p_amount_cents INT DEFAULT NULL, p_note TEXT DEFAULT NULL
) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT public.is_owner() THEN RAISE EXCEPTION 'Owner only'; END IF;
  IF p_method NOT IN ('cash', 'zelle', 'other') THEN RAISE EXCEPTION 'Choose cash, Zelle or other'; END IF;
  IF p_amount_cents IS NOT NULL AND p_amount_cents < 0 THEN RAISE EXCEPTION 'The amount cannot be negative'; END IF;
  UPDATE public.client_credits
     SET payment_status = 'paid', payment_method = p_method, paid_at = NOW(),
         amount_cents = COALESCE(p_amount_cents, amount_cents), payment_note = NULLIF(btrim(COALESCE(p_note, '')), '')
   WHERE id = p_credit AND payment_status = 'unpaid';
  IF NOT FOUND THEN RAISE EXCEPTION 'That package is not waiting for payment'; END IF;
END; $$;
REVOKE ALL ON FUNCTION public.owner_mark_credit_paid(UUID, TEXT, INT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.owner_mark_credit_paid(UUID, TEXT, INT, TEXT) TO authenticated;

-- Undo a click on the wrong button. Card payments (Stripe) can never be undone here.
CREATE OR REPLACE FUNCTION public.owner_mark_credit_unpaid(p_credit UUID) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT public.is_owner() THEN RAISE EXCEPTION 'Owner only'; END IF;
  UPDATE public.client_credits
     SET payment_status = 'unpaid', payment_method = NULL, paid_at = NULL
   WHERE id = p_credit AND payment_status = 'paid' AND payment_method IN ('cash', 'zelle', 'other');
  IF NOT FOUND THEN RAISE EXCEPTION 'Only a cash, Zelle or other payment you recorded can be undone'; END IF;
END; $$;
REVOKE ALL ON FUNCTION public.owner_mark_credit_unpaid(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.owner_mark_credit_unpaid(UUID) TO authenticated;

-- Pin the trigger function's search_path (Supabase security advisor)
ALTER FUNCTION public.credit_payment_defaults() SET search_path = public;
