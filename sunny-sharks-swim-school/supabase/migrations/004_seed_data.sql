-- =============================================================================
-- SPRINT 1: Seed Data
-- =============================================================================

-- Service Zones (South Florida)
INSERT INTO public.zones (id, name, display_name, city, zip_codes, lat, lng, drive_time_minutes_to) VALUES
('pembroke_pines', 'pembroke_pines', 'Pembroke Pines', 'Pembroke Pines', ARRAY['33024','33025','33026','33027','33028','33029'], 26.0032, -80.2239, '{"miramar": 8, "pompano_beach": 25, "boca_raton": 35, "fort_lauderdale": 20, "hollywood": 10, "davie": 12, "weston": 10}'),
('miramar', 'miramar', 'Miramar', 'Miramar', ARRAY['33023','33025','33027','33029'], 25.9873, -80.3364, '{"pembroke_pines": 8, "pompano_beach": 28, "boca_raton": 38, "fort_lauderdale": 22, "hollywood": 12, "davie": 15, "weston": 12}'),
('pompano_beach', 'pompano_beach', 'Pompano Beach', 'Pompano Beach', ARRAY['33060','33062','33063','33064','33065','33066','33067','33068','33069','33071','33073','33076'], 26.2379, -80.1248, '{"pembroke_pines": 25, "miramar": 28, "boca_raton": 15, "fort_lauderdale": 10, "hollywood": 20, "davie": 22, "weston": 25}'),
('boca_raton', 'boca_raton', 'Boca Raton', 'Boca Raton', ARRAY['33428','33429','33431','33432','33433','33434','33486','33487','33496','33498'], 26.3683, -80.1289, '{"pembroke_pines": 35, "miramar": 38, "pompano_beach": 15, "fort_lauderdale": 20, "hollywood": 30, "davie": 32, "weston": 28}'),
('fort_lauderdale', 'fort_lauderdale', 'Fort Lauderdale', 'Fort Lauderdale', ARRAY['33301','33304','33305','33306','33308','33309','33311','33312','33313','33314','33315','33316','33317','33319','33321','33322','33323','33324','33325','33326','33327','33328','33329','33330','33331','33332','33334','33335','33336','33337','33338','33339','33340','33345','33346','33348','33349','33351','33355','33359','33388','33394'], 26.1224, -80.1373, '{"pembroke_pines": 20, "miramar": 22, "pompano_beach": 10, "boca_raton": 20, "hollywood": 8, "davie": 12, "weston": 18}'),
('hollywood', 'hollywood', 'Hollywood', 'Hollywood', ARRAY['33019','33020','33021','33022','33023','33024','33025','33026','33027','33029'], 26.0112, -80.1495, '{"pembroke_pines": 10, "miramar": 12, "pompano_beach": 20, "boca_raton": 30, "fort_lauderdale": 8, "davie": 15, "weston": 18}'),
('davie', 'davie', 'Davie', 'Davie', ARRAY['33314','33317','33324','33325','33326','33328','33330','33331'], 26.0629, -80.2331, '{"pembroke_pines": 12, "miramar": 15, "pompano_beach": 22, "boca_raton": 32, "fort_lauderdale": 12, "hollywood": 15, "weston": 8}'),
('weston', 'weston', 'Weston', 'Weston', ARRAY['33326','33327','33331','33332'], 26.1004, -80.3998, '{"pembroke_pines": 10, "miramar": 12, "pompano_beach": 25, "boca_raton": 28, "fort_lauderdale": 18, "hollywood": 18, "davie": 8}')
ON CONFLICT (id) DO UPDATE SET
    display_name = EXCLUDED.display_name,
    city = EXCLUDED.city,
    zip_codes = EXCLUDED.zip_codes,
    lat = EXCLUDED.lat,
    lng = EXCLUDED.lng,
    drive_time_minutes_to = EXCLUDED.drive_time_minutes_to,
    updated_at = NOW();

