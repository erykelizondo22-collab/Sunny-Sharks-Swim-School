-- Parents share a photo + star rating + note. The owner approves each one before it appears on the About page.
CREATE TABLE IF NOT EXISTS public.photo_reviews (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  client_id    UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  photo_path   TEXT NOT NULL,                 -- private 'review-photos' bucket, folder = client id
  rating       SMALLINT NOT NULL CHECK (rating BETWEEN 1 AND 5),
  caption      TEXT,
  consent      BOOLEAN NOT NULL DEFAULT FALSE, -- parent confirms they may share the photo on the website
  status       TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected')),
  public_path  TEXT,                          -- copy in the public image bucket once approved
  owner_note   TEXT,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  approved_at  TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS photo_reviews_client_idx ON public.photo_reviews (client_id);
ALTER TABLE public.photo_reviews ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "review_owner_all" ON public.photo_reviews;
CREATE POLICY "review_owner_all" ON public.photo_reviews FOR ALL USING (public.is_owner()) WITH CHECK (public.is_owner());
DROP POLICY IF EXISTS "review_client_select" ON public.photo_reviews;
CREATE POLICY "review_client_select" ON public.photo_reviews FOR SELECT USING (client_id = auth.uid());
DROP POLICY IF EXISTS "review_client_insert" ON public.photo_reviews;
CREATE POLICY "review_client_insert" ON public.photo_reviews FOR INSERT WITH CHECK (client_id = auth.uid() AND public.current_user_role() = 'client');
DROP POLICY IF EXISTS "review_client_delete" ON public.photo_reviews;
CREATE POLICY "review_client_delete" ON public.photo_reviews FOR DELETE USING (client_id = auth.uid() AND status <> 'approved');
GRANT SELECT, INSERT, DELETE ON public.photo_reviews TO authenticated;

CREATE OR REPLACE FUNCTION public.guard_photo_review_insert() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NOT NULL AND NOT public.is_owner() THEN
    NEW.status := 'pending'; NEW.public_path := NULL; NEW.approved_at := NULL; NEW.owner_note := NULL;
    IF NEW.consent IS NOT TRUE THEN RAISE EXCEPTION 'Please confirm you are allowed to share this photo'; END IF;
    IF NEW.photo_path NOT LIKE (NEW.client_id::TEXT || '/%') THEN RAISE EXCEPTION 'Invalid photo'; END IF;
    NEW.caption := NULLIF(left(btrim(COALESCE(NEW.caption, '')), 600), '');
    IF (SELECT COUNT(*) FROM public.photo_reviews WHERE client_id = NEW.client_id AND status = 'pending') >= 5 THEN
      RAISE EXCEPTION 'You have several photos waiting for approval already. Please check back soon';
    END IF;
  END IF;
  RETURN NEW;
END; $$;
REVOKE ALL ON FUNCTION public.guard_photo_review_insert() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS guard_photo_review_insert ON public.photo_reviews;
CREATE TRIGGER guard_photo_review_insert BEFORE INSERT ON public.photo_reviews FOR EACH ROW EXECUTE FUNCTION public.guard_photo_review_insert();

CREATE OR REPLACE FUNCTION public.owner_approve_review(p_id UUID, p_public_path TEXT) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT public.is_owner() THEN RAISE EXCEPTION 'Only the owner can approve'; END IF;
  UPDATE public.photo_reviews SET status = 'approved', public_path = p_public_path, approved_at = NOW(), owner_note = NULL WHERE id = p_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Review not found'; END IF;
END; $$;
REVOKE ALL ON FUNCTION public.owner_approve_review(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.owner_approve_review(UUID, TEXT) TO authenticated;

-- Decline, or take a published one down (the owner then deletes the public copy)
CREATE OR REPLACE FUNCTION public.owner_reject_review(p_id UUID, p_note TEXT DEFAULT NULL) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT public.is_owner() THEN RAISE EXCEPTION 'Only the owner can decline'; END IF;
  UPDATE public.photo_reviews SET status = 'rejected', public_path = NULL, approved_at = NULL, owner_note = NULLIF(btrim(COALESCE(p_note, '')), '') WHERE id = p_id;
END; $$;
REVOKE ALL ON FUNCTION public.owner_reject_review(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.owner_reject_review(UUID, TEXT) TO authenticated;

-- Public list: first name + last initial only
CREATE OR REPLACE FUNCTION public.get_public_reviews()
RETURNS TABLE (id uuid, display_name text, rating smallint, caption text, public_path text, approved_at timestamptz)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT r.id,
         CASE WHEN btrim(COALESCE(p.full_name, '')) = '' THEN 'A Sunny Sharks parent'
              ELSE split_part(btrim(p.full_name), ' ', 1) ||
                   CASE WHEN position(' ' in btrim(p.full_name)) > 0 THEN ' ' || upper(left(split_part(btrim(p.full_name), ' ', 2), 1)) || '.' ELSE '' END END,
         r.rating, r.caption, r.public_path, r.approved_at
  FROM public.photo_reviews r JOIN public.profiles p ON p.id = r.client_id
  WHERE r.status = 'approved' AND r.public_path IS NOT NULL
  ORDER BY r.approved_at DESC LIMIT 24
$$;
REVOKE ALL ON FUNCTION public.get_public_reviews() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_public_reviews() TO anon, authenticated, service_role;

-- Private bucket for submitted photos
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES ('review-photos', 'review-photos', FALSE, 5242880, ARRAY['image/jpeg', 'image/png', 'image/webp'])
ON CONFLICT (id) DO UPDATE SET public = FALSE, file_size_limit = EXCLUDED.file_size_limit, allowed_mime_types = EXCLUDED.allowed_mime_types;
DROP POLICY IF EXISTS "reviews_owner_all" ON storage.objects;
CREATE POLICY "reviews_owner_all" ON storage.objects FOR ALL TO authenticated
  USING (bucket_id = 'review-photos' AND public.is_owner()) WITH CHECK (bucket_id = 'review-photos' AND public.is_owner());
DROP POLICY IF EXISTS "reviews_client_own" ON storage.objects;
CREATE POLICY "reviews_client_own" ON storage.objects FOR ALL TO authenticated
  USING (bucket_id = 'review-photos' AND public.current_user_role() = 'client' AND (storage.foldername(name))[1] = auth.uid()::TEXT)
  WITH CHECK (bucket_id = 'review-photos' AND public.current_user_role() = 'client' AND (storage.foldername(name))[1] = auth.uid()::TEXT);
