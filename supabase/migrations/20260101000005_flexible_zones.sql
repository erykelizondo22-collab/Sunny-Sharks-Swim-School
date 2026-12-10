-- =============================================================================
-- Flexible service zones: the owner can add and delete zones.
-- Zone ids were a fixed Postgres ENUM; they become plain text (a short slug like
-- 'coral_springs'). Existing ids, bookings and addresses are kept as they are.
-- Safe to re-run.
-- =============================================================================

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM information_schema.columns
              WHERE table_schema = 'public' AND table_name = 'zones' AND column_name = 'id' AND udt_name = 'zone_id') THEN

    -- Things that depend on the enum columns have to be removed first, then put back.
    DROP POLICY IF EXISTS "instructor_own_zones" ON public.zones;
    ALTER TABLE public.client_addresses DROP CONSTRAINT IF EXISTS client_addresses_zone_id_fkey;
    ALTER TABLE public.bookings DROP CONSTRAINT IF EXISTS bookings_zone_id_fkey;

    ALTER TABLE public.instructor_profiles ALTER COLUMN service_zones DROP DEFAULT;
    ALTER TABLE public.instructor_profiles ALTER COLUMN service_zones TYPE TEXT[] USING service_zones::TEXT[];
    ALTER TABLE public.instructor_profiles ALTER COLUMN service_zones SET DEFAULT '{}';

    ALTER TABLE public.zones ALTER COLUMN id TYPE TEXT USING id::TEXT;
    ALTER TABLE public.client_addresses ALTER COLUMN zone_id TYPE TEXT USING zone_id::TEXT;
    ALTER TABLE public.bookings ALTER COLUMN zone_id TYPE TEXT USING zone_id::TEXT;

    ALTER TABLE public.client_addresses ADD CONSTRAINT client_addresses_zone_id_fkey
      FOREIGN KEY (zone_id) REFERENCES public.zones(id) ON UPDATE CASCADE;
    ALTER TABLE public.bookings ADD CONSTRAINT bookings_zone_id_fkey
      FOREIGN KEY (zone_id) REFERENCES public.zones(id) ON UPDATE CASCADE;
  END IF;
END $$;

-- Ids are short lowercase slugs
ALTER TABLE public.zones DROP CONSTRAINT IF EXISTS zones_id_format;
ALTER TABLE public.zones ADD CONSTRAINT zones_id_format CHECK (id ~ '^[a-z0-9_]{2,40}$');

-- Instructors can read the zones they serve (even ones switched off)
DROP POLICY IF EXISTS "instructor_own_zones" ON public.zones;
CREATE POLICY "instructor_own_zones" ON public.zones FOR SELECT USING (
    EXISTS (SELECT 1 FROM public.instructor_profiles ip
            WHERE ip.id = auth.uid() AND zones.id = ANY(ip.service_zones))
);

-- An instructor's service_zones array cannot hold a FOREIGN KEY, so check it with a trigger.
CREATE OR REPLACE FUNCTION public.guard_service_zones() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_bad TEXT;
BEGIN
  SELECT z INTO v_bad FROM unnest(COALESCE(NEW.service_zones, '{}'::TEXT[])) AS z
   WHERE NOT EXISTS (SELECT 1 FROM public.zones WHERE zones.id = z) LIMIT 1;
  IF v_bad IS NOT NULL THEN RAISE EXCEPTION 'Unknown service zone: %', v_bad; END IF;
  RETURN NEW;
END; $$;
DROP TRIGGER IF EXISTS guard_service_zones ON public.instructor_profiles;
CREATE TRIGGER guard_service_zones BEFORE INSERT OR UPDATE OF service_zones ON public.instructor_profiles
  FOR EACH ROW EXECUTE FUNCTION public.guard_service_zones();

-- Delete a zone safely. Zones that already have addresses or bookings can't be deleted
-- (that would orphan real customer data); switch them off instead.
CREATE OR REPLACE FUNCTION public.owner_delete_zone(p_zone TEXT) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_addr INT; v_book INT;
BEGIN
  IF auth.uid() IS NOT NULL AND NOT public.is_owner() THEN RAISE EXCEPTION 'Only the owner can delete zones'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.zones WHERE id = p_zone) THEN RAISE EXCEPTION 'Zone not found'; END IF;

  SELECT COUNT(*) INTO v_addr FROM public.client_addresses WHERE zone_id = p_zone;
  SELECT COUNT(*) INTO v_book FROM public.bookings WHERE zone_id = p_zone;
  IF v_addr > 0 OR v_book > 0 THEN
    RAISE EXCEPTION 'This zone is in use by % address(es) and % booking(s). Turn it off instead of deleting it.', v_addr, v_book;
  END IF;

  UPDATE public.instructor_profiles SET service_zones = array_remove(service_zones, p_zone) WHERE p_zone = ANY(service_zones);
  UPDATE public.zones SET drive_time_minutes_to = drive_time_minutes_to - p_zone WHERE drive_time_minutes_to ? p_zone;
  DELETE FROM public.zones WHERE id = p_zone;
END; $$;

REVOKE ALL ON FUNCTION public.owner_delete_zone(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.owner_delete_zone(TEXT) TO authenticated, service_role;
