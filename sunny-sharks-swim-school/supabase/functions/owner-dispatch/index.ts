import { handleCors } from '../_shared/cors.ts';
import { getSupabaseClient } from '../_shared/supabase.ts';
import { getAuthContext, requireRole } from '../_shared/auth.ts';
import { successResponse, errorResponse } from '../_shared/response.ts';

Deno.serve(async (req) => {
  const cors = handleCors(req);
  if (cors) return cors;

  try {
    const auth = await getAuthContext(req);
    requireRole(auth, ['owner']);
    
    const supabase = getSupabaseClient(req);
    const body = await req.json();
    const { action, bookingId, instructorId, scheduledStart, scheduledEnd, zoneId } = body;
    
    if (action === 'assign') {
      // Assign booking to instructor
      if (!bookingId || !instructorId || !scheduledStart || !scheduledEnd) {
        return errorResponse('Missing required fields', 400);
      }
      
      // Verify instructor serves this zone and has capacity
      const { data: instructor } = await supabase
        .from('instructor_profiles')
        .select('service_zones, buffer_minutes, max_daily_lessons')
        .eq('id', instructorId)
        .single();
      
      if (!instructor) return errorResponse('Instructor not found', 404);
      
      const { data: booking } = await supabase
        .from('bookings')
        .select('zone_id, address_id')
        .eq('id', bookingId)
        .single();
      
      if (!booking) return errorResponse('Booking not found', 404);
      if (!instructor.service_zones.includes(booking.zone_id)) {
        return errorResponse('Instructor does not serve this zone', 400);
      }
      
      // Check daily capacity and buffer
      const dayStart = new Date(scheduledStart).toISOString().split('T')[0];
      const { data: existingBookings } = await supabase
        .from('bookings')
        .select('scheduled_start, scheduled_end')
        .eq('instructor_id', instructorId)
        .gte('scheduled_start', `${dayStart}T00:00:00`)
        .lte('scheduled_start', `${dayStart}T23:59:59`)
        .in('status', ['pending', 'confirmed']);
      
      const bufferMs = (instructor.buffer_minutes ?? 15) * 60 * 1000;
      const newStart = new Date(scheduledStart).getTime();
      const newEnd = new Date(scheduledEnd).getTime();
      
      const hasConflict = existingBookings?.some(b => {
        const existingStart = new Date(b.scheduled_start).getTime();
        const existingEnd = new Date(b.scheduled_end).getTime();
        return newStart < existingEnd + bufferMs && newEnd > existingStart - bufferMs;
      }) ?? false;
      
      if (hasConflict) return errorResponse('Schedule conflict with buffer', 409);
      if ((existingBookings?.length ?? 0) >= (instructor.max_daily_lessons ?? 6)) {
        return errorResponse('Instructor at max daily lessons', 400);
      }
      
      const { error } = await supabase
        .from('bookings')
        .update({ instructor_id: instructorId, scheduled_start: scheduledStart, scheduled_end: scheduledEnd, status: 'confirmed' })
        .eq('id', bookingId);
      
      if (error) throw error;
      return successResponse({ assigned: true });
    }
    
    if (action === 'unassign') {
      if (!bookingId) return errorResponse('Booking ID required', 400);
      
      const { error } = await supabase
        .from('bookings')
        .update({ instructor_id: null, status: 'pending' })
        .eq('id', bookingId);
      
      if (error) throw error;
      return successResponse({ unassigned: true });
    }
    
    if (action === 'optimize') {
      // Auto-assign pending bookings to best-fit instructors
      const { data: pendingBookings } = await supabase
        .from('bookings')
        .select('id, zone_id, scheduled_start, scheduled_end')
        .is('instructor_id', null)
        .eq('status', 'pending')
        .order('scheduled_start');
      
      const { data: instructors } = await supabase
        .from('instructor_profiles')
        .select('id, service_zones, buffer_minutes, max_daily_lessons')
        .eq('is_active', true);
      
      // Simple greedy assignment (can be enhanced with OR-Tools later)
      let assigned = 0;
      for (const booking of pendingBookings ?? []) {
        const dayStart = new Date(booking.scheduled_start).toISOString().split('T')[0];
        
        for (const instructor of instructors ?? []) {
          if (!instructor.service_zones.includes(booking.zone_id)) continue;
          
          const { data: existing } = await supabase
            .from('bookings')
            .select('scheduled_start, scheduled_end')
            .eq('instructor_id', instructor.id)
            .gte('scheduled_start', `${dayStart}T00:00:00`)
            .lte('scheduled_start', `${dayStart}T23:59:59`)
            .in('status', ['pending', 'confirmed']);
          
          const bufferMs = (instructor.buffer_minutes ?? 15) * 60 * 1000;
          const newStart = new Date(booking.scheduled_start).getTime();
          const newEnd = new Date(booking.scheduled_end).getTime();
          
          const hasConflict = existing?.some(b => {
            const existingStart = new Date(b.scheduled_start).getTime();
            const existingEnd = new Date(b.scheduled_end).getTime();
            return newStart < existingEnd + bufferMs && newEnd > existingStart - bufferMs;
          }) ?? false;
          
          if (!hasConflict && (existing?.length ?? 0) < (instructor.max_daily_lessons ?? 6)) {
            await supabase
              .from('bookings')
              .update({ instructor_id: instructor.id, status: 'confirmed' })
              .eq('id', booking.id);
            assigned++;
            break;
          }
        }
      }
      
      return successResponse({ assigned });
    }
    
    return errorResponse('Invalid action', 400);
  } catch (err) {
    return errorResponse(err.message, 500);
  }
});
