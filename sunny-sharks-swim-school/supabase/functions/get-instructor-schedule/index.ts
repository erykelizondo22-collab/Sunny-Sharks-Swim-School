import { handleCors } from '../_shared/cors.ts';
import { getSupabaseClient } from '../_shared/supabase.ts';
import { getAuthContext, requireRole } from '../_shared/auth.ts';
import { successResponse, errorResponse } from '../_shared/response.ts';

Deno.serve(async (req) => {
  const cors = handleCors(req);
  if (cors) return cors;

  try {
    const auth = await getAuthContext(req);
    requireRole(auth, ['instructor']);
    
    const supabase = getSupabaseClient(req);
    const url = new URL(req.url);
    const date = url.searchParams.get('date') ?? new Date().toISOString().split('T')[0];
    const startOfDay = `${date}T00:00:00`;
    const endOfDay = `${date}T23:59:59`;
    
    // Get instructor profile with zones
    const { data: instructor, error: instError } = await supabase
      .from('instructor_profiles')
      .select('id, service_zones, buffer_minutes, max_daily_lessons')
      .eq('id', auth.userId)
      .single();
    
    if (instError) throw instError;
    
    // Get bookings for this instructor on this date
    const { data: bookings, error: bookingsError } = await supabase
      .from('bookings')
      .select(`
        id,
        status,
        scheduled_start,
        scheduled_end,
        notes,
        swimmers:swnickname, skill_level, age_group),
        client_addresses:address_id (label, address_line1, address_line2, city, zip_code, gate_code, parking_notes, pool_type),
        client_credits:credit_id (remaining_lessons)
      `)
      .eq('instructor_id', auth.userId)
      .gte('scheduled_start', startOfDay)
      .lte('scheduled_start', endOfDay)
      .order('scheduled_start');
    
    if (bookingsError) throw bookingsError;
    
    // Get credentials expiry warnings
    const { data: credentials } = await supabase
      .from('instructor_credentials')
      .select('type, expiry_date')
      .eq('instructor_id', auth.userId);
    
    const expiringSoon = credentials?.filter(c => {
      const daysUntilExpiry = (new Date(c.expiry_date).getTime() - Date.now()) / (1000 * 60 * 60 * 24);
      return daysUntilExpiry <= 30 && daysUntilExpiry > 0;
    }) ?? [];
    
    const expired = credentials?.filter(c => {
      const daysUntilExpiry = (new Date(c.expiry_date).getTime() - Date.now()) / (1000 * 60 * 60 * 24);
      return daysUntilExpiry <= 0;
    }) ?? [];
    
    return successResponse({
      date,
      instructor: {
        serviceZones: instructor.service_zones,
        bufferMinutes: instructor.buffer_minutes,
        maxDailyLessons: instructor.max_daily_lessons,
      },
      schedule: bookings?.map(b => ({
        id: b.id,
        status: b.status,
        startTime: b.scheduled_start,
        endTime: b.scheduled_end,
        notes: b.notes,
        swimmer: b.swimmers,
        address: b.client_addresses,
        creditRemaining: b.client_credits?.remaining_lessons,
      })) ?? [],
      alerts: {
        expiringCredentials: expiringSoon,
        expiredCredentials: expired,
      },
    });
  } catch (err) {
    return errorResponse(err.message, 500);
  }
});
