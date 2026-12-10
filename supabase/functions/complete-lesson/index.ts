import { handleCors } from '../_shared/cors.ts';
import { getServiceRoleClient } from '../_shared/supabase.ts';
import { getAuthContext, requireRole } from '../_shared/auth.ts';
import { successResponse, errorResponse, errorFrom } from '../_shared/response.ts';

Deno.serve(async (req) => {
  const cors = handleCors(req);
  if (cors) return cors;

  try {
    const auth = requireRole(await getAuthContext(req), ['instructor']);
    const body = await req.json();
    const {
      bookingId, status, startedAt, endedAt, skillsCovered, progressNotes,
      nextFocus, mileageMiles, weatherFlag, safetyIncident, incidentNotes,
    } = body;

    if (!bookingId || !['completed', 'weather_hold', 'no_show'].includes(status)) {
      return errorResponse('Invalid booking ID or status', 400);
    }

    // One database transaction: log + booking status + credit decrement.
    // The SQL function re-checks that the booking belongs to this instructor.
    const admin = getServiceRoleClient();
    const { data, error } = await admin.rpc('complete_lesson', {
      p_booking_id: bookingId,
      p_instructor_id: auth.userId,
      p_status: status,
      p_started_at: startedAt ?? null,
      p_ended_at: endedAt ?? null,
      p_skills: skillsCovered ?? [],
      p_progress_notes: progressNotes ?? null,
      p_next_focus: nextFocus ?? null,
      p_mileage_miles: mileageMiles ?? 0,
      p_weather_flag: weatherFlag ?? false,
      p_safety_incident: safetyIncident ?? false,
      p_incident_notes: incidentNotes ?? null,
    });
    if (error) throw error;

    return successResponse(data);
  } catch (err) {
    return errorFrom(err);
  }
});
