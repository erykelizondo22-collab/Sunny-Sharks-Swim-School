-- =============================================================================
-- Pay now by card + live page updates
--   * When a family pays a package the owner added (Pay now), the Stripe webhook UPDATES that package to paid
--     instead of creating a new one. The referral reward used to fire only on INSERT, so it also fires on that update.
--   * Realtime: open client / owner / instructor pages refresh by themselves when data changes.
--     Realtime only sends a change to people who are allowed to read that row (row level security still applies).
-- =============================================================================
DROP TRIGGER IF EXISTS reward_referral_on_card_payment ON public.client_credits;
CREATE TRIGGER reward_referral_on_card_payment
  AFTER UPDATE OF stripe_checkout_session_id, stripe_payment_intent_id ON public.client_credits
  FOR EACH ROW
  WHEN (OLD.stripe_checkout_session_id IS NULL AND OLD.stripe_payment_intent_id IS NULL
        AND (NEW.stripe_checkout_session_id IS NOT NULL OR NEW.stripe_payment_intent_id IS NOT NULL))
  EXECUTE FUNCTION public.reward_referral_on_purchase();

DO $$
DECLARE t TEXT;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    CREATE PUBLICATION supabase_realtime;
  END IF;
  FOREACH t IN ARRAY ARRAY[
    'bookings','client_credits','swimmers','client_addresses','profiles','seats','seat_hours','seat_zones',
    'app_settings','packages','waitlist','referrals','lesson_groups','lesson_group_members','waiver_signatures',
    'waiver_versions','instructor_availability','instructor_availability_dates','instructor_availability_months',
    'instructor_profiles','lesson_logs','photo_reviews','zones','payroll_payments','payroll_adjustments',
    'cancellation_fees','crm_contacts','crm_activities'
  ] LOOP
    IF EXISTS (SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace WHERE n.nspname = 'public' AND c.relname = t)
       AND NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = t) THEN
      EXECUTE format('ALTER PUBLICATION supabase_realtime ADD TABLE public.%I', t);
    END IF;
  END LOOP;
END $$;
