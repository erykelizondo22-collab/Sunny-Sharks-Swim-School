-- Owner-chosen order of instructors on the public "Our Instructors" page
ALTER TABLE public.instructor_profiles ADD COLUMN IF NOT EXISTS site_order INT NOT NULL DEFAULT 1000;

-- Instructors cannot reorder themselves (extends the public-fields guard)
CREATE OR REPLACE FUNCTION public.guard_public_profile_fields() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NOT NULL AND NOT public.is_owner() THEN
    NEW.site_order := OLD.site_order;
    IF OLD.show_on_site THEN
      NEW.bio := OLD.bio;
      NEW.specialties := OLD.specialties;
    END IF;
  END IF;
  RETURN NEW;
END; $$;

-- Public list now follows the owner's order
CREATE OR REPLACE FUNCTION public.get_public_instructors()
RETURNS TABLE (id uuid, full_name text, public_title text, bio text, specialties text[], photo_path text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT ip.id, p.full_name, ip.public_title, ip.bio, ip.specialties, ip.photo_path
  FROM public.instructor_profiles ip JOIN public.profiles p ON p.id = ip.id
  WHERE ip.is_active = TRUE AND ip.show_on_site = TRUE
  ORDER BY ip.site_order, p.full_name
$$;

-- Owner publishes a layout in one step: who is shown, and in what order
CREATE OR REPLACE FUNCTION public.owner_publish_instructor_layout(p_shown UUID[]) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT public.is_owner() THEN RAISE EXCEPTION 'Only the owner can publish the instructors page'; END IF;
  UPDATE public.instructor_profiles SET show_on_site = FALSE WHERE show_on_site AND NOT (id = ANY (COALESCE(p_shown, '{}')));
  UPDATE public.instructor_profiles ip SET show_on_site = TRUE, site_order = o.ord::INT
    FROM unnest(COALESCE(p_shown, '{}')) WITH ORDINALITY AS o(id, ord)
   WHERE ip.id = o.id AND ip.is_active;
END; $$;
REVOKE ALL ON FUNCTION public.owner_publish_instructor_layout(UUID[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.owner_publish_instructor_layout(UUID[]) TO authenticated;

-- Add the page to the site menu and footer
UPDATE public.site_config SET value = jsonb_set(value, '{nav,links}',
  (SELECT jsonb_agg(l) FROM (
     SELECT l FROM jsonb_array_elements(value->'nav'->'links') l WHERE l->>'url' <> '/instructors' AND l->>'url' <> '/contact'
     UNION ALL SELECT '{"url":"/instructors","label":"Our Instructors"}'::jsonb
     UNION ALL SELECT l FROM jsonb_array_elements(value->'nav'->'links') l WHERE l->>'url' = '/contact'
  ) t)) WHERE key = 'content' AND jsonb_typeof(value->'nav'->'links') = 'array';
UPDATE public.site_config SET value = jsonb_set(value, '{footer,links}',
  (SELECT jsonb_agg(l) FROM (
     SELECT l FROM jsonb_array_elements(value->'footer'->'links') l WHERE l->>'url' <> '/instructors' AND l->>'url' <> '/contact'
     UNION ALL SELECT '{"url":"/instructors","label":"Our Instructors"}'::jsonb
     UNION ALL SELECT l FROM jsonb_array_elements(value->'footer'->'links') l WHERE l->>'url' = '/contact'
  ) t)) WHERE key = 'content' AND jsonb_typeof(value->'footer'->'links') = 'array';
