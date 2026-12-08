import { handleCors } from '../_shared/cors.ts';
import { getSupabaseClient } from '../_shared/supabase.ts';
import { getAuthContext, requireRole } from '../_shared/auth.ts';
import { successResponse, errorResponse } from '../_shared/response.ts';

Deno.serve(async (req) => {
  const cors = handleCors(req);
  if (cors) return cors;

  try {
    const auth = await getAuthContext(req);
    requireRole(auth, ['owner']);
    
    const supabase = getSupabaseClient(req);
    const formData = await req.formData();
    const file = formData.get('file') as File;
    const slot = formData.get('slot') as string;
    const altText = formData.get('alt_text') as string;
    
    if (!file || !slot) return errorResponse('File and slot required', 400);
    
    // Validate slot name
    const validSlots = ['hero_banner', 'instructor_spotlight', 'gallery_1', 'gallery_2', 'gallery_3', 'about_photo'];
    if (!validSlots.includes(slot)) return errorResponse('Invalid slot', 400);
    
    // Generate unique storage path
    const ext = file.name.split('.').pop() ?? 'jpg';
    const storagePath = `site-media/${slot}/${crypto.randomUUID()}.${ext}`;
    
    // Upload to private bucket
    const { error: uploadError } = await supabase.storage
      .from('site-media')
      .upload(storagePath, file, { upsert: true });
    
    if (uploadError) throw uploadError;
    
    // Upsert site_media record
    const { data, error } = await supabase
      .from('site_media')
      .upsert({
        slot,
        storage_path: storagePath,
        alt_text: altText,
        uploaded_by: auth.userId,
        is_active: true,
      }, { onConflict: 'slot' })
      .select()
      .single();
    
    if (error) throw error;
    
    return successResponse({ media: data });
  } catch (err) {
    return errorResponse(err.message, 500);
  }
});
