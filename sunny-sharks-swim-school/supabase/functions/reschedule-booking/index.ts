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
    const body = await req.json();
    const { bookingId, newStartTime, newEndTime } = body;
    
    if (!bookingId || !newStartTime || !newEndTime) {
      return errorResponse('Missing required fields', 400);
    }
    
    // Get booking with policy info
    const { data: booking, error: bookingError } = await supabase
      .from('bookings')
      .select('id, status, scheduled_start, reschedule_count, client_id, credit_id')
      .eq('id', bookingId)
      .eq('client_id', auth.userId)
      .single();
    
    if (bookingError || !booking) return errorResponse('Booking not found', 404);
    if (!['pending', 'confirmed'].includes(booking.status)) {
      return errorResponse('Booking cannot be rescheduled', 400);
    }
    
    // Check cutoff (24 hours default, from site_config)
    const { data: policies } = await supabase
      .from('site_config')
      .select('value')
      .eq('key', 'policies')
      .single();
    
    const cutoffHours = policies?.value?.reschedule_cutoff_hours ?? 24;
    const cutoffTime = new Date(booking.scheduled_start).getTime() - cutoffHours * 60 * 60 * 1000;
    
    if (Date.now() > cutoffTime) {
      // Check for weather override
      const { data: weatherOverride } = policies?.value?.weather_override;
      if (!weatherOverride) {
        return errorResponse(`Reschedule cutoff is ${cutoffHours} hours before lesson`, 400);
      }
    }
    
    // Check instructor availability at new time
    const { data: conflicts } = await supabase
      .from('bookings')
      .select('id')
      .eq('instructor_id', booking.instructor_id)
      .in('status', ['pending', 'confirmed'])
      .lt('scheduled_start', newEndTime)
      .gt('scheduled_end', newStartTime);
    
    if (conflicts && conflicts.length > 0) {
      return errorResponse('Instructor not available at selected time', 409);
    }
    
    // Update booking
    const { error: updateError } = await supabase
      .from('bookings')
      .update({
        scheduled_start: newStartTime,
        scheduled_end: newEndTime,
        reschedule_count: booking.reschedule_count + 1,
        last_rescheduled_at: new Date().toISOString(),
      })
      .eq('id', bookingId);
    
    if (updateError) throw updateError;
    
    return successResponse({ rescheduled: true });
  } catch (err) {
    return errorResponse(err.message, 500);
  }
});