-- Lesson Packages
INSERT INTO public.packages (id, name, lesson_count, price_cents, description, features, display_order) VALUES
('starter_4', 'Starter 4-Pack', 4, 38000, 'Perfect for trying us out or a quick refresher', ARRAY['4 private lessons', 'Flexible scheduling', 'Skill progress report', 'Text/email reminders'], 1),
('standard_8', 'Standard 8-Pack', 8, 72000, 'Our most popular — steady progress guaranteed', ARRAY['8 private lessons', 'Priority scheduling', 'Detailed progress reports', 'Free reschedule (24hr)', 'Sibling discount eligible'], 2),
('premium_12', 'Premium 12-Pack', 12, 102000, 'Best value for committed swimmers', ARRAY['12 private lessons', 'Guaranteed same instructor', 'Weekly progress updates', 'Unlimited reschedules (24hr)', 'Sibling discount eligible', 'Priority weather reschedule'], 3),
('custom', 'Custom Package', 0, 0, 'Tailored to your needs — contact us for pricing', ARRAY['Custom lesson count', 'Flexible payment plan', 'All premium features'], 4)
ON CONFLICT (id) DO UPDATE SET
    name = EXCLUDED.name,
    lesson_count = EXCLUDED.lesson_count,
    price_cents = EXCLUDED.price_cents,
    description = EXCLUDED.description,
    features = EXCLUDED.features,
    display_order = EXCLUDED.display_order,
    updated_at = NOW();

-- Site Config (Theme, Packages, Policies, Branding, Layout)
INSERT INTO public.site_config (key, value, description) VALUES
('theme', '{"primary": "#008B8B", "accent": "#FF6B35", "surface": "#FFFFFF", "text": "#1A2B3A", "font_heading": "Inter", "font_body": "Inter"}', 'Brand color palette and typography'),
('packages', '[{"id": "starter_4", "name": "Starter 4-Pack", "lessons": 4, "price_cents": 38000, "description": "Perfect for trying us out or a quick refresher", "features": ["4 private lessons", "Flexible scheduling", "Skill progress report", "Text/email reminders"]}, {"id": "standard_8", "name": "Standard 8-Pack", "lessons": 8, "price_cents": 72000, "description": "Our most popular — steady progress guaranteed", "features": ["8 private lessons", "Priority scheduling", "Detailed progress reports", "Free reschedule (24hr)", "Sibling discount eligible"]}, {"id": "premium_12", "name": "Premium 12-Pack", "lessons": 12, "price_cents": 102000, "description": "Best value for committed swimmers", "features": ["12 private lessons", "Guaranteed same instructor", "Weekly progress updates", "Unlimited reschedules (24hr)", "Sibling discount eligible", "Priority weather reschedule"]}, {"id": "custom", "name": "Custom Package", "lessons": 0, "price_cents": 0, "description": "Tailored to your needs — contact us for pricing", "features": ["Custom lesson count", "Flexible payment plan", "All premium features"]}]', 'Lesson package definitions synced from packages table'),
('policies', '{"reschedule_cutoff_hours": 24, "weather_override": true, "late_cancel_fee_cents": 0, "weather_policy": "Lessons paused for lightning/heavy rain; credited back or rescheduled at no charge"}', 'Cancellation, reschedule, and weather policies'),
('branding', '{"brand_name": "Sunny Sharks Swim School", "tagline": "Private swim lessons at your pool — safety, skill, confidence.", "hero_copy": "We bring expert instruction to your backyard or community pool. No commute. No crowds. Just results.", "contact_email": "hello@sunnysharksswim.com", "contact_phone": "(954) 555-0199", "service_area": "South Florida — Pembroke Pines, Miramar, Pompano Beach, Boca Raton, Fort Lauderdale, Hollywood, Davie, Weston"}', 'Brand identity and marketing copy'),
('layout', '{"sections": ["hero", "packages", "about", "instructors", "testimonials", "faq", "cta"], "visibility": {"hero": true, "packages": true, "about": true, "instructors": true, "testimonials": true, "faq": true, "cta": true}}', 'Page section ordering and visibility')
ON CONFLICT (key) DO UPDATE SET
    value = EXCLUDED.value,
    description = EXCLUDED.description,
    updated_at = NOW();

-- =============================================================================
-- STORAGE BUCKET SETUP (run in Supabase Dashboard > Storage)
-- =============================================================================
-- CREATE BUCKET: site-media (private)
-- Policies:
--   - Owner: INSERT, UPDATE, DELETE, SELECT on all objects
--   - Public: SELECT via signed URLs only (no direct policy)
--   - Authenticated: No direct access
