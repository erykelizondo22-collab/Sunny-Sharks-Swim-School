-- =============================================================================
-- SUNNY SHARKS SWIM SCHOOL — SINGLE PASTE MIGRATION (v3, corrected)
-- Paste ENTIRE file into Supabase SQL Editor and Run.
-- Re-runnable: types, tables, triggers, policies and seeds are idempotent.
-- Seeds use DO NOTHING, so re-running will NOT overwrite owner edits.
-- =============================================================================

CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- =============================================================================
-- ENUMS
-- =============================================================================
DO $$ BEGIN CREATE TYPE public.user_role AS ENUM ('client', 'instructor', 'owner'); EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN CREATE TYPE public.booking_status AS ENUM ('pending', 'confirmed', 'completed', 'cancelled', 'weather_hold', 'no_show'); EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN CREATE TYPE public.lesson_package AS ENUM ('starter_4', 'standard_8', 'premium_12', 'custom'); EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN CREATE TYPE public.zone_id AS ENUM ('pembroke_pines', 'miramar', 'pompano_beach', 'boca_raton', 'fort_lauderdale', 'hollywood', 'davie', 'weston'); EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN CREATE TYPE public.skill_level AS ENUM ('water_acclimation', 'beginner', 'intermediate', 'advanced', 'stroke_refinement'); EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN CREATE TYPE public.credential_type AS ENUM ('cpr', 'first_aid', 'aed', 'wsi', 'lifeguard'); EXCEPTION WHEN duplicate_object THEN NULL; END $$;

-- =============================================================================
-- TABLES
-- =============================================================================

