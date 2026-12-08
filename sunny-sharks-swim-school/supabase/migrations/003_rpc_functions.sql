-- =============================================================================
-- SPRINT 1: Helper RPC Functions
-- =============================================================================

-- Decrement credit remaining_lessons atomically
CREATE OR REPLACE FUNCTION public.decrement_credit(credit_id UUID)
RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER AS $$
BEGIN
    UPDATE public.client_credits
    SET remaining_lessons = remaining_lessons - 1,
        updated_at = NOW()
    WHERE id = credit_id
      AND remaining_lessons > 0
      AND is_active = TRUE;
    
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Credit not found, exhausted, or inactive';
    END IF;
END;
$$;

-- Get instructor availability for a date range
CREATE OR REPLACE FUNCTION public.get_instructor_availability(
    p_instructor_id UUID,
    p_start_date DATE,
    p_end_date DATE
)
RETURNS TABLE (
    date DATE,
    booked_minutes INT,
    max_minutes INT,
    available BOOLEAN
) LANGUAGE plpgsql SECURITY DEFINER AS $$
BEGIN
    RETURN QUERY
    SELECT 
        d::DATE AS date,
        COALESCE(SUM(EXTRACT(EPOCH FROM (b.scheduled_end - b.scheduled_start)) / 60), 0)::INT AS booked_minutes,
        ip.max_daily_lessons * 60 AS max_minutes, -- assuming 60 min per lesson avg
        (COALESCE(SUM(EXTRACT(EPOCH FROM (b.scheduled_end - b.scheduled_start)) / 60), 0) < (ip.max_daily_lessons * 60)) AS available
    FROM generate_series(p_start_date, p_end_date, '1 day') d
    LEFT JOIN public.bookings b
        ON b.instructor_id = p_instructor_id
        AND b.scheduled_start::DATE = d::DATE
        AND b.status IN ('pending', 'confirmed')
    CROSS JOIN public.instructor_profiles ip
    WHERE ip.id = p_instructor_id
    GROUP BY d, ip.max_daily_lessons
    ORDER BY d;
END;
$$;

-- Check if instructor can take booking at time (with buffer)
CREATE OR REPLACE FUNCTION public.can_instructor_take_booking(
    p_instructor_id UUID,
    p_start TIMESTAMPTZ,
    p_end TIMESTAMPTZ,
    p_exclude_booking_id UUID DEFAULT NULL
)
RETURNS BOOLEAN LANGUAGE plpgsql SECURITY DEFINER AS $$
DECLARE
    v_buffer INT;
    v_max_daily INT;
    v_conflict_count INT;
    v_day_bookings INT;
BEGIN
    SELECT buffer_minutes, max_daily_lessons
    INTO v_buffer, v_max_daily
    FROM public.instructor_profiles
    WHERE id = p_instructor_id;
    
    IF v_buffer IS NULL THEN RETURN FALSE; END IF;
    
    -- Check buffer conflicts
    SELECT COUNT(*)
    INTO v_conflict_count
    FROM public.bookings
    WHERE instructor_id = p_instructor_id
      AND id IS DISTINCT FROM p_exclude_booking_id
      AND status IN ('pending', 'confirmed')
      AND scheduled_start < p_end + (v_buffer || ' minutes')::INTERVAL
      AND scheduled_end > p_start - (v_buffer || ' minutes')::INTERVAL;
    
    IF v_conflict_count > 0 THEN RETURN FALSE; END IF;
    
    -- Check daily limit
    SELECT COUNT(*)
    INTO v_day_bookings
    FROM public.bookings
    WHERE instructor_id = p_instructor_id
      AND id IS DISTINCT FROM p_exclude_booking_id
      AND status IN ('pending', 'confirmed')
      AND scheduled_start::DATE = p_start::DATE;
    
    IF v_day_bookings >= v_max_daily THEN RETURN FALSE; END IF;
    
    RETURN TRUE;
END;
$$;

-- Get client dashboard summary (for client portal)
CREATE OR REPLACE FUNCTION public.get_client_dashboard(p_client_id UUID)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER AS $$
DECLARE
    v_result JSONB;
