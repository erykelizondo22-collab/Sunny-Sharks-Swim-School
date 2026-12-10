-- =============================================================================
-- FIX: "new row violates row-level security policy" when uploading photos
-- Run this whole file once in Supabase → SQL Editor. Safe to re-run.
-- Replace YOU@EXAMPLE.COM below with the email you log in with.
-- =============================================================================

-- 1) Make your login the owner (new accounts start as 'client'; only owners may upload).
UPDATE public.profiles SET role = 'owner' WHERE lower(email) = lower('YOU@EXAMPLE.COM');

-- 2) Make sure the public image bucket exists.
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES ('site-media', 'site-media', TRUE, 10485760, ARRAY['image/jpeg', 'image/png', 'image/webp', 'image/gif'])
ON CONFLICT (id) DO UPDATE
  SET public = TRUE, file_size_limit = EXCLUDED.file_size_limit, allowed_mime_types = EXCLUDED.allowed_mime_types;

-- 3) Let the owner upload/replace/delete, and let everyone view.
DROP POLICY IF EXISTS "site_media_owner_write" ON storage.objects;
CREATE POLICY "site_media_owner_write" ON storage.objects FOR ALL TO authenticated
  USING (bucket_id = 'site-media' AND public.is_owner())
  WITH CHECK (bucket_id = 'site-media' AND public.is_owner());

DROP POLICY IF EXISTS "site_media_public_read" ON storage.objects;
CREATE POLICY "site_media_public_read" ON storage.objects FOR SELECT TO anon, authenticated
  USING (bucket_id = 'site-media');

-- 4) Check the result: should show role = owner for your email.
SELECT email, role FROM public.profiles WHERE role = 'owner';

-- IF step 3 fails with "must be owner of table objects":
--   Dashboard → Storage → Policies → (site-media) → New policy → "For full customization"
--   Policy name: site_media_owner_write | Allowed operation: ALL | Target roles: authenticated
--   USING and WITH CHECK expression:  bucket_id = 'site-media' AND public.is_owner()
--   (Or just deploy the upload-media function — the site falls back to it automatically.)
