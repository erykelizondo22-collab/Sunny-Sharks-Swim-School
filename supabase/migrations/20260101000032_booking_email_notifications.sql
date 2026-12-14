-- Email the owner when a family books lessons: DB trigger -> pg_net -> notify-new-booking edge function.
CREATE EXTENSION IF NOT EXISTS pg_net WITH SCHEMA extensions;

ALTER TABLE public.bookings ADD COLUMN IF NOT EXISTS owner_notified_at TIMESTAMPTZ;
-- Everything that exists now has already been seen
UPDATE public.bookings SET owner_notified_at = NOW() WHERE owner_notified_at IS NULL;

-- Lessons the owner (or the system) enters are not "new bookings" to announce
CREATE OR REPLACE FUNCTION public.mark_quiet_booking() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NULL OR public.is_owner() THEN NEW.owner_notified_at := NOW(); END IF;
  RETURN NEW;
END; $$;
REVOKE ALL ON FUNCTION public.mark_quiet_booking() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS zz_mark_quiet_booking ON public.bookings;
CREATE TRIGGER zz_mark_quiet_booking BEFORE INSERT ON public.bookings FOR EACH ROW EXECUTE FUNCTION public.mark_quiet_booking();

CREATE OR REPLACE FUNCTION public.notify_owner_new_booking() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, extensions AS $$
BEGIN
  IF NEW.owner_notified_at IS NULL THEN
    BEGIN
      PERFORM net.http_post(
        url := 'https://abychisxbaxclpwdtwsg.supabase.co/functions/v1/notify-new-booking',
        headers := '{"Content-Type": "application/json"}'::jsonb,
        body := jsonb_build_object('booking_id', NEW.id),
        timeout_milliseconds := 5000
      );
    EXCEPTION WHEN OTHERS THEN
      NULL;   -- never block a booking because the email could not be queued
    END;
  END IF;
  RETURN NULL;
END; $$;
REVOKE ALL ON FUNCTION public.notify_owner_new_booking() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS notify_owner_new_booking ON public.bookings;
CREATE TRIGGER notify_owner_new_booking AFTER INSERT ON public.bookings FOR EACH ROW EXECUTE FUNCTION public.notify_owner_new_booking();
