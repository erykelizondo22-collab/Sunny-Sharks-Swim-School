-- =============================================================================
-- SPRINT 1: Complete PostgreSQL Schema for [Brand Name] Swim School
-- Run in Supabase SQL Editor (or via `supabase db push`)
-- =============================================================================

-- Enable required extensions
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- =============================================================================
-- ENUMS & TYPES
-- =============================================================================

CREATE TYPE user_role AS ENUM ('client', 'instructor', 'owner');
CREATE TYPE booking_status AS ENUM ('pending', 'confirmed', 'completed', 'cancelled', 'weather_hold', 'no_show');
CREATE TYPE lesson_package AS ENUM ('starter_4', 'standard_8', 'premium_12', 'custom');
CREATE TYPE zone_id AS ENUM ('pembroke_pines', 'miramar', 'pompano_beach', 'boca_raton', 'fort_lauderdale', 'hollywood', 'davie', 'weston');
CREATE TYPE skill_level AS ENUM ('water_acclimation', 'beginner', 'intermediate', 'advanced', 'stroke_refinement');
CREATE TYPE credential_type AS ENUM ('cpr', 'first_aid', 'aed', 'wsi', 'lifeguard');

-- =============================================================================
-- CORE TABLES
-- =============================================================================

-- 1. PROFILES (extends auth.users via trigger)
CREATE TABLE public.profiles (
    id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    role user_role NOT NULL DEFAULT 'client',
    full_name TEXT,
    phone TEXT,
    email TEXT,
    avatar_url TEXT,
    timezone TEXT DEFAULT 'America/New_York',
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- 2. SITE CONFIG (JSONB-driven theming & business rules)
CREATE TABLE public.site_config (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    key TEXT UNIQUE NOT NULL,
    value JSONB NOT NULL DEFAULT '{}',
    description TEXT,
    updated_by UUID REFERENCES public.profiles(id),
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- 3. SITE MEDIA (private bucket references)
CREATE TABLE public.site_media (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    slot TEXT UNIQUE NOT NULL,
    storage_path TEXT NOT NULL,
    alt_text TEXT,
    display_order INT DEFAULT 0,
    is_active BOOLEAN DEFAULT TRUE,
    uploaded_by UUID REFERENCES public.profiles(id),
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- 4. SERVICE ZONES (geographic areas with drive-time matrix)
CREATE TABLE public.zones (
    id zone_id PRIMARY KEY,
    name TEXT NOT NULL,
    display_name TEXT NOT NULL,
    city TEXT NOT NULL,
    state TEXT DEFAULT 'FL',
    zip_codes TEXT[] NOT NULL,
    lat DECIMAL(10,8),
    lng DECIMAL(11,8),
    is_active BOOLEAN DEFAULT TRUE,
    drive_time_minutes_to JSONB DEFAULT '{}',
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- 5. LESSON PACKAGES (pricing tiers)
CREATE TABLE public.packages (
    id lesson_package PRIMARY KEY,
    name TEXT NOT NULL,
    lesson_count INT NOT NULL,
    price_cents INT NOT NULL,
    stripe_price_id TEXT,
    description TEXT,
    features JSONB DEFAULT '[]',
    is_active BOOLEAN DEFAULT TRUE,
    display_order INT DEFAULT 0,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- 6. CLIENT CREDITS (pre-purchased lesson balances)
CREATE TABLE public.client_credits (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    client_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    package_id lesson_package NOT NULL REFERENCES public.packages(id),
    total_lessons INT NOT NULL,
    remaining_lessons INT NOT NULL,
    stripe_checkout_session_id TEXT UNIQUE,
    stripe_payment_intent_id TEXT,
    purchased_at TIMESTAMPTZ DEFAULT NOW(),
    expires_at TIMESTAMPTZ,
    is_active BOOLEAN DEFAULT TRUE,
    metadata JSONB DEFAULT '{}'
);

-- 7. INSTRUCTOR PROFILES (extended info for instructors)
CREATE TABLE public.instructor_profiles (
    id UUID PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE,
    bio TEXT,
    specialties TEXT[],
    service_zones zone_id[] NOT NULL DEFAULT '{}',
    max_daily_lessons INT DEFAULT 6,
    buffer_minutes INT DEFAULT 15,
    hourly_rate_cents INT NOT NULL DEFAULT 3500,
    mileage_rate_cents_per_mile INT DEFAULT 65,
    is_active BOOLEAN DEFAULT TRUE,
    hire_date DATE DEFAULT CURRENT_DATE,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- 8. INSTRUCTOR CREDENTIALS (CPR, First Aid, AED, WSI, Lifeguard)
CREATE TABLE public.instructor_credentials (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    instructor_id UUID NOT NULL REFERENCES public.instructor_profiles(id) ON DELETE CASCADE,
    type credential_type NOT NULL,
    issuer TEXT NOT NULL,
    certificate_number TEXT,
    issue_date DATE NOT NULL,
    expiry_date DATE NOT NULL,
    document_storage_path TEXT,
    verified_by UUID REFERENCES public.profiles(id),
    verified_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE (instructor_id, type)
);

-- 9. SWIMMERS (minimal PII for minors)
CREATE TABLE public.swimmers (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    client_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    nickname TEXT NOT NULL,
    age_group TEXT NOT NULL,
    date_of_birth DATE,
    skill_level skill_level DEFAULT 'water_acclimation',
    comfort_notes TEXT,
    medical_notes TEXT,
    is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- 10. CLIENT ADDRESSES (pool locations - private)
CREATE TABLE public.client_addresses (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    client_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    swimmer_id UUID REFERENCES public.swimmers(id) ON DELETE SET NULL,
    label TEXT NOT NULL DEFAULT 'Home Pool',
    address_line1 TEXT NOT NULL,
    address_line2 TEXT,
    city TEXT NOT NULL,
    state TEXT DEFAULT 'FL',
    zip_code TEXT NOT NULL,
    zone_id zone_id NOT NULL REFERENCES public.zones(id),
    lat DECIMAL(10,8),
    lng DECIMAL(11,8),
    gate_code TEXT,
    parking_notes TEXT,
    pool_type TEXT DEFAULT 'residential',
    is_primary BOOLEAN DEFAULT FALSE,
    is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- 11. BOOKINGS (scheduled lessons)
CREATE TABLE public.bookings (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    client_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    swimmer_id UUID NOT NULL REFERENCES public.swimmers(id) ON DELETE CASCADE,
    instructor_id UUID REFERENCES public.instructor_profiles(id) ON DELETE SET NULL,
    address_id UUID NOT NULL REFERENCES public.client_addresses(id) ON DELETE RESTRICT,
    package_id lesson_package NOT NULL REFERENCES public.packages(id),
    credit_id UUID NOT NULL REFERENCES public.client_credits(id) ON DELETE RESTRICT,
    zone_id zone_id NOT NULL REFERENCES public.zones(id),
    status booking_status DEFAULT 'pending',
    scheduled_start TIMESTAMPTZ NOT NULL,
    scheduled_end TIMESTAMPTZ NOT NULL,
    actual_start TIMESTAMPTZ,
    actual_end TIMESTAMPTZ,
    reschedule_count INT DEFAULT 0,
    last_rescheduled_at TIMESTAMPTZ,
    cancellation_reason TEXT,
    cancelled_by UUID REFERENCES public.profiles(id),
    cancelled_at TIMESTAMPTZ,
    weather_hold_reason TEXT,
    notes TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- 12. LESSON LOGS (post-lesson completion records)
CREATE TABLE public.lesson_logs (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    booking_id UUID NOT NULL REFERENCES public.bookings(id) ON DELETE CASCADE,
    instructor_id UUID NOT NULL REFERENCES public.instructor_profiles(id) ON DELETE CASCADE,
    client_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    swimmer_id UUID NOT NULL REFERENCES public.swimmers(id) ON DELETE CASCADE,
    status booking_status NOT NULL,
    started_at TIMESTAMPTZ,
    ended_at TIMESTAMPTZ,
    duration_minutes INT,
    skills_covered TEXT[],
    progress_notes TEXT,
    next_focus TEXT,
    instructor_pay_cents INT,
    mileage_miles DECIMAL(6,2),
    mileage_pay_cents INT,
    weather_flag BOOLEAN DEFAULT FALSE,
    safety_incident BOOLEAN DEFAULT FALSE,
    incident_notes TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- =============================================================================
-- INDEXES
-- =============================================================================

CREATE INDEX idx_profiles_role ON public.profiles(role);
CREATE INDEX idx_client_credits_client ON public.client_credits(client_id);
CREATE INDEX idx_client_credits_active ON public.client_credits(client_id, is_active) WHERE is_active = TRUE;
CREATE INDEX idx_bookings_client ON public.bookings(client_id);
CREATE INDEX idx_bookings_instructor ON public.bookings(instructor_id);
CREATE INDEX idx_bookings_status ON public.bookings(status);
CREATE INDEX idx_bookings_scheduled ON public.bookings(scheduled_start);
CREATE INDEX idx_bookings_zone_date ON public.bookings(zone_id, scheduled_start);
CREATE INDEX idx_lesson_logs_booking ON public.lesson_logs(booking_id);
CREATE INDEX idx_lesson_logs_instructor_date ON public.lesson_logs(instructor_id, created_at);
CREATE INDEX idx_swimmers_client ON public.swimmers(client_id);
CREATE INDEX idx_addresses_client ON public.client_addresses(client_id);
CREATE INDEX idx_credentials_instructor ON public.instructor_credentials(instructor_id);
CREATE INDEX idx_site_media_slot ON public.site_media(slot);

-- =============================================================================
-- TRIGGERS: updated_at
-- =============================================================================

CREATE OR REPLACE FUNCTION public.handle_updated_at()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$;

CREATE TRIGGER set_updated_at_profiles BEFORE UPDATE ON public.profiles FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();
CREATE TRIGGER set_updated_at_site_config BEFORE UPDATE ON public.site_config FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();
CREATE TRIGGER set_updated_at_site_media BEFORE UPDATE ON public.site_media FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();
CREATE TRIGGER set_updated_at_zones BEFORE UPDATE ON public.zones FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();
CREATE TRIGGER set_updated_at_packages BEFORE UPDATE ON public.packages FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();
CREATE TRIGGER set_updated_at_client_credits BEFORE UPDATE ON public.client_credits FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();
CREATE TRIGGER set_updated_at_instructor_profiles BEFORE UPDATE ON public.instructor_profiles FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();
CREATE TRIGGER set_updated_at_instructor_credentials BEFORE UPDATE ON public.instructor_credentials FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();
CREATE TRIGGER set_updated_at_swimmers BEFORE UPDATE ON public.swimmers FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();
CREATE TRIGGER set_updated_at_client_addresses BEFORE UPDATE ON public.client_addresses FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();
CREATE TRIGGER set_updated_at_bookings BEFORE UPDATE ON public.bookings FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();
CREATE TRIGGER set_updated_at_lesson_logs BEFORE UPDATE ON public.lesson_logs FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();

-- =============================================================================
-- TRIGGER: auto-create profile on auth signup
-- =============================================================================

CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER AS $$
BEGIN
    INSERT INTO public.profiles (id, role, full_name, email, phone)
    VALUES (NEW.id, 'client', NEW.raw_user_meta_data->>'full_name', NEW.email, NEW.raw_user_meta_data->>'phone');
    RETURN NEW;
EXCEPTION WHEN unique_violation THEN
    UPDATE public.profiles
    SET full_name = COALESCE(NEW.raw_user_meta_data->>'full_name', profiles.full_name),
        email = COALESCE(NEW.email, profiles.email),
        phone = COALESCE(NEW.raw_user_meta_data->>'phone', profiles.phone)
    WHERE id = NEW.id;
    RETURN NEW;
END;
$$;

CREATE TRIGGER on_auth_user_created
    AFTER INSERT ON auth.users
    FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();
