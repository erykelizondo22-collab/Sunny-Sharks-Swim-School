import { handleCors } from '../_shared/cors.ts';
import { getSupabaseClient } from '../_shared/supabase.ts';
import { getAuthContext, requireRole } from '../_shared/auth.ts';
import { successResponse, errorResponse, errorFrom } from '../_shared/response.ts';

Deno.serve(async (req) => {
  const cors = handleCors(req);
  if (cors) return cors;

  try {
    requireRole(await getAuthContext(req), ['owner']);
    const supabase = getSupabaseClient(req);
    const { action, bookingId, instructorId, scheduledStart, scheduledEnd } = await req.json();

    // Conflicts, weekly/monthly hours and the daily cap are checked in SQL (Eastern-time aware)
    const canTake = async (instId: string, start: string, end: string, excludeId: string) => {
      const { data, error } = await supabase.rpc('can_instructor_take_booking', {
        p_instructor_id: instId,
        p_start: start,
        p_end: end,
        p_exclude_booking_id: excludeId,
      });
      if (error) throw error;
      return Boolean(data);
    };

    if (action === 'assign') {
      if (!bookingId || !instructorId) return errorResponse('bookingId and instructorId required', 400);
      // place_booking checks the owner, the instructor's hours/conflicts/daily limit, and (for a client window) that the time is inside it
      const { error } = await supabase.rpc('place_booking', {
        p_booking: bookingId,
        p_instructor: instructorId,
        p_start: scheduledStart ?? null,
        p_end: scheduledEnd ?? null,
      });
      if (error) return errorResponse(error.message, 409);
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
      const { data: pending, error: pErr } = await supabase
        .from('bookings')
        .select('id, scheduled_start, scheduled_end, credit:client_credits(instructor_id)')
        .is('instructor_id', null)
        .eq('status', 'pending')
        .eq('time_pending', false)   // lessons waiting for an exact time are placed from the Routes planner
        .order('scheduled_start');
      if (pErr) throw pErr;

      const { data: instructors, error: iErr } = await supabase
        .from('instructor_profiles')
        .select('id')
        .eq('is_active', true);
      if (iErr) throw iErr;

      // Simple greedy assignment. A package's own instructor is tried first so each child stays with one instructor.
      let assigned = 0;
      for (const booking of pending ?? []) {
        const usual = (booking as { credit?: { instructor_id?: string | null } | null }).credit?.instructor_id ?? null;
        const ordered = [...(instructors ?? [])].sort((a, b) => Number(b.id === usual) - Number(a.id === usual));
        for (const instructor of ordered) {
          if (!(await canTake(instructor.id, booking.scheduled_start, booking.scheduled_end, booking.id))) continue;

          const { error } = await supabase
            .from('bookings')
            .update({ instructor_id: instructor.id, status: 'confirmed' })
            .eq('id', booking.id);
          if (error) throw error;
          assigned++;
          break;
        }
      }
      return successResponse({ assigned });
    }

    return errorResponse('Invalid action', 400);
  } catch (err) {
    return errorFrom(err);
  }
});
