-- =============================================================================
-- SPRINT 1: Row-Level Security Policies
-- Three roles: client, instructor, owner
-- =============================================================================

-- Enable RLS on all tables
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
-- HELPER FUNCTIONS
-- =============================================================================

-- Get current user's role
CREATE OR REPLACE FUNCTION public.current_user_role()
RETURNS user_role LANGUAGE plpgsql STABLE AS $$
BEGIN
    RETURN (
        SELECT role FROM public.profiles
        WHERE id = auth.uid()
    );
END;
$$;

-- Check if current user is owner
CREATE OR REPLACE FUNCTION public.is_owner()
RETURNS BOOLEAN LANGUAGE plpgsql STABLE AS $$
BEGIN
    RETURN public.current_user_role() = 'owner';
END;
$$;

-- Check if current user is instructor
CREATE OR REPLACE FUNCTION public.is_instructor()
RETURNS BOOLEAN LANGUAGE plpgsql STABLE AS $$
BEGIN
    RETURN public.current_user_role() = 'instructor';
END;
$$;

-- Check if current user is client
CREATE OR REPLACE FUNCTION public.is_client()
RETURNS BOOLEAN LANGUAGE plpgsql STABLE AS $$
BEGIN
    RETURN public.current_user_role() = 'client';
END;
$$;

-- Get current user's instructor profile ID (if instructor)
CREATE OR REPLACE FUNCTION public.current_instructor_id()
RETURNS UUID LANGUAGE plpgsql STABLE AS $$
BEGIN
    IF public.is_instructor() THEN
        RETURN auth.uid();
    END IF;
    RETURN NULL;
END;
$$;

-- =============================================================================
-- PROFILES POLICIES
-- =============================================================================

-- Clients: read own profile, update own profile
CREATE POLICY "client_read_own_profile" ON public.profiles
    FOR SELECT USING (id = auth.uid());

CREATE POLICY "client_update_own_profile" ON public.profiles
    FOR UPDATE USING (id = auth.uid())
    WITH CHECK (id = auth.uid());

-- Instructors: read own profile, update own profile
CREATE POLICY "instructor_read_own_profile" ON public.profiles
    FOR SELECT USING (id = auth.uid() AND role = 'instructor');

CREATE POLICY "instructor_update_own_profile" ON public.profiles
    FOR UPDATE USING (id = auth.uid() AND role = 'instructor')
    WITH CHECK (id = auth.uid() AND role = 'instructor');

-- Owners: full access to all profiles
CREATE POLICY "owner_all_profiles" ON public.profiles
    FOR ALL USING (public.is_owner())
    WITH CHECK (public.is_owner());

-- =============================================================================
-- SITE CONFIG POLICIES
-- =============================================================================

-- Public read for active config (client-facing site)
CREATE POLICY "public_read_site_config" ON public.site_config
    FOR SELECT USING (TRUE);

-- Owners: full CRUD
CREATE POLICY "owner_write_site_config" ON public.site_config
    FOR ALL USING (public.is_owner())
    WITH CHECK (public.is_owner());

-- =============================================================================
-- SITE MEDIA POLICIES
-- =============================================================================

-- Public read for active media (client-facing site)
CREATE POLICY "public_read_site_media" ON public.site_media
    FOR SELECT USING (is_active = TRUE);

-- Owners: full CRUD
CREATE POLICY "owner_write_site_media" ON public.site_media
    FOR ALL USING (public.is_owner())
    WITH CHECK (public.is_owner());

-- =============================================================================
-- ZONES POLICIES
-- =============================================================================

-- Public read for active zones (client booking flow)
CREATE POLICY "public_read_zones" ON public.zones
    FOR SELECT USING (is_active = TRUE);

-- Instructors: read zones they serve
CREATE POLICY "instructor_read_own_zones" ON public.zones
    FOR SELECT USING (
        public.is_instructor() AND
        id = ANY(SELECT service_zones FROM public.instructor_profiles WHERE id = auth.uid())
    );

-- Owners: full CRUD
CREATE POLICY "owner_write_zones" ON public.zones
    FOR ALL USING (public.is_owner())
    WITH CHECK (public.is_owner());