BEGIN
    SELECT jsonb_build_object(
        'credits', (
            SELECT jsonb_agg(jsonb_build_object(
                'id', cc.id,
                'packageName', p.name,
                'totalLessons', cc.total_lessons,
                'remainingLessons', cc.remaining_lessons,
                'purchasedAt', cc.purchased_at,
                'expiresAt', cc.expires_at
            ))
            FROM public.client_credits cc
            JOIN public.packages p ON p.id = cc.package_id
            WHERE cc.client_id = p_client_id
              AND cc.is_active = TRUE
              AND cc.remaining_lessons > 0
        ),
        'upcomingBookings', (
            SELECT jsonb_agg(jsonb_build_object(
                'id', b.id,
                'status', b.status,
                'scheduledStart', b.scheduled_start,
                'scheduledEnd', b.scheduled_end,
                'swimmer', jsonb_build_object('nickname', s.nickname, 'skillLevel', s.skill_level),
                'instructor', jsonb_build_object('fullName', ip.full_name),
                'address', jsonb_build_object('label', ca.label, 'city', ca.city, 'gateCode', ca.gate_code)
            ))
            FROM public.bookings b
            JOIN public.swimmers s ON s.id = b.swimmer_id
            LEFT JOIN public.instructor_profiles ip ON ip.id = b.instructor_id
            LEFT JOIN public.client_addresses ca ON ca.id = b.address_id
            WHERE b.client_id = p_client_id
              AND b.status IN ('pending', 'confirmed')
              AND b.scheduled_start >= NOW()
            ORDER BY b.scheduled_start
        ),
        'swimmers', (
            SELECT jsonb_agg(jsonb_build_object(
                'id', s.id,
                'nickname', s.nickname,
                'ageGroup', s.age_group,
                'skillLevel', s.skill_level,
                'comfortNotes', s.comfort_notes
            ))
            FROM public.swimmers s
            WHERE s.client_id = p_client_id
              AND s.is_active = TRUE
        ),
        'recentLogs', (
            SELECT jsonb_agg(jsonb_build_object(
                'id', ll.id,
                'status', ll.status,
                'date', ll.started_at,
                'durationMinutes', ll.duration_minutes,
                'skillsCovered', ll.skills_covered,
                'progressNotes', ll.progress_notes,
                'nextFocus', ll.next_focus
            ))
            FROM public.lesson_logs ll
            WHERE ll.client_id = p_client_id
            ORDER BY ll.created_at DESC
            LIMIT 10
        )
    ) INTO v_result;
    
    RETURN v_result;
END;
$$;

-- Get instructor schedule for date
CREATE OR REPLACE FUNCTION public.get_instructor_schedule(p_instructor_id UUID, p_date DATE)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER AS $$
DECLARE
    v_result JSONB;
BEGIN
    SELECT jsonb_build_object(
        'date', p_date,
        'instructor', (
            SELECT jsonb_build_object(
                'serviceZones', ip.service_zones,
                'bufferMinutes', ip.buffer_minutes,
                'maxDailyLessons', ip.max_daily_lessons
            )
            FROM public.instructor_profiles ip
            WHERE ip.id = p_instructor_id
        ),
        'schedule', (
            SELECT jsonb_agg(jsonb_build_object(
                'id', b.id,
                'status', b.status,
                'startTime', b.scheduled_start,
                'endTime', b.scheduled_end,
                'notes', b.notes,
                'swimmer', jsonb_build_object('nickname', s.nickname, 'skillLevel', s.skill_level, 'ageGroup', s.age_group),
                'address', jsonb_build_object(
                    'label', ca.label,
                    'addressLine1', ca.address_line1,
                    'addressLine2', ca.address_line2,
                    'city', ca.city,
                    'zipCode', ca.zip_code,
                    'gateCode', ca.gate_code,
                    'parkingNotes', ca.parking_notes,
                    'poolType', ca.pool_type
                ),
                'creditRemaining', cc.remaining_lessons
            ))
            FROM public.bookings b
            JOIN public.swimmers s ON s.id = b.swimmer_id
            LEFT JOIN public.client_addresses ca ON ca.id = b.address_id
            LEFT JOIN public.client_credits cc ON cc.id = b.credit_id
            WHERE b.instructor_id = p_instructor_id
              AND b.scheduled_start::DATE = p_date
            ORDER BY b.scheduled_start
        ),
        'alerts', jsonb_build_object(
            'expiringCredentials', (
                SELECT jsonb_agg(jsonb_build_object('type', ic.type, 'expiryDate', ic.expiry_date))
                FROM public.instructor_credentials ic
                WHERE ic.instructor_id = p_instructor_id
                  AND ic.expiry_date BETWEEN CURRENT_DATE AND CURRENT_DATE + INTERVAL '30 days'
            ),
            'expiredCredentials', (
                SELECT jsonb_agg(jsonb_build_object('type', ic.type, 'expiryDate', ic.expiry_date))
                FROM public.instructor_credentials ic
                WHERE ic.instructor_id = p_instructor_id
                  AND ic.expiry_date < CURRENT_DATE
            )
        )
    ) INTO v_result;
    
    RETURN v_result;
END;
$$;
