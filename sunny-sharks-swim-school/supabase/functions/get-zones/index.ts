import { handleCors } from '../_shared/cors.ts';
import { getSupabaseClient } from '../_shared/supabase.ts';
import { successResponse, errorResponse } from '../_shared/response.ts';

Deno.serve(async (req) => {
  const cors = handleCors(req);
  if (cors) return cors;

  try {
    const supabase = getSupabaseClient(req);
    
    const { data, error } = await supabase
      .from('zones')
      .select('id, name, display_name, city, zip_codes')
      .eq('is_active', true)
      .order('display_name');
    
    if (error) throw error;
    
    return successResponse(data);
  } catch (err) {
    return errorResponse(err.message, 500);
  }
});
