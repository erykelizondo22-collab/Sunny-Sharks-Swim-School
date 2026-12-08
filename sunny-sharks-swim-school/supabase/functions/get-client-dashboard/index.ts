import { handleCors } from '../_shared/cors.ts';
import { getSupabaseClient } from '../_shared/supabase.ts';
import { getAuthContext, requireRole } from '../_shared/auth.ts';
import { successResponse, errorResponse } from '../_shared/response.ts';

Deno.serve(async (req) => {
  const cors = handleCors(req);
  if (cors) return cors;

  try {
    const auth = await getAuthContext(req);
    requireRole(auth, ['client']);
    
    const supabase = getSupabaseClient(req);
    
    // Get active credits with package info
    const { data: credits, error: creditsError } = await supabase
      .from('client_credits')
      .select(`
        id,
        total_lessons,
        remaining_lessons,
        purchased_at,
        expires_at,
        packages:package_id (id, name, lesson_count, price_cents)
      `)
      .eq('client_id', auth.userId)
      .eq('is_active', true)
      .gt('remaining_lessons', 0);
    
    if (creditsError) throw creditsError;
    
    // Get upcoming bookings
    const { data: bookings, error: bookingsError } = await supabase
      .from('bookings')
      .select(`
        id,
        status,
        scheduled_start,
        scheduled_end,
        swimmers:swnickname, skill_level),
        instructor_profiles:instructor_id (id, full_name),
        client_addresses:address_id (label, address_line1, city, gate_code)
      `)
      .eq('client_id', auth.userId)
      .in('status', ['pending', 'confirmed'])
      .gte('scheduled_start', new Date().toISOString())
      .order('scheduled_start');
    
    if (bookingsError) throw bookingsError;
    
    // Get swimmers
    const { data: swimmers, error: swimmersError } = await supabase
      .from('swimmers')
      .select('id, nickname, age_group, skill_level, comfort_notes')
      .eq('client_id', auth.userId)
      .eq('is_active', true);
    
    if (swimmersError) throw swimmersError;
    
    // Get recent lesson logs (last 10)
    const { data: logs, error: logsError } = await supabase
      .from('lesson_logs')
      .select(`
        id,
        status,
        started_at,
        ended_at,
        duration_minutes,
        skills_covered,
        progress_notes,
        next_focus,
        swimmers:swnickname)
      `)
      .eq('client_id', auth.userId)
      .order('created_at', { ascending: false })
      .limit(10);
    
    if (logsError) throw logsError;
    
    return successResponse({
      credits: credits?.map(c => ({
        id: c.id,
        packageName: c.packages?.name,
        totalLessons: c.total_lessons,
        remainingLessons: c.remaining_lessons,
        purchasedAt: c.purchased_at,
        expiresAt: c.expires_at,
      })) ?? [],
      upcomingBookings: bookings?.map(b => ({
        id: b.id,
        status: b.status,
        scheduledStart: b.scheduled_start,
        scheduledEnd: b.scheduled_end,
        swimmer: b.swimmers,
        instructor: b.instructor_profiles,
        address: b.client_addresses,
      })) ?? [],
      swimmers: swimmers ?? [],
      recentLogs: logs?.map(l => ({
        id: l.id,
        status: l.status,
        date: l.started_at,
        durationMinutes: l.duration_minutes,
        skillsCovered: l.skills_covered,
        progressNotes: l.progress_notes,
        nextFocus: l.next_focus,
        swimmer: l.swimmers,
      })) ?? [],
    });
  } catch (err) {
    return errorResponse(err.message, 500);
  }
});
