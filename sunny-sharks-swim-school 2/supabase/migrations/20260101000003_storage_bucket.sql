-- =============================================================================
-- Make sure the public image bucket exists and the owner can upload to it.
-- Safe to re-run. If the INSERT below fails with a permissions error, create the
-- bucket by hand: Dashboard > Storage > New bucket > name "site-media" > Public.
-- (Photo uploads fail with "Bucket not found" until this bucket exists.)
-- =============================================================================
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES ('site-media', 'site-media', TRUE, 10485760, ARRAY['image/jpeg', 'image/png', 'image/webp', 'image/gif'])
ON CONFLICT (id) DO UPDATE
  SET public = TRUE, file_size_limit = EXCLUDED.file_size_limit, allowed_mime_types = EXCLUDED.allowed_mime_types;

DROP POLICY IF EXISTS "site_media_owner_write" ON storage.objects;
CREATE POLICY "site_media_owner_write" ON storage.objects FOR ALL TO authenticated
  USING (bucket_id = 'site-media' AND public.is_owner())
  WITH CHECK (bucket_id = 'site-media' AND public.is_owner());

DROP POLICY IF EXISTS "site_media_public_read" ON storage.objects;
CREATE POLICY "site_media_public_read" ON storage.objects FOR SELECT TO anon, authenticated
  USING (bucket_id = 'site-media');