CREATE TABLE IF NOT EXISTS public.profiles (
    id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    role public.user_role NOT NULL DEFAULT 'client',
    full_name TEXT, phone TEXT, email TEXT, avatar_url TEXT,
    timezone TEXT DEFAULT 'America/New_York',
    created_at TIMESTAMPTZ DEFAULT NOW(), updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.site_config (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    key TEXT UNIQUE NOT NULL, value JSONB NOT NULL DEFAULT '{}',
    description TEXT, updated_by UUID REFERENCES public.profiles(id),
    created_at TIMESTAMPTZ DEFAULT NOW(), updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.site_media (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    slot TEXT UNIQUE NOT NULL, storage_path TEXT NOT NULL,
    alt_text TEXT, display_order INT DEFAULT 0, is_active BOOLEAN DEFAULT TRUE,
    uploaded_by UUID REFERENCES public.profiles(id),
    created_at TIMESTAMPTZ DEFAULT NOW(), updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.zones (
    id public.zone_id PRIMARY KEY, name TEXT NOT NULL, display_name TEXT NOT NULL,
    city TEXT NOT NULL, state TEXT DEFAULT 'FL', zip_codes TEXT[] NOT NULL,
    lat DECIMAL(10,8), lng DECIMAL(11,8), is_active BOOLEAN DEFAULT TRUE,
    drive_time_minutes_to JSONB DEFAULT '{}',
    created_at TIMESTAMPTZ DEFAULT NOW(), updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.packages (
    id public.lesson_package PRIMARY KEY, name TEXT NOT NULL, lesson_count INT NOT NULL,
    price_cents INT NOT NULL CHECK (price_cents >= 0), stripe_price_id TEXT, description TEXT,
    features JSONB DEFAULT '[]', is_active BOOLEAN DEFAULT TRUE,
    display_order INT DEFAULT 0,
    created_at TIMESTAMPTZ DEFAULT NOW(), updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.client_credits (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    client_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    package_id public.lesson_package NOT NULL REFERENCES public.packages(id),
    total_lessons INT NOT NULL,
    remaining_lessons INT NOT NULL CHECK (remaining_lessons >= 0),
    stripe_checkout_session_id TEXT UNIQUE, stripe_payment_intent_id TEXT,
    purchased_at TIMESTAMPTZ DEFAULT NOW(), expires_at TIMESTAMPTZ,
    is_active BOOLEAN DEFAULT TRUE, metadata JSONB DEFAULT '{}',
    updated_at TIMESTAMPTZ DEFAULT NOW()   -- was missing; trigger + decrement_credit need it
);

CREATE TABLE IF NOT EXISTS public.instructor_profiles (
    id UUID PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE,
    bio TEXT, specialties TEXT[], service_zones public.zone_id[] NOT NULL DEFAULT '{}',
    max_daily_lessons INT DEFAULT 6, buffer_minutes INT DEFAULT 15,
    hourly_rate_cents INT NOT NULL DEFAULT 3500,
    mileage_rate_cents_per_mile INT DEFAULT 65,
    is_active BOOLEAN DEFAULT TRUE, hire_date DATE DEFAULT CURRENT_DATE,
    created_at TIMESTAMPTZ DEFAULT NOW(), updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.instructor_credentials (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    instructor_id UUID NOT NULL REFERENCES public.instructor_profiles(id) ON DELETE CASCADE,
    type public.credential_type NOT NULL, issuer TEXT NOT NULL,
    certificate_number TEXT, issue_date DATE NOT NULL, expiry_date DATE NOT NULL,
    document_storage_path TEXT, verified_by UUID REFERENCES public.profiles(id),
    verified_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ DEFAULT NOW(), updated_at TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE (instructor_id, type)
);

CREATE TABLE IF NOT EXISTS public.swimmers (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    client_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    nickname TEXT NOT NULL, age_group TEXT NOT NULL, date_of_birth DATE,
    skill_level public.skill_level DEFAULT 'water_acclimation',
    comfort_notes TEXT, medical_notes TEXT, is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMPTZ DEFAULT NOW(), updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.client_addresses (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    client_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    swimmer_id UUID REFERENCES public.swimmers(id) ON DELETE SET NULL,
    label TEXT NOT NULL DEFAULT 'Home Pool', address_line1 TEXT NOT NULL,
    address_line2 TEXT, city TEXT NOT NULL, state TEXT DEFAULT 'FL',
    zip_code TEXT NOT NULL, zone_id public.zone_id NOT NULL REFERENCES public.zones(id),
    lat DECIMAL(10,8), lng DECIMAL(11,8), gate_code TEXT, parking_notes TEXT,
    pool_type TEXT DEFAULT 'residential', is_primary BOOLEAN DEFAULT FALSE,
    is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMPTZ DEFAULT NOW(), updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.bookings (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    client_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    swimmer_id UUID NOT NULL REFERENCES public.swimmers(id) ON DELETE CASCADE,
    instructor_id UUID REFERENCES public.instructor_profiles(id) ON DELETE SET NULL,
    address_id UUID NOT NULL REFERENCES public.client_addresses(id) ON DELETE RESTRICT,
    package_id public.lesson_package NOT NULL REFERENCES public.packages(id),
    credit_id UUID NOT NULL REFERENCES public.client_credits(id) ON DELETE RESTRICT,
    zone_id public.zone_id NOT NULL REFERENCES public.zones(id),
    status public.booking_status DEFAULT 'pending',
    scheduled_start TIMESTAMPTZ NOT NULL, scheduled_end TIMESTAMPTZ NOT NULL,
    actual_start TIMESTAMPTZ, actual_end TIMESTAMPTZ,
    reschedule_count INT DEFAULT 0, last_rescheduled_at TIMESTAMPTZ,
    cancellation_reason TEXT, cancelled_by UUID REFERENCES public.profiles(id),
    cancelled_at TIMESTAMPTZ, weather_hold_reason TEXT, notes TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW(), updated_at TIMESTAMPTZ DEFAULT NOW(),
    CHECK (scheduled_end > scheduled_start)
);

CREATE TABLE IF NOT EXISTS public.lesson_logs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    booking_id UUID NOT NULL REFERENCES public.bookings(id) ON DELETE CASCADE,
    instructor_id UUID NOT NULL REFERENCES public.instructor_profiles(id) ON DELETE CASCADE,
    client_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    swimmer_id UUID NOT NULL REFERENCES public.swimmers(id) ON DELETE CASCADE,
    status public.booking_status NOT NULL, started_at TIMESTAMPTZ, ended_at TIMESTAMPTZ,
    duration_minutes INT, skills_covered TEXT[], progress_notes TEXT,
    next_focus TEXT, instructor_pay_cents INT, mileage_miles DECIMAL(6,2),
    mileage_pay_cents INT, weather_flag BOOLEAN DEFAULT FALSE,
    safety_incident BOOLEAN DEFAULT FALSE, incident_notes TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW(), updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- =============================================================================
-- INDEXES
-- =============================================================================
CREATE INDEX IF NOT EXISTS idx_profiles_role ON public.profiles(role);
CREATE INDEX IF NOT EXISTS idx_client_credits_client ON public.client_credits(client_id);
CREATE INDEX IF NOT EXISTS idx_client_credits_active ON public.client_credits(client_id, is_active) WHERE is_active = TRUE;
CREATE INDEX IF NOT EXISTS idx_bookings_client ON public.bookings(client_id);
CREATE INDEX IF NOT EXISTS idx_bookings_instructor ON public.bookings(instructor_id);
CREATE INDEX IF NOT EXISTS idx_bookings_swimmer ON public.bookings(swimmer_id);
CREATE INDEX IF NOT EXISTS idx_bookings_address ON public.bookings(address_id);
CREATE INDEX IF NOT EXISTS idx_bookings_credit ON public.bookings(credit_id);
CREATE INDEX IF NOT EXISTS idx_bookings_status ON public.bookings(status);
CREATE INDEX IF NOT EXISTS idx_bookings_scheduled ON public.bookings(scheduled_start);
CREATE INDEX IF NOT EXISTS idx_bookings_zone_date ON public.bookings(zone_id, scheduled_start);
CREATE INDEX IF NOT EXISTS idx_lesson_logs_booking ON public.lesson_logs(booking_id);
CREATE UNIQUE INDEX IF NOT EXISTS uq_lesson_logs_booking ON public.lesson_logs(booking_id); -- one log per booking (prevents double pay)
CREATE INDEX IF NOT EXISTS idx_lesson_logs_instructor_date ON public.lesson_logs(instructor_id, created_at);
CREATE INDEX IF NOT EXISTS idx_lesson_logs_client ON public.lesson_logs(client_id);
CREATE INDEX IF NOT EXISTS idx_swimmers_client ON public.swimmers(client_id);
CREATE INDEX IF NOT EXISTS idx_addresses_client ON public.client_addresses(client_id);
CREATE INDEX IF NOT EXISTS idx_credentials_instructor ON public.instructor_credentials(instructor_id);
CREATE INDEX IF NOT EXISTS idx_site_media_slot ON public.site_media(slot);

-- =============================================================================
-- TRIGGER: updated_at
-- =============================================================================
CREATE OR REPLACE FUNCTION public.handle_updated_at() RETURNS TRIGGER
LANGUAGE plpgsql SET search_path = public AS $$
BEGIN NEW.updated_at = NOW(); RETURN NEW; END; $$;

DO $$
DECLARE t TEXT;
BEGIN
  FOREACH t IN ARRAY ARRAY['profiles','site_config','site_media','zones','packages','client_credits',
                           'instructor_profiles','instructor_credentials','swimmers','client_addresses',
                           'bookings','lesson_logs']
  LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS set_updated_at_%1$s ON public.%1$I', t);
    EXECUTE format('CREATE TRIGGER set_updated_at_%1$s BEFORE UPDATE ON public.%1$I FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at()', t);
  END LOOP;
END $$;

-- =============================================================================
-- TRIGGER: auto-profile on signup (always 'client'; promote owners manually)
-- =============================================================================
CREATE OR REPLACE FUNCTION public.handle_new_user() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
    INSERT INTO public.profiles (id, role, full_name, email, phone)
    VALUES (NEW.id, 'client', NEW.raw_user_meta_data->>'full_name', NEW.email, NEW.raw_user_meta_data->>'phone');
    RETURN NEW;
EXCEPTION WHEN unique_violation THEN
    UPDATE public.profiles SET
        full_name = COALESCE(NEW.raw_user_meta_data->>'full_name', profiles.full_name),
        email = COALESCE(NEW.email, profiles.email),
        phone = COALESCE(NEW.raw_user_meta_data->>'phone', profiles.phone)
    WHERE id = NEW.id;
    RETURN NEW;
END; $$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created AFTER INSERT ON auth.users FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- =============================================================================
-- RLS HELPER FUNCTIONS (SECURITY DEFINER so they bypass RLS and avoid recursion)
-- NOTE: do not revoke EXECUTE on these from anon; RLS policies call them.
-- =============================================================================
CREATE OR REPLACE FUNCTION public.current_user_role() RETURNS public.user_role
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS
$$ SELECT role FROM public.profiles WHERE id = auth.uid() $$;

CREATE OR REPLACE FUNCTION public.is_owner() RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS
$$ SELECT COALESCE(public.current_user_role() = 'owner', FALSE) $$;

CREATE OR REPLACE FUNCTION public.is_instructor() RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS
$$ SELECT COALESCE(public.current_user_role() = 'instructor', FALSE) $$;

CREATE OR REPLACE FUNCTION public.is_client() RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS
$$ SELECT COALESCE(public.current_user_role() = 'client', FALSE) $$;

CREATE OR REPLACE FUNCTION public.instructor_has_client(p_client UUID) RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS
$$ SELECT EXISTS (SELECT 1 FROM public.bookings b WHERE b.instructor_id = auth.uid() AND b.client_id = p_client) $$;

-- =============================================================================
-- ENABLE RLS
-- =============================================================================
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.site_config ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.site_media ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.zones ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.packages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.client_credits ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.instructor_profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.instructor_credentials ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.swimmers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.client_addresses ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.bookings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.lesson_logs ENABLE ROW LEVEL SECURITY;

-- =============================================================================
-- GUARD TRIGGERS (what RLS can't express: column-level rules)
-- auth.uid() IS NULL means service role / SQL editor, which is allowed through.
-- =============================================================================

-- Profiles: only owners can change role (stops self-promotion to owner)
CREATE OR REPLACE FUNCTION public.guard_profile_update() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NOT NULL AND NOT public.is_owner() THEN
    IF NEW.role IS DISTINCT FROM OLD.role THEN
      RAISE EXCEPTION 'You are not allowed to change role';
    END IF;
  END IF;
  RETURN NEW;
END; $$;
DROP TRIGGER IF EXISTS guard_profile_update ON public.profiles;
CREATE TRIGGER guard_profile_update BEFORE UPDATE ON public.profiles FOR EACH ROW EXECUTE FUNCTION public.guard_profile_update();

-- Instructor profiles: instructors can edit bio/specialties only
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
  END IF;
  RETURN NEW;
END; $$;
DROP TRIGGER IF EXISTS guard_instructor_profile_update ON public.instructor_profiles;
CREATE TRIGGER guard_instructor_profile_update BEFORE UPDATE ON public.instructor_profiles FOR EACH ROW EXECUTE FUNCTION public.guard_instructor_profile_update();

-- Credentials: instructors can't self-verify
CREATE OR REPLACE FUNCTION public.guard_credential_verification() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NULL OR public.is_owner() THEN RETURN NEW; END IF;
  IF TG_OP = 'INSERT' THEN
    NEW.verified_by := NULL; NEW.verified_at := NULL;
  ELSE
    NEW.verified_by := OLD.verified_by; NEW.verified_at := OLD.verified_at;
    IF NEW.expiry_date IS DISTINCT FROM OLD.expiry_date
       OR NEW.certificate_number IS DISTINCT FROM OLD.certificate_number
       OR NEW.document_storage_path IS DISTINCT FROM OLD.document_storage_path THEN
      NEW.verified_by := NULL; NEW.verified_at := NULL;  -- changed docs need re-verification
    END IF;
  END IF;
  RETURN NEW;
END; $$;
DROP TRIGGER IF EXISTS guard_credential_verification ON public.instructor_credentials;
CREATE TRIGGER guard_credential_verification BEFORE INSERT OR UPDATE ON public.instructor_credentials FOR EACH ROW EXECUTE FUNCTION public.guard_credential_verification();

-- Availability check (also used by booking triggers below)
CREATE OR REPLACE FUNCTION public.can_instructor_take_booking(
    p_instructor_id UUID, p_start TIMESTAMPTZ, p_end TIMESTAMPTZ, p_exclude_booking_id UUID DEFAULT NULL
) RETURNS BOOLEAN LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE v_buffer INT; v_max_daily INT; v_conflict_count INT; v_day_bookings INT;
BEGIN
  SELECT buffer_minutes, max_daily_lessons INTO v_buffer, v_max_daily
    FROM public.instructor_profiles WHERE id = p_instructor_id AND is_active = TRUE;
  IF v_buffer IS NULL THEN RETURN FALSE; END IF;

  SELECT COUNT(*) INTO v_conflict_count FROM public.bookings b
   WHERE b.instructor_id = p_instructor_id
     AND b.id IS DISTINCT FROM p_exclude_booking_id
     AND b.status IN ('pending','confirmed')
     AND b.scheduled_start < p_end + make_interval(mins => v_buffer)
     AND b.scheduled_end   > p_start - make_interval(mins => v_buffer);
  IF v_conflict_count > 0 THEN RETURN FALSE; END IF;

  SELECT COUNT(*) INTO v_day_bookings FROM public.bookings b
   WHERE b.instructor_id = p_instructor_id
     AND b.id IS DISTINCT FROM p_exclude_booking_id
     AND b.status IN ('pending','confirmed')
     AND (b.scheduled_start AT TIME ZONE 'America/New_York')::DATE = (p_start AT TIME ZONE 'America/New_York')::DATE;
  IF v_day_bookings >= v_max_daily THEN RETURN FALSE; END IF;

  RETURN TRUE;
END; $$;

-- Bookings: force integrity on insert by non-owners
CREATE OR REPLACE FUNCTION public.guard_booking_insert() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NULL OR public.is_owner() THEN RETURN NEW; END IF;

  IF NEW.scheduled_start <= NOW() THEN RAISE EXCEPTION 'Booking must be in the future'; END IF;

  NEW.status := 'pending';
  SELECT ca.zone_id INTO NEW.zone_id FROM public.client_addresses ca WHERE ca.id = NEW.address_id;
  SELECT cc.package_id INTO NEW.package_id FROM public.client_credits cc WHERE cc.id = NEW.credit_id;
  NEW.reschedule_count := 0; NEW.last_rescheduled_at := NULL;
  NEW.actual_start := NULL; NEW.actual_end := NULL;
  NEW.cancellation_reason := NULL; NEW.cancelled_by := NULL; NEW.cancelled_at := NULL;
  NEW.weather_hold_reason := NULL;

  IF NEW.instructor_id IS NOT NULL AND
     NOT public.can_instructor_take_booking(NEW.instructor_id, NEW.scheduled_start, NEW.scheduled_end, NULL) THEN
    RAISE EXCEPTION 'Instructor is not available at that time';
  END IF;
  RETURN NEW;
END; $$;
DROP TRIGGER IF EXISTS guard_booking_insert ON public.bookings;
CREATE TRIGGER guard_booking_insert BEFORE INSERT ON public.bookings FOR EACH ROW EXECUTE FUNCTION public.guard_booking_insert();

-- Bookings: lock columns on update by clients / instructors
CREATE OR REPLACE FUNCTION public.guard_booking_update() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_uid UUID := auth.uid();
BEGIN
  IF v_uid IS NULL OR public.is_owner() THEN RETURN NEW; END IF;

  IF OLD.instructor_id = v_uid THEN
    IF NEW.client_id IS DISTINCT FROM OLD.client_id
       OR NEW.swimmer_id IS DISTINCT FROM OLD.swimmer_id
       OR NEW.instructor_id IS DISTINCT FROM OLD.instructor_id
       OR NEW.address_id IS DISTINCT FROM OLD.address_id
       OR NEW.package_id IS DISTINCT FROM OLD.package_id
       OR NEW.credit_id IS DISTINCT FROM OLD.credit_id
       OR NEW.zone_id IS DISTINCT FROM OLD.zone_id
       OR NEW.scheduled_start IS DISTINCT FROM OLD.scheduled_start
       OR NEW.scheduled_end IS DISTINCT FROM OLD.scheduled_end THEN
      RAISE EXCEPTION 'Instructors cannot change booking assignment or schedule';
    END IF;
    RETURN NEW;

  ELSIF OLD.client_id = v_uid THEN
    IF NEW.client_id IS DISTINCT FROM OLD.client_id
       OR NEW.swimmer_id IS DISTINCT FROM OLD.swimmer_id
       OR NEW.instructor_id IS DISTINCT FROM OLD.instructor_id
       OR NEW.address_id IS DISTINCT FROM OLD.address_id
       OR NEW.package_id IS DISTINCT FROM OLD.package_id
       OR NEW.credit_id IS DISTINCT FROM OLD.credit_id
       OR NEW.zone_id IS DISTINCT FROM OLD.zone_id
       OR NEW.actual_start IS DISTINCT FROM OLD.actual_start
       OR NEW.actual_end IS DISTINCT FROM OLD.actual_end
       OR NEW.weather_hold_reason IS DISTINCT FROM OLD.weather_hold_reason THEN
      RAISE EXCEPTION 'Clients can only reschedule or cancel a booking';
    END IF;

    IF NEW.scheduled_start IS DISTINCT FROM OLD.scheduled_start
       OR NEW.scheduled_end IS DISTINCT FROM OLD.scheduled_end THEN
      IF NEW.scheduled_start <= NOW() + INTERVAL '24 hours' THEN
        RAISE EXCEPTION 'New time must be more than 24 hours away';
      END IF;
      IF NEW.instructor_id IS NOT NULL AND
         NOT public.can_instructor_take_booking(NEW.instructor_id, NEW.scheduled_start, NEW.scheduled_end, OLD.id) THEN
        RAISE EXCEPTION 'Instructor is not available at that time';
      END IF;
      NEW.reschedule_count := COALESCE(OLD.reschedule_count, 0) + 1;
      NEW.last_rescheduled_at := NOW();
    END IF;

    IF NEW.status = 'cancelled' AND OLD.status IS DISTINCT FROM 'cancelled' THEN
      NEW.cancelled_by := v_uid; NEW.cancelled_at := NOW();
    END IF;
    RETURN NEW;
  END IF;

  RAISE EXCEPTION 'Not allowed to update this booking';
END; $$;
DROP TRIGGER IF EXISTS guard_booking_update ON public.bookings;
CREATE TRIGGER guard_booking_update BEFORE UPDATE ON public.bookings FOR EACH ROW EXECUTE FUNCTION public.guard_booking_update();

-- Lesson logs: derive client/swimmer from booking; compute pay (instructors can't set their own)
CREATE OR REPLACE FUNCTION public.guard_lesson_log_insert() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_rate INT; v_mile_rate INT;
BEGIN
  SELECT b.client_id, b.swimmer_id INTO NEW.client_id, NEW.swimmer_id
    FROM public.bookings b WHERE b.id = NEW.booking_id;

  IF auth.uid() IS NULL OR public.is_owner() THEN RETURN NEW; END IF;

  SELECT ip.hourly_rate_cents, ip.mileage_rate_cents_per_mile INTO v_rate, v_mile_rate
    FROM public.instructor_profiles ip WHERE ip.id = NEW.instructor_id;
  NEW.instructor_pay_cents := CASE WHEN NEW.status = 'completed' AND NEW.duration_minutes IS NOT NULL
                                   THEN ROUND(v_rate * NEW.duration_minutes / 60.0)::INT ELSE 0 END;
  NEW.mileage_pay_cents := ROUND(COALESCE(NEW.mileage_miles, 0) * COALESCE(v_mile_rate, 0))::INT;
  RETURN NEW;
END; $$;
DROP TRIGGER IF EXISTS guard_lesson_log_insert ON public.lesson_logs;
CREATE TRIGGER guard_lesson_log_insert BEFORE INSERT ON public.lesson_logs FOR EACH ROW EXECUTE FUNCTION public.guard_lesson_log_insert();

-- =============================================================================
-- RLS POLICIES (drop all existing ones on these tables first → safe to re-run)
-- =============================================================================
DO $$
DECLARE r RECORD;
BEGIN
  FOR r IN SELECT policyname, tablename FROM pg_policies
           WHERE schemaname = 'public'
             AND tablename IN ('profiles','site_config','site_media','zones','packages','client_credits',
                               'instructor_profiles','instructor_credentials','swimmers','client_addresses',
                               'bookings','lesson_logs')
  LOOP
    EXECUTE format('DROP POLICY %I ON public.%I', r.policyname, r.tablename);
  END LOOP;
END $$;

-- Profiles
CREATE POLICY "profiles_select_own" ON public.profiles FOR SELECT USING (id = auth.uid());
CREATE POLICY "profiles_update_own" ON public.profiles FOR UPDATE USING (id = auth.uid()) WITH CHECK (id = auth.uid());
CREATE POLICY "profiles_instructor_read_clients" ON public.profiles FOR SELECT USING (public.instructor_has_client(id));
CREATE POLICY "owner_all_profiles" ON public.profiles FOR ALL USING (public.is_owner()) WITH CHECK (public.is_owner());

-- Site Config
CREATE POLICY "public_read_site_config" ON public.site_config FOR SELECT USING (TRUE);
CREATE POLICY "owner_write_site_config" ON public.site_config FOR ALL USING (public.is_owner()) WITH CHECK (public.is_owner());

-- Site Media
CREATE POLICY "public_read_site_media" ON public.site_media FOR SELECT USING (is_active = TRUE);
CREATE POLICY "owner_write_site_media" ON public.site_media FOR ALL USING (public.is_owner()) WITH CHECK (public.is_owner());

-- Zones
CREATE POLICY "public_read_zones" ON public.zones FOR SELECT USING (is_active = TRUE);
CREATE POLICY "instructor_own_zones" ON public.zones FOR SELECT USING (
    EXISTS (SELECT 1 FROM public.instructor_profiles ip
            WHERE ip.id = auth.uid() AND zones.id = ANY(ip.service_zones))
);
CREATE POLICY "owner_write_zones" ON public.zones FOR ALL USING (public.is_owner()) WITH CHECK (public.is_owner());

-- Packages
CREATE POLICY "public_read_packages" ON public.packages FOR SELECT USING (is_active = TRUE);
CREATE POLICY "owner_write_packages" ON public.packages FOR ALL USING (public.is_owner()) WITH CHECK (public.is_owner());

-- Client Credits (clients read only; creation/changes by service role or owner)
CREATE POLICY "client_own_credits" ON public.client_credits FOR SELECT USING (client_id = auth.uid() AND is_active = TRUE);
CREATE POLICY "owner_all_credits" ON public.client_credits FOR ALL USING (public.is_owner()) WITH CHECK (public.is_owner());

-- Instructor Profiles (clients see instructors via the my_instructors view, not this table: it holds pay rates)
CREATE POLICY "instructor_select_own" ON public.instructor_profiles FOR SELECT USING (id = auth.uid());
CREATE POLICY "instructor_update_own" ON public.instructor_profiles FOR UPDATE USING (id = auth.uid()) WITH CHECK (id = auth.uid());
CREATE POLICY "owner_all_instructor_profiles" ON public.instructor_profiles FOR ALL USING (public.is_owner()) WITH CHECK (public.is_owner());

-- Instructor Credentials
CREATE POLICY "instructor_select_credentials" ON public.instructor_credentials FOR SELECT USING (instructor_id = auth.uid());
CREATE POLICY "instructor_insert_credentials" ON public.instructor_credentials FOR INSERT WITH CHECK (instructor_id = auth.uid());
CREATE POLICY "instructor_update_credentials" ON public.instructor_credentials FOR UPDATE USING (instructor_id = auth.uid()) WITH CHECK (instructor_id = auth.uid());
CREATE POLICY "owner_all_credentials" ON public.instructor_credentials FOR ALL USING (public.is_owner()) WITH CHECK (public.is_owner());

-- Swimmers
CREATE POLICY "client_own_swimmers" ON public.swimmers FOR ALL USING (client_id = auth.uid()) WITH CHECK (client_id = auth.uid());
CREATE POLICY "instructor_assigned_swimmers" ON public.swimmers FOR SELECT USING (
    id IN (SELECT b.swimmer_id FROM public.bookings b WHERE b.instructor_id = auth.uid())
);
CREATE POLICY "owner_all_swimmers" ON public.swimmers FOR ALL USING (public.is_owner()) WITH CHECK (public.is_owner());

-- Client Addresses
CREATE POLICY "client_own_addresses" ON public.client_addresses FOR ALL USING (client_id = auth.uid()) WITH CHECK (client_id = auth.uid());
CREATE POLICY "instructor_assigned_addresses" ON public.client_addresses FOR SELECT USING (
    id IN (SELECT b.address_id FROM public.bookings b WHERE b.instructor_id = auth.uid())
);
CREATE POLICY "owner_all_addresses" ON public.client_addresses FOR ALL USING (public.is_owner()) WITH CHECK (public.is_owner());

-- Bookings (column-level rules enforced by guard_booking_* triggers above)
CREATE POLICY "client_own_bookings" ON public.bookings FOR SELECT USING (client_id = auth.uid());
CREATE POLICY "client_create_booking" ON public.bookings FOR INSERT WITH CHECK (
    client_id = auth.uid()
    AND status = 'pending'
    AND credit_id IN (SELECT cc.id FROM public.client_credits cc WHERE cc.client_id = auth.uid() AND cc.is_active = TRUE AND cc.remaining_lessons > 0)
    AND swimmer_id IN (SELECT s.id FROM public.swimmers s WHERE s.client_id = auth.uid())
    AND address_id IN (SELECT ca.id FROM public.client_addresses ca WHERE ca.client_id = auth.uid())
);
CREATE POLICY "client_reschedule_or_cancel" ON public.bookings FOR UPDATE USING (
    client_id = auth.uid()
    AND status IN ('pending','confirmed')
    AND scheduled_start > NOW() + INTERVAL '24 hours'
) WITH CHECK (client_id = auth.uid() AND status IN ('pending','confirmed','cancelled'));
CREATE POLICY "instructor_assigned_bookings" ON public.bookings FOR SELECT USING (instructor_id = auth.uid());
CREATE POLICY "instructor_update_bookings" ON public.bookings FOR UPDATE USING (instructor_id = auth.uid())
  WITH CHECK (instructor_id = auth.uid() AND status IN ('confirmed','completed','weather_hold','no_show'));
CREATE POLICY "owner_all_bookings" ON public.bookings FOR ALL USING (public.is_owner()) WITH CHECK (public.is_owner());

-- Lesson Logs (clients read via my_lesson_logs view: raw table has pay + incident data)
CREATE POLICY "instructor_create_logs" ON public.lesson_logs FOR INSERT WITH CHECK (
    instructor_id = auth.uid()
    AND status IN ('completed','weather_hold','no_show')
    AND EXISTS (SELECT 1 FROM public.bookings b WHERE b.id = lesson_logs.booking_id AND b.instructor_id = auth.uid())
);
CREATE POLICY "instructor_read_logs" ON public.lesson_logs FOR SELECT USING (instructor_id = auth.uid());
CREATE POLICY "owner_all_logs" ON public.lesson_logs FOR ALL USING (public.is_owner()) WITH CHECK (public.is_owner());

-- =============================================================================
-- SAFE VIEWS FOR CLIENTS
-- =============================================================================
CREATE OR REPLACE VIEW public.my_instructors AS
SELECT ip.id, p.full_name, ip.bio, ip.specialties
FROM public.instructor_profiles ip
JOIN public.profiles p ON p.id = ip.id
WHERE ip.id IN (SELECT b.instructor_id FROM public.bookings b WHERE b.client_id = auth.uid() AND b.instructor_id IS NOT NULL);

CREATE OR REPLACE VIEW public.my_lesson_logs AS
SELECT ll.id, ll.booking_id, ll.swimmer_id, ll.status, ll.started_at, ll.ended_at,
       ll.duration_minutes, ll.skills_covered, ll.progress_notes, ll.next_focus,
       ll.weather_flag, ll.created_at
FROM public.lesson_logs ll
WHERE ll.client_id = auth.uid();

REVOKE ALL ON public.my_instructors, public.my_lesson_logs FROM PUBLIC, anon;
GRANT SELECT ON public.my_instructors, public.my_lesson_logs TO authenticated, service_role;

-- =============================================================================
-- RPC FUNCTIONS
-- =============================================================================

-- Decrement credit: owner/service role, or the instructor assigned to a booking using it.
CREATE OR REPLACE FUNCTION public.decrement_credit(credit_id UUID) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NOT NULL AND NOT public.is_owner() THEN
    IF NOT EXISTS (SELECT 1 FROM public.bookings b
                   WHERE b.credit_id = decrement_credit.credit_id AND b.instructor_id = auth.uid()) THEN
      RAISE EXCEPTION 'Not authorized';
    END IF;
  END IF;

  UPDATE public.client_credits cc
     SET remaining_lessons = cc.remaining_lessons - 1, updated_at = NOW()
   WHERE cc.id = decrement_credit.credit_id AND cc.remaining_lessons > 0 AND cc.is_active = TRUE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Credit not found, exhausted, or inactive'; END IF;
END; $$;

CREATE OR REPLACE FUNCTION public.get_client_dashboard(p_client_id UUID) RETURNS JSONB
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NOT NULL AND auth.uid() <> p_client_id AND NOT public.is_owner() THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  RETURN jsonb_build_object(
    'credits', (
      SELECT COALESCE(jsonb_agg(jsonb_build_object(
               'id', cc.id, 'packageName', p.name, 'totalLessons', cc.total_lessons,
               'remainingLessons', cc.remaining_lessons, 'purchasedAt', cc.purchased_at,
               'expiresAt', cc.expires_at) ORDER BY cc.purchased_at), '[]'::jsonb)
      FROM public.client_credits cc
      JOIN public.packages p ON p.id = cc.package_id
      WHERE cc.client_id = p_client_id AND cc.is_active = TRUE AND cc.remaining_lessons > 0
    ),
    'upcomingBookings', (
      SELECT COALESCE(jsonb_agg(jsonb_build_object(
               'id', b.id, 'status', b.status,
               'scheduledStart', b.scheduled_start, 'scheduledEnd', b.scheduled_end,
               'swimmer', jsonb_build_object('nickname', s.nickname, 'skillLevel', s.skill_level),
               'instructor', jsonb_build_object('fullName', ipr.full_name),
               'address', jsonb_build_object('label', ca.label, 'city', ca.city, 'gateCode', ca.gate_code)
             ) ORDER BY b.scheduled_start), '[]'::jsonb)
      FROM public.bookings b
      JOIN public.swimmers s ON s.id = b.swimmer_id
      LEFT JOIN public.profiles ipr ON ipr.id = b.instructor_id
      LEFT JOIN public.client_addresses ca ON ca.id = b.address_id
      WHERE b.client_id = p_client_id AND b.status IN ('pending','confirmed') AND b.scheduled_start >= NOW()
    ),
    'swimmers', (
      SELECT COALESCE(jsonb_agg(jsonb_build_object(
               'id', s.id, 'nickname', s.nickname, 'ageGroup', s.age_group,
               'skillLevel', s.skill_level, 'comfortNotes', s.comfort_notes)), '[]'::jsonb)
      FROM public.swimmers s
      WHERE s.client_id = p_client_id AND s.is_active = TRUE
    ),
    'recentLogs', (
      SELECT COALESCE(jsonb_agg(x.j ORDER BY x.created_at DESC), '[]'::jsonb)
      FROM (
        SELECT ll.created_at,
               jsonb_build_object('id', ll.id, 'status', ll.status, 'date', ll.started_at,
                                  'durationMinutes', ll.duration_minutes, 'skillsCovered', ll.skills_covered,
                                  'progressNotes', ll.progress_notes, 'nextFocus', ll.next_focus) AS j
        FROM public.lesson_logs ll
        WHERE ll.client_id = p_client_id
        ORDER BY ll.created_at DESC
        LIMIT 10
      ) x
    )
  );
END; $$;

CREATE OR REPLACE FUNCTION public.get_instructor_schedule(p_instructor_id UUID, p_date DATE) RETURNS JSONB
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NOT NULL AND auth.uid() <> p_instructor_id AND NOT public.is_owner() THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  RETURN jsonb_build_object(
    'date', p_date,
    'instructor', (
      SELECT jsonb_build_object('serviceZones', ip.service_zones, 'bufferMinutes', ip.buffer_minutes,
                                'maxDailyLessons', ip.max_daily_lessons)
      FROM public.instructor_profiles ip WHERE ip.id = p_instructor_id
    ),
    'schedule', (
      SELECT COALESCE(jsonb_agg(jsonb_build_object(
               'id', b.id, 'status', b.status, 'startTime', b.scheduled_start, 'endTime', b.scheduled_end,
               'notes', b.notes,
               'swimmer', jsonb_build_object('nickname', s.nickname, 'skillLevel', s.skill_level, 'ageGroup', s.age_group),
               'address', jsonb_build_object('label', ca.label, 'addressLine1', ca.address_line1,
                                             'addressLine2', ca.address_line2, 'city', ca.city,
                                             'zipCode', ca.zip_code, 'gateCode', ca.gate_code,
                                             'parkingNotes', ca.parking_notes, 'poolType', ca.pool_type),
               'creditRemaining', cc.remaining_lessons
             ) ORDER BY b.scheduled_start), '[]'::jsonb)
      FROM public.bookings b
      JOIN public.swimmers s ON s.id = b.swimmer_id
      LEFT JOIN public.client_addresses ca ON ca.id = b.address_id
      LEFT JOIN public.client_credits cc ON cc.id = b.credit_id
      WHERE b.instructor_id = p_instructor_id
        AND (b.scheduled_start AT TIME ZONE 'America/New_York')::DATE = p_date
    ),
    'alerts', jsonb_build_object(
      'expiringCredentials', (
        SELECT COALESCE(jsonb_agg(jsonb_build_object('type', ic.type, 'expiryDate', ic.expiry_date)), '[]'::jsonb)
        FROM public.instructor_credentials ic
        WHERE ic.instructor_id = p_instructor_id
          AND ic.expiry_date BETWEEN CURRENT_DATE AND CURRENT_DATE + 30
      ),
      'expiredCredentials', (
        SELECT COALESCE(jsonb_agg(jsonb_build_object('type', ic.type, 'expiryDate', ic.expiry_date)), '[]'::jsonb)
        FROM public.instructor_credentials ic
        WHERE ic.instructor_id = p_instructor_id AND ic.expiry_date < CURRENT_DATE
      )
    )
  );
END; $$;

-- Lock down RPCs: signed-in users + service role only
REVOKE ALL ON FUNCTION public.decrement_credit(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.can_instructor_take_booking(UUID, TIMESTAMPTZ, TIMESTAMPTZ, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_client_dashboard(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_instructor_schedule(UUID, DATE) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.decrement_credit(UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.can_instructor_take_booking(UUID, TIMESTAMPTZ, TIMESTAMPTZ, UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_client_dashboard(UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_instructor_schedule(UUID, DATE) TO authenticated, service_role;

-- =============================================================================
-- SEED DATA (DO NOTHING on conflict so re-runs never overwrite owner edits)
-- NOTE: some ZIPs appear in more than one zone (33025, 33027, 33029, 33326...).
--       Resolve ZIP -> zone in the app (e.g. let the client pick the zone).
-- =============================================================================

INSERT INTO public.zones (id, name, display_name, city, zip_codes, lat, lng, drive_time_minutes_to) VALUES
('pembroke_pines', 'pembroke_pines', 'Pembroke Pines', 'Pembroke Pines', ARRAY['33024','33025','33026','33027','33028','33029'], 26.0032, -80.2239, '{"miramar": 8, "pompano_beach": 25, "boca_raton": 35, "fort_lauderdale": 20, "hollywood": 10, "davie": 12, "weston": 10}'),
('miramar', 'miramar', 'Miramar', 'Miramar', ARRAY['33023','33025','33027','33029'], 25.9873, -80.3364, '{"pembroke_pines": 8, "pompano_beach": 28, "boca_raton": 38, "fort_lauderdale": 22, "hollywood": 12, "davie": 15, "weston": 12}'),
('pompano_beach', 'pompano_beach', 'Pompano Beach', 'Pompano Beach', ARRAY['33060','33062','33063','33064','33065','33066','33067','33068','33069','33071','33073','33076'], 26.2379, -80.1248, '{"pembroke_pines": 25, "miramar": 28, "boca_raton": 15, "fort_lauderdale": 10, "hollywood": 20, "davie": 22, "weston": 25}'),
('boca_raton', 'boca_raton', 'Boca Raton', 'Boca Raton', ARRAY['33428','33429','33431','33432','33433','33434','33486','33487','33496','33498'], 26.3683, -80.1289, '{"pembroke_pines": 35, "miramar": 38, "pompano_beach": 15, "fort_lauderdale": 20, "hollywood": 30, "davie": 32, "weston": 28}'),
('fort_lauderdale', 'fort_lauderdale', 'Fort Lauderdale', 'Fort Lauderdale', ARRAY['33301','33304','33305','33306','33308','33309','33311','33312','33313','33314','33315','33316','33317','33319','33321','33322','33323','33324','33325','33326','33327','33328','33329','33330','33331','33332','33334','33335','33336','33337','33338','33339','33340','33345','33346','33348','33349','33351','33355','33359','33388','33394'], 26.1224, -80.1373, '{"pembroke_pines": 20, "miramar": 22, "pompano_beach": 10, "boca_raton": 20, "hollywood": 8, "davie": 12, "weston": 18}'),
('hollywood', 'hollywood', 'Hollywood', 'Hollywood', ARRAY['33019','33020','33021','33022','33023','33024','33025','33026','33027','33029'], 26.0112, -80.1495, '{"pembroke_pines": 10, "miramar": 12, "pompano_beach": 20, "boca_raton": 30, "fort_lauderdale": 8, "davie": 15, "weston": 18}'),
('davie', 'davie', 'Davie', 'Davie', ARRAY['33314','33317','33324','33325','33326','33328','33330','33331'], 26.0629, -80.2331, '{"pembroke_pines": 12, "miramar": 15, "pompano_beach": 22, "boca_raton": 32, "fort_lauderdale": 12, "hollywood": 15, "weston": 8}'),
('weston', 'weston', 'Weston', 'Weston', ARRAY['33326','33327','33331','33332'], 26.1004, -80.3998, '{"pembroke_pines": 10, "miramar": 12, "pompano_beach": 25, "boca_raton": 28, "fort_lauderdale": 18, "hollywood": 18, "davie": 8}')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.packages (id, name, lesson_count, price_cents, description, features, display_order) VALUES
('starter_4', 'Starter 4-Pack', 4, 38000, 'Perfect for trying us out or a quick refresher',
  '["4 private lessons", "Flexible scheduling", "Skill progress report", "Text/email reminders"]'::jsonb, 1),
('standard_8', 'Standard 8-Pack', 8, 72000, 'Our most popular — steady progress guaranteed',
  '["8 private lessons", "Priority scheduling", "Detailed progress reports", "Free reschedule (24hr)", "Sibling discount eligible"]'::jsonb, 2),
('premium_12', 'Premium 12-Pack', 12, 102000, 'Best value for committed swimmers',
  '["12 private lessons", "Guaranteed same instructor", "Weekly progress updates", "Unlimited reschedules (24hr)", "Sibling discount eligible", "Priority weather reschedule"]'::jsonb, 3),
('custom', 'Custom Package', 0, 0, 'Tailored to your needs — contact us for pricing',
  '["Custom lesson count", "Flexible payment plan", "All premium features"]'::jsonb, 4)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.site_config (key, value, description) VALUES
('theme', '{"primary": "#008B8B", "accent": "#FF6B35", "surface": "#FFFFFF", "text": "#1A2B3A", "font_heading": "Inter", "font_body": "Inter"}', 'Brand color palette and typography'),
('packages', '[{"id": "starter_4", "name": "Starter 4-Pack", "lessons": 4, "price_cents": 38000, "description": "Perfect for trying us out or a quick refresher", "features": ["4 private lessons", "Flexible scheduling", "Skill progress report", "Text/email reminders"]}, {"id": "standard_8", "name": "Standard 8-Pack", "lessons": 8, "price_cents": 72000, "description": "Our most popular — steady progress guaranteed", "features": ["8 private lessons", "Priority scheduling", "Detailed progress reports", "Free reschedule (24hr)", "Sibling discount eligible"]}, {"id": "premium_12", "name": "Premium 12-Pack", "lessons": 12, "price_cents": 102000, "description": "Best value for committed swimmers", "features": ["12 private lessons", "Guaranteed same instructor", "Weekly progress updates", "Unlimited reschedules (24hr)", "Sibling discount eligible", "Priority weather reschedule"]}, {"id": "custom", "name": "Custom Package", "lessons": 0, "price_cents": 0, "description": "Tailored to your needs — contact us for pricing", "features": ["Custom lesson count", "Flexible payment plan", "All premium features"]}]', 'Lesson package definitions synced from packages table'),
('policies', '{"reschedule_cutoff_hours": 24, "weather_override": true, "late_cancel_fee_cents": 0, "weather_policy": "Lessons paused for lightning/heavy rain; credited back or rescheduled at no charge"}', 'Cancellation, reschedule, and weather policies'),
('branding', '{"brand_name": "Sunny Sharks Swim School", "tagline": "Private swim lessons at your pool — safety, skill, confidence.", "hero_copy": "We bring expert instruction to your backyard or community pool. No commute. No crowds. Just results.", "contact_email": "hello@sunnysharksswim.com", "contact_phone": "(954) 555-0199", "service_area": "South Florida — Pembroke Pines, Miramar, Pompano Beach, Boca Raton, Fort Lauderdale, Hollywood, Davie, Weston"}', 'Brand identity and marketing copy'),
('layout', '{"sections": ["hero", "packages", "about", "instructors", "testimonials", "faq", "cta"], "visibility": {"hero": true, "packages": true, "about": true, "instructors": true, "testimonials": true, "faq": true, "cta": true}}', 'Page section ordering and visibility')
ON CONFLICT (key) DO NOTHING;

-- =============================================================================
-- STORAGE: public bucket for marketing images; only owners can write.
-- (Public bucket = visitors can load images without signed URLs / SELECT policies.
--  Do NOT put credential documents or anything private in this bucket.)
-- If this section errors with a permissions message, create the bucket and
-- policy in Dashboard > Storage instead; everything above is already done.
-- =============================================================================
INSERT INTO storage.buckets (id, name, public) VALUES ('site-media', 'site-media', TRUE)
ON CONFLICT (id) DO UPDATE SET public = TRUE;

DROP POLICY IF EXISTS "Owner full access" ON storage.objects;
DROP POLICY IF EXISTS "Allow signed URLs" ON storage.objects;
DROP POLICY IF EXISTS "site_media_owner_write" ON storage.objects;
CREATE POLICY "site_media_owner_write" ON storage.objects FOR ALL TO authenticated
  USING (bucket_id = 'site-media' AND public.is_owner())
  WITH CHECK (bucket_id = 'site-media' AND public.is_owner());

-- =============================================================================
-- AFTER RUNNING: make yourself the owner (run once, with your real signup email)
-- =============================================================================
-- UPDATE public.profiles SET role = 'owner' WHERE email = 'you@example.com';
-- Instructors: sign up normally, then as owner:
--   UPDATE public.profiles SET role = 'instructor' WHERE email = '...';
--   INSERT INTO public.instructor_profiles (id, service_zones) SELECT id, '{pembroke_pines}' FROM public.profiles WHERE email = '...';