-- =============================================================================
-- PACKAGES POLICIES
-- =============================================================================

-- Public read for active packages (client booking flow)
CREATE POLICY "public_read_packages" ON public.packages
    FOR SELECT USING (is_active = TRUE);

-- Owners: full CRUD
CREATE POLICY "owner_write_packages" ON public.packages
    FOR ALL USING (public.is_owner())
    WITH CHECK (public.is_owner());

-- =============================================================================
-- CLIENT CREDITS POLICIES
-- =============================================================================

-- Clients: read own active credits
CREATE POLICY "client_read_own_credits" ON public.client_credits
    FOR SELECT USING (client_id = auth.uid() AND is_active = TRUE);

-- Instructors: read credits for their assigned bookings only (via bookings join)
CREATE POLICY "instructor_read_assigned_credits" ON public.client_credits
    FOR SELECT USING (
        public.is_instructor() AND
        id IN (
            SELECT credit_id FROM public.bookings
            WHERE instructor_id = auth.uid()
        )
    );

-- Owners: full access
CREATE POLICY "owner_all_credits" ON public.client_credits
    FOR ALL USING (public.is_owner())
    WITH CHECK (public.is_owner());

-- =============================================================================
-- INSTRUCTOR PROFILES POLICIES
-- =============================================================================

-- Instructors: read/update own profile
CREATE POLICY "instructor_read_own_profile" ON public.instructor_profiles
    FOR SELECT USING (id = auth.uid());

CREATE POLICY "instructor_update_own_profile" ON public.instructor_profiles
    FOR UPDATE USING (id = auth.uid())
    WITH CHECK (id = auth.uid());

-- Clients: read basic info of assigned instructor (name, bio, specialties only)
CREATE POLICY "client_read_assigned_instructor" ON public.instructor_profiles
    FOR SELECT USING (
        public.is_client() AND
        id IN (
            SELECT DISTINCT instructor_id FROM public.bookings
            WHERE client_id = auth.uid() AND instructor_id IS NOT NULL
        )
    );

-- Owners: full access
CREATE POLICY "owner_all_instructor_profiles" ON public.instructor_profiles
    FOR ALL USING (public.is_owner())
    WITH CHECK (public.is_owner());

-- =============================================================================
-- INSTRUCTOR CREDENTIALS POLICIES
-- =============================================================================

-- Instructors: full CRUD on own credentials
CREATE POLICY "instructor_own_credentials" ON public.instructor_credentials
    FOR ALL USING (instructor_id = auth.uid())
    WITH CHECK (instructor_id = auth.uid());

-- Owners: full access (verify, view expiry)
CREATE POLICY "owner_all_credentials" ON public.instructor_credentials
    FOR ALL USING (public.is_owner())
    WITH CHECK (public.is_owner());

-- =============================================================================
-- SWIMMERS POLICIES
-- =============================================================================

-- Clients: full CRUD on own swimmers
CREATE POLICY "client_own_swimmers" ON public.swimmers
    FOR ALL USING (client_id = auth.uid())
    WITH CHECK (client_id = auth.uid());

-- Instructors: read swimmers for their assigned bookings
CREATE POLICY "instructor_read_assigned_swimmers" ON public.swimmers
    FOR SELECT USING (
        public.is_instructor() AND
        id IN (
            SELECT DISTINCT swimmer_id FROM public.bookings
            WHERE instructor_id = auth.uid()
        )
    );

-- Owners: full access
CREATE POLICY "owner_all_swimmers" ON public.swimmers
    FOR ALL USING (public.is_owner())
    WITH CHECK (public.is_owner());

-- =============================================================================
-- CLIENT ADDRESSES POLICIES
-- =============================================================================

-- Clients: full CRUD on own addresses
CREATE POLICY "client_own_addresses" ON public.client_addresses
    FOR ALL USING (client_id = auth.uid())
    WITH CHECK (client_id = auth.uid());

