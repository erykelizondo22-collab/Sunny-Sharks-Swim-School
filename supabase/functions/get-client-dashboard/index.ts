import { handleCors } from '../_shared/cors.ts';
import { getSupabaseClient } from '../_shared/supabase.ts';
import { getAuthContext, requireRole } from '../_shared/auth.ts';
import { successResponse, errorFrom } from '../_shared/response.ts';

Deno.serve(async (req) => {
  const cors = handleCors(req);
  if (cors) return cors;

  try {
    const auth = requireRole(await getAuthContext(req), ['client']);
    const supabase = getSupabaseClient(req);

    // One SQL function builds the whole payload (see migrations)
    const { data, error } = await supabase.rpc('get_client_dashboard', { p_client_id: auth.userId });
    if (error) throw error;

    return successResponse(data);
  } catch (err) {
    return errorFrom(err);
  }
});
