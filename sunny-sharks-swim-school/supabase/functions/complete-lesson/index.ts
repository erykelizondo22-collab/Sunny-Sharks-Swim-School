import { handleCors } from '../_shared/cors.ts';
import { getSupabaseClient, getServiceRoleClient } from '../_shared/supabase.ts';
import { getAuthContext, requireRole } from '../_shared/auth.ts';
import { successResponse, errorResponse } from '../_shared/response.ts';

Deno.serve(async (req) => {
  const cors = handleCors(req);
  if (cors) return cors;

  try {
    const auth = await getAuthContext(req);
    requireRole(auth, ['instructor']);
    
    const supabase = getSupabaseClient(req);
    const body = await req.json();
    const { bookingId, status, startedAt, endedAt, skillsCovered, progressNotes, nextFocus, mileageMiles, weatherFlag, safetyIncident, incidentNotes } = body;
    
    if (!bookingId || !status || !['completed', 'weather_hold', 'no_show'].includes(status)) {
      return errorResponse('Invalid booking ID or status', 400);
    }
    
    // Verify booking belongs to this instructor and is in valid state
    const { data: booking, error: bookingError } = await supabase
      .from('bookings')
      .select('id, status, client_id, swimmer_id, credit_id, scheduled_start, scheduled_end, instructor_id')
      .eq('id', bookingId)
      .eq('instructor_id', auth.userId)
      .single();
    
    if (bookingError || !booking) return errorResponse('Booking not found', 404);
    if (!['confirmed', 'pending'].includes(booking.status)) {
      return errorResponse('Booking cannot be completed in current state', 400);
    }
    
    // Get instructor pay rates
    const { data: instructor } = await supabase
      .from('instructor_profiles')
      .select('hourly_rate_cents, mileage_rate_cents_per_mile')
      .eq('id', auth.userId)
      .single();
    
    const durationMinutes = startedAt && endedAt
      ? Math.round((new Date(endedAt).getTime() - new Date(startedAt).getTime()) / 60000)
      : Math.round((new Date(booking.scheduled_end).getTime() - new Date(booking.scheduled_start).getTime()) / 60000);
    
    const hourlyRate = instructor?.hourly_rate_cents ?? 3500;
    const mileageRate = instructor?.mileage_rate_cents_per_mile ?? 65;
    const instructorPayCents = Math.round((durationMinutes / 60) * hourlyRate);
    const mileagePayCents = Math.round((mileageMiles ?? 0) * mileageRate);
    
    // Use service role for transactional updates
    const admin = getServiceRoleClient();
    
    // 1. Create lesson log
    const { error: logError } = await admin
      .from('lesson_logs')
      .insert({
        booking_id: bookingId,
        instructor_id: auth.userId,
        client_id: booking.client_id,
        swimmer_id: booking.swimmer_id,
        status,
        started_at: startedAt ?? booking.scheduled_start,
        ended_at: endedAt ?? booking.scheduled_end,
        duration_minutes: durationMinutes,
        skills_covered: skillsCovered ?? [],
        progress_notes: progressNotes,
        next_focus: nextFocus,
        instructor_pay_cents: instructorPayCents,
        mileage_miles: mileageMiles ?? 0,
        mileage_pay_cents: mileagePayCents,
        weather_flag: weatherFlag ?? false,
        safety_incident: safetyIncident ?? false,
        incident_notes: incidentNotes,
      });
    
    if (logError) throw logError;
    
    // 2. Update booking status
    const newBookingStatus = status === 'completed' ? 'completed' : status;
    const { error: bookingUpdateError } = await admin
      .from('bookings')
      .update({ 
        status: newBookingStatus,
        actual_start: startedAt ?? booking.scheduled_start,
        actual_end: endedAt ?? booking.scheduled_end,
      })
      .eq('id', bookingId);
    
    if (bookingUpdateError) throw bookingUpdateError;
    
    // 3. Decrement credit if completed (not weather_hold/no_show)
    if (status === 'completed') {
      const { error: creditError } = await admin.rpc('decrement_credit', { credit_id: booking.credit_id });
      if (creditError) throw creditError;
    }
    
    return successResponse({ 
      lessonLogId: 'created',
      instructorPayCents,
      mileagePayCents,
      durationMinutes,
    });
  } catch (err) {
    return errorResponse(err.message, 500);
  }
});
