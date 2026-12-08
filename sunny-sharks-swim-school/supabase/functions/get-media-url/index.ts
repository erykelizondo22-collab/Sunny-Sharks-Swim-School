import { handleCors } from '../_shared/cors.ts';
import { getSupabaseClient } from '../_shared/supabase.ts';
import { successResponse, errorResponse } from '../_shared/response.ts';

Deno.serve(async (req) => {
  const cors = handleCors(req);
  if (cors) return cors;

  try {
    const supabase = getSupabaseClient(req);
    const url = new URL(req.url);
    const slot = url.searchParams.get('slot');
    
    if (!slot) return errorResponse('Slot required', 400);
    
    // Get media record
    const { data: media, error } = await supabase
      .from('site_media')
      .select('storage_path')
      .eq('slot', slot)
      .eq('is_active', true)
      .single();
    
    if (error || !media) return errorResponse('Media not found', 404);
    
    // Generate signed URL (1 hour expiry)
    const { data: signedUrl, error: urlError } = await supabase.storage
      .from('site-media')
      .createSignedUrl(media.storage_path, 3600);
    
    if (urlError) throw urlError;
    
    return successResponse({ url: signedUrl.signedUrl });
  } catch (err) {
    return errorResponse(err.message, 500);
  }
});
