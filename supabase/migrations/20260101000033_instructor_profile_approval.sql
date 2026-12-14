-- Instructors can propose a new photo / bio / specialties. The owner approves before anything reaches the public site.
-- Not listed on the site yet: bio and specialties save straight away (nobody sees them). Listed: changes wait here.
-- Photos always wait for approval (instructors cannot write to the public image bucket).

CREATE TABLE IF NOT EXISTS public.instructor_profile_drafts (
  instructor_id UUID PRIMARY KEY REFERENCES public.instructor_profiles(id) ON DELETE CASCADE,
  bio           TEXT,
  specialties   TEXT[] NOT NULL DEFAULT '{}',
  photo_path    TEXT,                       -- path in the private 'instructor-drafts' bucket (new photo only)
  status        TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'rejected')),
  owner_note    TEXT,
  submitted_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
ALTER TABLE public.instructor_profile_drafts ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "draft_owner_all" ON public.instructor_profile_drafts;
CREATE POLICY "draft_owner_all" ON public.instructor_profile_drafts FOR ALL USING (public.is_owner()) WITH CHECK (public.is_owner());
DROP POLICY IF EXISTS "draft_instructor_select" ON public.instructor_profile_drafts;
CREATE POLICY "draft_instructor_select" ON public.instructor_profile_drafts FOR SELECT USING (instructor_id = auth.uid() AND public.is_instructor());
DROP POLICY IF EXISTS "draft_instructor_insert" ON public.instructor_profile_drafts;
CREATE POLICY "draft_instructor_insert" ON public.instructor_profile_drafts FOR INSERT WITH CHECK (instructor_id = auth.uid() AND public.is_instructor());
DROP POLICY IF EXISTS "draft_instructor_update" ON public.instructor_profile_drafts;
CREATE POLICY "draft_instructor_update" ON public.instructor_profile_drafts FOR UPDATE USING (instructor_id = auth.uid() AND public.is_instructor()) WITH CHECK (instructor_id = auth.uid() AND public.is_instructor());
DROP POLICY IF EXISTS "draft_instructor_delete" ON public.instructor_profile_drafts;
CREATE POLICY "draft_instructor_delete" ON public.instructor_profile_drafts FOR DELETE USING (instructor_id = auth.uid() AND public.is_instructor());
GRANT SELECT, INSERT, UPDATE, DELETE ON public.instructor_profile_drafts TO authenticated;

-- Instructors always submit as "pending" and cannot write the owner's note
CREATE OR REPLACE FUNCTION public.guard_profile_draft() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NOT NULL AND NOT public.is_owner() THEN
    NEW.status := 'pending'; NEW.owner_note := NULL; NEW.submitted_at := NOW();
    IF NEW.bio IS NOT NULL AND char_length(NEW.bio) > 2000 THEN RAISE EXCEPTION 'Bio is too long (2000 characters max)'; END IF;
    IF NEW.photo_path IS NOT NULL AND NEW.photo_path NOT LIKE (NEW.instructor_id::TEXT || '/%') THEN RAISE EXCEPTION 'Invalid photo'; END IF;
  END IF;
  RETURN NEW;
END; $$;
REVOKE ALL ON FUNCTION public.guard_profile_draft() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS guard_profile_draft ON public.instructor_profile_drafts;
CREATE TRIGGER guard_profile_draft BEFORE INSERT OR UPDATE ON public.instructor_profile_drafts FOR EACH ROW EXECUTE FUNCTION public.guard_profile_draft();

-- Once an instructor is listed publicly, they cannot change the public bio/specialties directly
CREATE OR REPLACE FUNCTION public.guard_public_profile_fields() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NOT NULL AND NOT public.is_owner() AND OLD.show_on_site THEN
    NEW.bio := OLD.bio;
    NEW.specialties := OLD.specialties;
  END IF;
  RETURN NEW;
END; $$;
REVOKE ALL ON FUNCTION public.guard_public_profile_fields() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS zz_guard_public_profile_fields ON public.instructor_profiles;
CREATE TRIGGER zz_guard_public_profile_fields BEFORE UPDATE ON public.instructor_profiles FOR EACH ROW EXECUTE FUNCTION public.guard_public_profile_fields();

-- Owner approves: draft becomes the live profile. p_photo_path is the already-published copy of the new photo (or NULL).
CREATE OR REPLACE FUNCTION public.owner_approve_profile_draft(p_instructor UUID, p_photo_path TEXT DEFAULT NULL) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE d public.instructor_profile_drafts%ROWTYPE;
BEGIN
  IF NOT public.is_owner() THEN RAISE EXCEPTION 'Only the owner can approve'; END IF;
  SELECT * INTO d FROM public.instructor_profile_drafts WHERE instructor_id = p_instructor;
  IF NOT FOUND THEN RAISE EXCEPTION 'Nothing waiting for approval'; END IF;
  UPDATE public.instructor_profiles
     SET bio = NULLIF(btrim(COALESCE(d.bio, '')), ''),
         specialties = d.specialties,
         photo_path = COALESCE(p_photo_path, photo_path)
   WHERE id = p_instructor;
  DELETE FROM public.instructor_profile_drafts WHERE instructor_id = p_instructor;
END; $$;
REVOKE ALL ON FUNCTION public.owner_approve_profile_draft(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.owner_approve_profile_draft(UUID, TEXT) TO authenticated;

-- Owner declines with an optional note; the instructor sees it and can resubmit
CREATE OR REPLACE FUNCTION public.owner_reject_profile_draft(p_instructor UUID, p_note TEXT DEFAULT NULL) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT public.is_owner() THEN RAISE EXCEPTION 'Only the owner can decline'; END IF;
  UPDATE public.instructor_profile_drafts SET status = 'rejected', owner_note = NULLIF(btrim(COALESCE(p_note, '')), '')
   WHERE instructor_id = p_instructor;
END; $$;
REVOKE ALL ON FUNCTION public.owner_reject_profile_draft(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.owner_reject_profile_draft(UUID, TEXT) TO authenticated;

-- Private bucket for proposed photos (instructor writes to their own folder; owner reads everything)
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES ('instructor-drafts', 'instructor-drafts', FALSE, 5242880, ARRAY['image/jpeg', 'image/png', 'image/webp'])
ON CONFLICT (id) DO UPDATE SET public = FALSE, file_size_limit = EXCLUDED.file_size_limit, allowed_mime_types = EXCLUDED.allowed_mime_types;

DROP POLICY IF EXISTS "drafts_owner_all" ON storage.objects;
CREATE POLICY "drafts_owner_all" ON storage.objects FOR ALL TO authenticated
  USING (bucket_id = 'instructor-drafts' AND public.is_owner()) WITH CHECK (bucket_id = 'instructor-drafts' AND public.is_owner());
DROP POLICY IF EXISTS "drafts_instructor_own" ON storage.objects;
CREATE POLICY "drafts_instructor_own" ON storage.objects FOR ALL TO authenticated
  USING (bucket_id = 'instructor-drafts' AND public.is_instructor() AND (storage.foldername(name))[1] = auth.uid()::TEXT)
  WITH CHECK (bucket_id = 'instructor-drafts' AND public.is_instructor() AND (storage.foldername(name))[1] = auth.uid()::TEXT);
