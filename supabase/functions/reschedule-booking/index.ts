import { handleCors } from '../_shared/cors.ts';
import { getSupabaseClient } from '../_shared/supabase.ts';
import { getAuthContext, requireRole } from '../_shared/auth.ts';
import { successResponse, errorResponse, errorFrom } from '../_shared/response.ts';

Deno.serve(async (req) => {
  const cors = handleCors(req);
  if (cors) return cors;

  try {
    const auth = requireRole(await getAuthContext(req), ['client']);
    const supabase = getSupabaseClient(req);

    const { bookingId, newStartTime, newEndTime } = await req.json();
    if (!bookingId || !newStartTime || !newEndTime) {
      return errorResponse('Missing required fields', 400);
    }

    const newStart = new Date(newStartTime);
    const newEnd = new Date(newEndTime);
    if (isNaN(newStart.getTime()) || isNaN(newEnd.getTime()) || newEnd <= newStart) {
      return errorResponse('Invalid start/end time', 400);
    }

    const { data: booking, error: bookingError } = await supabase
      .from('bookings')
      .select('id, status, scheduled_start, instructor_id')
      .eq('id', bookingId)
      .eq('client_id', auth.userId)
      .maybeSingle();
    if (bookingError) throw bookingError;
    if (!booking) return errorResponse('Booking not found', 404);
    if (!['pending', 'confirmed'].includes(booking.status)) {
      return errorResponse('Booking cannot be rescheduled', 400);
    }

    // Cutoff policy (hours before the lesson), from site_config.policies
    const { data: policies } = await supabase
      .from('site_config')
      .select('value')
      .eq('key', 'policies')
      .maybeSingle();
    const cutoffHours = Number(policies?.value?.reschedule_cutoff_hours ?? 24);
    const cutoffTime = new Date(booking.scheduled_start).getTime() - cutoffHours * 3600 * 1000;
    if (Date.now() > cutoffTime) {
      return errorResponse(
        `Lessons can be rescheduled up to ${cutoffHours} hours before the start time. Please contact us.`,
        400
      );
    }
    if (newStart.getTime() < Date.now() + cutoffHours * 3600 * 1000) {
      return errorResponse(`New time must be at least ${cutoffHours} hours from now`, 400);
    }

    // Instructor availability (SQL function sees all bookings; RLS would hide them from the client)
    if (booking.instructor_id) {
      const { data: ok, error: rpcError } = await supabase.rpc('can_instructor_take_booking', {
        p_instructor_id: booking.instructor_id,
        p_start: newStart.toISOString(),
        p_end: newEnd.toISOString(),
        p_exclude_booking_id: booking.id,
      });
      if (rpcError) throw rpcError;
      if (!ok) return errorResponse('Instructor not available at selected time', 409);
    }

    // reschedule_count / last_rescheduled_at are maintained by a database trigger
    const { error: updateError } = await supabase
      .from('bookings')
      .update({ scheduled_start: newStart.toISOString(), scheduled_end: newEnd.toISOString() })
      .eq('id', booking.id);
    if (updateError) throw updateError;

    return successResponse({ rescheduled: true });
  } catch (err) {
    return errorFrom(err);
  }
});
