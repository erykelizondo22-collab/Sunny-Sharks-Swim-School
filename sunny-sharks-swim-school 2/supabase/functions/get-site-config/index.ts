import { handleCors } from '../_shared/cors.ts';
import { getSupabaseClient } from '../_shared/supabase.ts';
import { successResponse, errorFrom } from '../_shared/response.ts';

Deno.serve(async (req) => {
  const cors = handleCors(req);
  if (cors) return cors;

  try {
    const supabase = getSupabaseClient(req);
    const { data, error } = await supabase
      .from('site_config')
      .select('key, value')
      .in('key', ['theme', 'packages', 'policies', 'branding', 'layout', 'content']);
    if (error) throw error;

    const config = (data ?? []).reduce((acc, row) => {
      acc[row.key] = row.value;
      return acc;
    }, {} as Record<string, unknown>);

    return successResponse(config);
  } catch (err) {
    return errorFrom(err);
  }
});