-- Instructors: read addresses for their assigned bookings (pool location, gate code)
CREATE POLICY "instructor_read_assigned_addresses" ON public.client_addresses
    FOR SELECT USING (
        public.is_instructor() AND
        id IN (
            SELECT DISTINCT address_id FROM public.bookings
            WHERE instructor_id = auth.uid()
        )
    );

-- Owners: full access
CREATE POLICY "owner_all_addresses" ON public.client_addresses
    FOR ALL USING (public.is_owner())
    WITH CHECK (public.is_owner());

-- =============================================================================
-- BOOKINGS POLICIES
-- =============================================================================

-- Clients: read own bookings, create new (pending), reschedule within cutoff
CREATE POLICY "client_read_own_bookings" ON public.bookings
    FOR SELECT USING (client_id = auth.uid());

CREATE POLICY "client_create_booking" ON public.bookings
    FOR INSERT WITH CHECK (
        client_id = auth.uid() AND
        status = 'pending' AND
        credit_id IN (SELECT id FROM public.client_credits WHERE client_id = auth.uid() AND is_active = TRUE AND remaining_lessons > 0)
    );

CREATE POLICY "client_reschedule_booking" ON public.bookings
    FOR UPDATE USING (
        client_id = auth.uid() AND
        status IN ('pending', 'confirmed') AND
        scheduled_start > NOW() + INTERVAL '24 hours' -- configurable cutoff
    )
    WITH CHECK (
        client_id = auth.uid() AND
        status IN ('pending', 'confirmed')
    );

CREATE POLICY "client_cancel_booking" ON public.bookings
    FOR UPDATE USING (
        client_id = auth.uid() AND
        status IN ('pending', 'confirmed') AND
        scheduled_start > NOW() + INTERVAL '24 hours'
    )
    WITH CHECK (
        client_id = auth.uid() AND
        status = 'cancelled'
    );

-- Instructors: read assigned bookings, update status (complete, weather_hold), add notes
CREATE POLICY "instructor_read_assigned_bookings" ON public.bookings
    FOR SELECT USING (instructor_id = auth.uid());

CREATE POLICY "instructor_update_assigned_bookings" ON public.bookings
    FOR UPDATE USING (instructor_id = auth.uid())
    WITH CHECK (
        instructor_id = auth.uid() AND
        status IN ('confirmed', 'completed', 'weather_hold') AND
        -- Only allow specific field updates
        (OLD.client_id = NEW.client_id) AND
        (OLD.swimmer_id = NEW.swimmer_id) AND
        (OLD.instructor_id = NEW.instructor_id) AND
        (OLD.address_id = NEW.address_id) AND
        (OLD.package_id = NEW.package_id) AND
        (OLD.credit_id = NEW.credit_id) AND
        (OLD.zone_id = NEW.zone_id) AND
        (OLD.scheduled_start = NEW.scheduled_start) AND
        (OLD.scheduled_end = NEW.scheduled_end)
    );

-- Owners: full access (dispatch, reassign, override)
CREATE POLICY "owner_all_bookings" ON public.bookings
    FOR ALL USING (public.is_owner())
    WITH CHECK (public.is_owner());

-- =============================================================================
-- LESSON LOGS POLICIES
-- =============================================================================

-- Instructors: create logs for completed/weather_hold bookings, read own logs
CREATE POLICY "instructor_create_lesson_logs" ON public.lesson_logs
    FOR INSERT WITH CHECK (
        instructor_id = auth.uid() AND
        booking_id IN (SELECT id FROM public.bookings WHERE instructor_id = auth.uid()) AND
        status IN ('completed', 'weather_hold', 'no_show')
    );

CREATE POLICY "instructor_read_own_logs" ON public.lesson_logs
    FOR SELECT USING (instructor_id = auth.uid());

-- Clients: read logs for their swimmers
CREATE POLICY "client_read_swimmer_logs" ON public.lesson_logs
    FOR SELECT USING (
        public.is_client() AND
        swimmer_id IN (SELECT id FROM public.swimmers WHERE client_id = auth.uid())
    );

-- Owners: full access (payroll, margin reports)
CREATE POLICY "owner_all_logs" ON public.lesson_logs
    FOR ALL USING (public.is_owner())
    WITH CHECK (public.is_owner());
