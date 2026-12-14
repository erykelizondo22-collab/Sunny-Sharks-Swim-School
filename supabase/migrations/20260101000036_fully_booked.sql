-- "Fully booked": an instructor who takes no new lessons. Shown on the public page; nobody can assign them a lesson.
ALTER TABLE public.instructor_profiles ADD COLUMN IF NOT EXISTS taking_lessons BOOLEAN NOT NULL DEFAULT TRUE;

CREATE OR REPLACE FUNCTION public.guard_public_profile_fields() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NOT NULL AND NOT public.is_owner() THEN
    NEW.site_order := OLD.site_order;
    NEW.taking_lessons := OLD.taking_lessons;
    IF OLD.show_on_site THEN
      NEW.bio := OLD.bio;
      NEW.specialties := OLD.specialties;
    END IF;
  END IF;
  RETURN NEW;
END; $$;

-- No lesson can be assigned to someone who is fully booked
CREATE OR REPLACE FUNCTION public.block_fully_booked_assignment() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NEW.instructor_id IS NOT NULL AND NEW.status IN ('pending', 'confirmed')
     AND EXISTS (SELECT 1 FROM public.instructor_profiles WHERE id = NEW.instructor_id AND taking_lessons IS FALSE) THEN
    RAISE EXCEPTION 'That instructor is fully booked and is not taking new lessons';
  END IF;
  RETURN NEW;
END; $$;
REVOKE ALL ON FUNCTION public.block_fully_booked_assignment() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS block_fully_booked_assignment ON public.bookings;
CREATE TRIGGER block_fully_booked_assignment BEFORE INSERT OR UPDATE OF instructor_id ON public.bookings
  FOR EACH ROW EXECUTE FUNCTION public.block_fully_booked_assignment();

DROP FUNCTION IF EXISTS public.get_public_instructors();
CREATE FUNCTION public.get_public_instructors()
RETURNS TABLE (id uuid, full_name text, public_title text, bio text, specialties text[], photo_path text, fully_booked boolean)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT ip.id, p.full_name, ip.public_title, ip.bio, ip.specialties, ip.photo_path, NOT ip.taking_lessons
  FROM public.instructor_profiles ip JOIN public.profiles p ON p.id = ip.id
  WHERE ip.is_active = TRUE AND ip.show_on_site = TRUE
  ORDER BY ip.site_order, p.full_name
$$;
REVOKE ALL ON FUNCTION public.get_public_instructors() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_public_instructors() TO anon, authenticated, service_role;

-- The owner does not take lessons (and is not on payroll)
UPDATE public.instructor_profiles SET taking_lessons = FALSE WHERE id IN (SELECT id FROM public.profiles WHERE role = 'owner');
