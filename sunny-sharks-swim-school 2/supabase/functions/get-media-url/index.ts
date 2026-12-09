import { handleCors } from '../_shared/cors.ts';
import { getSupabaseClient, getServiceRoleClient } from '../_shared/supabase.ts';
import { successResponse, errorResponse, errorFrom } from '../_shared/response.ts';

Deno.serve(async (req) => {
  const cors = handleCors(req);
  if (cors) return cors;

  try {
    const slot = new URL(req.url).searchParams.get('slot');
    if (!slot) return errorResponse('Slot required', 400);

    // Only active records are publicly readable (RLS)
    const supabase = getSupabaseClient(req);
    const { data: media, error } = await supabase
      .from('site_media')
      .select('storage_path')
      .eq('slot', slot)
      .eq('is_active', true)
      .maybeSingle();
    if (error) throw error;
    if (!media) return errorResponse('Media not found', 404);

    // Sign with the service role so this works whether the bucket is public or private
    const admin = getServiceRoleClient();
    const { data: signed, error: urlError } = await admin.storage
      .from('site-media')
      .createSignedUrl(media.storage_path, 3600);
    if (urlError) throw urlError;

    return successResponse({ url: signed.signedUrl });
  } catch (err) {
    return errorFrom(err);
  }
});
