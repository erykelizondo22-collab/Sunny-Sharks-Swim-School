import { handleCors } from '../_shared/cors.ts';
import { getSupabaseClient, getServiceRoleClient } from '../_shared/supabase.ts';
import { getAuthContext, requireRole } from '../_shared/auth.ts';
import { successResponse, errorResponse, errorFrom } from '../_shared/response.ts';

const VALID_SLOTS = ['hero_banner', 'instructor_spotlight', 'gallery_1', 'gallery_2', 'gallery_3', 'about_photo', 'logo', 'favicon']; // note: the owner portal now uploads directly to Storage, so this function is optional
const FOLDERS = [...VALID_SLOTS, 'blocks', 'instructors'];
const MAX_BYTES = 10 * 1024 * 1024;

Deno.serve(async (req) => {
  const cors = handleCors(req);
  if (cors) return cors;

  try {
    const auth = requireRole(await getAuthContext(req), ['owner']);
    const supabase = getSupabaseClient(req);

    const formData = await req.formData();
    const file = formData.get('file') as File | null;
    const folder = formData.get('folder') as string | null;
    const slot = formData.get('slot') as string | null;
    const altText = (formData.get('alt_text') as string | null) ?? null;

    // Folder upload: store the image and return its path (the caller saves the path where it needs it).
    // Uses the service role AFTER the owner check above, so it works even if the Storage RLS policy is missing.
    if (file && folder) {
      if (!FOLDERS.includes(folder)) return errorResponse('Invalid folder', 400);
      if (!file.type.startsWith('image/')) return errorResponse('Only image files are allowed', 400);
      if (file.size > MAX_BYTES) return errorResponse('Image must be 10 MB or smaller', 400);
      const fext = (file.name.split('.').pop() ?? 'jpg').toLowerCase().replace(/[^a-z0-9]/g, '') || 'jpg';
      const fpath = `${folder}/${crypto.randomUUID()}.${fext}`;
      const { error: fErr } = await getServiceRoleClient().storage.from('site-media').upload(fpath, file, { contentType: file.type, upsert: false });
      if (fErr) throw fErr;
      return successResponse({ path: fpath });
    }

    if (!file || !slot) return errorResponse('File and slot required', 400);
    if (!VALID_SLOTS.includes(slot)) return errorResponse('Invalid slot', 400);
    if (!file.type.startsWith('image/')) return errorResponse('Only image files are allowed', 400);
    if (file.size > MAX_BYTES) return errorResponse('Image must be 10 MB or smaller', 400);

    const ext = (file.name.split('.').pop() ?? 'jpg').toLowerCase().replace(/[^a-z0-9]/g, '');
    const storagePath = `${slot}/${crypto.randomUUID()}.${ext || 'jpg'}`;

    // Remember the old file so we can clean it up
    const { data: previous } = await supabase
      .from('site_media')
      .select('storage_path')
      .eq('slot', slot)
      .maybeSingle();

    const { error: uploadError } = await getServiceRoleClient().storage
      .from('site-media')
      .upload(storagePath, file, { contentType: file.type, upsert: false });
    if (uploadError) throw uploadError;

    const { data, error } = await supabase
      .from('site_media')
      .upsert(
        { slot, storage_path: storagePath, alt_text: altText, uploaded_by: auth.userId, is_active: true },
        { onConflict: 'slot' }
      )
      .select()
      .single();
    if (error) throw error;

    if (previous?.storage_path && previous.storage_path !== storagePath) {
      await getServiceRoleClient().storage.from('site-media').remove([previous.storage_path]);
    }

    return successResponse({ media: data });
  } catch (err) {
    return errorFrom(err);
  }
});
