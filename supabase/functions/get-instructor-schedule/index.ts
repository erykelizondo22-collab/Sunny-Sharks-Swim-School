import { handleCors } from '../_shared/cors.ts';
import { getSupabaseClient } from '../_shared/supabase.ts';
import { getAuthContext, requireRole } from '../_shared/auth.ts';
import { successResponse, errorResponse, errorFrom } from '../_shared/response.ts';

Deno.serve(async (req) => {
  const cors = handleCors(req);
  if (cors) return cors;

  try {
    const auth = requireRole(await getAuthContext(req), ['instructor']);
    const supabase = getSupabaseClient(req);

    const today = new Date().toLocaleDateString('en-CA', { timeZone: 'America/New_York' });
    const date = new URL(req.url).searchParams.get('date') ?? today;
    if (!/^\d{4}-\d{2}-\d{2}$/.test(date)) return errorResponse('date must be YYYY-MM-DD', 400);

    const { data, error } = await supabase.rpc('get_instructor_schedule', {
      p_instructor_id: auth.userId,
      p_date: date,
    });
    if (error) throw error;

    return successResponse(data);
  } catch (err) {
    return errorFrom(err);
  }
});
