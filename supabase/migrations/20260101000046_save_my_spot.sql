-- "Save my spot": parents can ask for a lesson time with no account or payment.
-- Each request becomes a lead in the owner CRM (source 'Website: save my spot') so the owner can call or text them.
-- Public on purpose (anon), so it validates every field, only ever inserts one CRM row, and returns nothing private.
CREATE OR REPLACE FUNCTION public.request_spot(
  p_name text, p_phone text, p_zip text,
  p_ages text DEFAULT NULL, p_email text DEFAULT NULL, p_note text DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_name  text := btrim(coalesce(p_name, ''));
  v_digits text := regexp_replace(coalesce(p_phone, ''), '\D', '', 'g');
  v_phone text;
  v_zip   text := btrim(coalesce(p_zip, ''));
  v_email text := nullif(btrim(coalesce(p_email, '')), '');
  v_ages  text := left(btrim(coalesce(p_ages, '')), 60);
  v_note  text := left(btrim(coalesce(p_note, '')), 500);
  v_zone_id text; v_zone_name text; v_has_times boolean := false;
  c_source constant text := 'Website: save my spot';
BEGIN
  IF length(v_name) < 2 OR length(v_name) > 80 THEN RAISE EXCEPTION 'Please enter your name.'; END IF;
  IF length(v_digits) = 11 AND left(v_digits, 1) = '1' THEN v_digits := substr(v_digits, 2); END IF;
  IF length(v_digits) <> 10 THEN RAISE EXCEPTION 'Please enter a 10-digit phone number.'; END IF;
  v_phone := '(' || substr(v_digits, 1, 3) || ') ' || substr(v_digits, 4, 3) || '-' || substr(v_digits, 7, 4);
  IF v_zip !~ '^\d{5}$' THEN RAISE EXCEPTION 'Please enter a 5-digit ZIP code.'; END IF;
  IF v_email IS NOT NULL AND (length(v_email) > 120 OR v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$') THEN
    RAISE EXCEPTION 'Please check your email address.';
  END IF;

  -- Same phone twice within 10 minutes: treat as already received
  IF EXISTS (SELECT 1 FROM crm_contacts WHERE source = c_source AND phone = v_phone AND created_at > now() - interval '10 minutes') THEN
    RETURN jsonb_build_object('ok', true);
  END IF;
  -- Guard against floods of junk requests
  IF (SELECT count(*) FROM crm_contacts WHERE source = c_source AND created_at > now() - interval '1 hour') >= 60 THEN
    RAISE EXCEPTION 'We are getting a lot of requests right now. Please call or text us instead.';
  END IF;

  SELECT z.id, z.display_name INTO v_zone_id, v_zone_name
    FROM zones z WHERE z.is_active AND v_zip = ANY (z.zip_codes) ORDER BY z.display_name LIMIT 1;
  IF v_zone_id IS NOT NULL THEN
    v_has_times := EXISTS (SELECT 1 FROM seats s JOIN seat_zones sz ON sz.seat_id = s.id WHERE s.is_active AND sz.zone_id = v_zone_id);
  END IF;

  INSERT INTO crm_contacts (kind, name, email, phone, city, source, stage, notes, next_action, next_action_date)
  VALUES ('lead', v_name, v_email, v_phone, coalesce(v_zone_name, 'ZIP ' || v_zip), c_source, 'new',
          concat_ws(E'\n',
            'ZIP: ' || v_zip,
            CASE WHEN v_ages <> '' THEN 'Swimmer ages: ' || v_ages END,
            CASE WHEN v_note <> '' THEN 'Note: ' || v_note END,
            CASE WHEN v_zone_id IS NULL THEN 'Outside the current service area'
                 WHEN NOT v_has_times THEN 'No schedule in this area yet' END),
          'Call or text to set up lessons', (now() AT TIME ZONE 'America/New_York')::date);

  RETURN jsonb_build_object('ok', true, 'served', v_zone_id IS NOT NULL);
END;
$$;

REVOKE ALL ON FUNCTION public.request_spot(text, text, text, text, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.request_spot(text, text, text, text, text, text) TO anon, authenticated;
