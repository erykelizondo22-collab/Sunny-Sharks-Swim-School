-- =============================================================================
-- Owner-editable site content
--   * site_config key 'content' (banner, home/about copy, promos, testimonials, FAQ, footer)
--     needs no schema change: site_config is already publicly readable / owner-writable.
--   * Instructors can be shown on the public site through a SAFE view that exposes
--     only name, title, bio, specialties and photo (never pay rates or contact info).
-- Safe to re-run.
-- =============================================================================

ALTER TABLE public.instructor_profiles ADD COLUMN IF NOT EXISTS show_on_site BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE public.instructor_profiles ADD COLUMN IF NOT EXISTS public_title TEXT;
ALTER TABLE public.instructor_profiles ADD COLUMN IF NOT EXISTS photo_path TEXT;

-- Instructors may edit their own bio/specialties, but only the owner decides who is
-- listed publicly and with what title/photo.
CREATE OR REPLACE FUNCTION public.guard_instructor_profile_update() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NOT NULL AND NOT public.is_owner() THEN
    NEW.hourly_rate_cents := OLD.hourly_rate_cents;
    NEW.mileage_rate_cents_per_mile := OLD.mileage_rate_cents_per_mile;
    NEW.service_zones := OLD.service_zones;
    NEW.max_daily_lessons := OLD.max_daily_lessons;
    NEW.buffer_minutes := OLD.buffer_minutes;
    NEW.is_active := OLD.is_active;
    NEW.hire_date := OLD.hire_date;
    NEW.show_on_site := OLD.show_on_site;
    NEW.public_title := OLD.public_title;
    NEW.photo_path := OLD.photo_path;
  END IF;
  RETURN NEW;
END; $$;

-- Public, read-only listing (the view runs with its owner's rights, so anonymous
-- visitors can read these few columns without any access to instructor_profiles).
CREATE OR REPLACE VIEW public.public_instructors AS
SELECT ip.id, p.full_name, ip.public_title, ip.bio, ip.specialties, ip.photo_path
FROM public.instructor_profiles ip
JOIN public.profiles p ON p.id = ip.id
WHERE ip.is_active = TRUE AND ip.show_on_site = TRUE;

GRANT SELECT ON public.public_instructors TO anon, authenticated, service_role;
