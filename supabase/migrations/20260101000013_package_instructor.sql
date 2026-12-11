-- =============================================================================
-- Keep each package with one instructor.
-- The first time any lesson of a package is given to an instructor, the package remembers them.
-- The planner then prefers (or, if you choose, insists on) that instructor for the rest of the package.
-- =============================================================================
-- Older databases were created without this column, but the updated_at trigger (and decrement_credit) need it.
ALTER TABLE public.client_credits ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ DEFAULT NOW();
ALTER TABLE public.client_credits ADD COLUMN IF NOT EXISTS instructor_id UUID REFERENCES public.instructor_profiles(id) ON DELETE SET NULL;
CREATE INDEX IF NOT EXISTS idx_client_credits_instructor_id ON public.client_credits (instructor_id);

CREATE OR REPLACE FUNCTION public.bookings_set_credit_instructor() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  UPDATE public.client_credits SET instructor_id = NEW.instructor_id
   WHERE id = NEW.credit_id AND instructor_id IS NULL;
  RETURN NEW;
END; $$;
DROP TRIGGER IF EXISTS bookings_set_credit_instructor ON public.bookings;
CREATE TRIGGER bookings_set_credit_instructor AFTER INSERT OR UPDATE OF instructor_id ON public.bookings
  FOR EACH ROW WHEN (NEW.instructor_id IS NOT NULL AND NEW.credit_id IS NOT NULL)
  EXECUTE FUNCTION public.bookings_set_credit_instructor();
REVOKE ALL ON FUNCTION public.bookings_set_credit_instructor() FROM PUBLIC, anon, authenticated;

-- Packages that already have lessons assigned
UPDATE public.client_credits c SET instructor_id = x.instructor_id
  FROM (SELECT DISTINCT ON (credit_id) credit_id, instructor_id FROM public.bookings
         WHERE instructor_id IS NOT NULL AND credit_id IS NOT NULL AND status IN ('pending','confirmed','completed')
         ORDER BY credit_id, scheduled_start) x
 WHERE c.id = x.credit_id AND c.instructor_id IS NULL;

-- Owner can move a package to a different instructor (or release it with NULL)
CREATE OR REPLACE FUNCTION public.set_credit_instructor(p_credit UUID, p_instructor UUID) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT public.is_owner() THEN RAISE EXCEPTION 'Not authorized'; END IF;
  IF p_instructor IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.instructor_profiles WHERE id = p_instructor) THEN RAISE EXCEPTION 'Instructor not found'; END IF;
  UPDATE public.client_credits SET instructor_id = p_instructor WHERE id = p_credit;
  IF NOT FOUND THEN RAISE EXCEPTION 'Package not found'; END IF;
END; $$;
REVOKE ALL ON FUNCTION public.set_credit_instructor(UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_credit_instructor(UUID, UUID) TO authenticated, service_role;
