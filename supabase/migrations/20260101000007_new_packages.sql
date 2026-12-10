-- New package lineup + group split-pay. Idempotent.
-- Package ids become free text so the owner can add packages later.
DO $$
DECLARE r record;
BEGIN
  -- drop FKs that point at packages(id), convert, re-add
  FOR r IN SELECT conrelid::regclass AS tbl, conname FROM pg_constraint
           WHERE contype='f' AND confrelid='public.packages'::regclass LOOP
    EXECUTE format('ALTER TABLE %s DROP CONSTRAINT %I', r.tbl, r.conname);
  END LOOP;
  IF (SELECT data_type FROM information_schema.columns WHERE table_schema='public' AND table_name='packages' AND column_name='id') <> 'text' THEN
    ALTER TABLE public.packages ALTER COLUMN id TYPE text USING id::text;
    ALTER TABLE public.client_credits ALTER COLUMN package_id TYPE text USING package_id::text;
    ALTER TABLE public.bookings ALTER COLUMN package_id TYPE text USING package_id::text;
  END IF;
  ALTER TABLE public.client_credits DROP CONSTRAINT IF EXISTS client_credits_package_id_fkey;
  ALTER TABLE public.bookings DROP CONSTRAINT IF EXISTS bookings_package_id_fkey;
  ALTER TABLE public.client_credits ADD CONSTRAINT client_credits_package_id_fkey FOREIGN KEY (package_id) REFERENCES public.packages(id) ON UPDATE CASCADE;
  ALTER TABLE public.bookings ADD CONSTRAINT bookings_package_id_fkey FOREIGN KEY (package_id) REFERENCES public.packages(id) ON UPDATE CASCADE;
END $$;

ALTER TABLE public.packages ADD COLUMN IF NOT EXISTS is_group boolean NOT NULL DEFAULT false;
ALTER TABLE public.packages ADD COLUMN IF NOT EXISTS group_size int CHECK (group_size IS NULL OR group_size >= 2);

-- Retire the old packs (kept, hidden, so past purchases still resolve)
UPDATE public.packages SET is_active = false WHERE id IN ('starter_4','standard_8','premium_12');

INSERT INTO public.packages (id, name, lesson_count, price_cents, stripe_price_id, description, features, display_order, is_group, group_size, is_active) VALUES
('single_1', 'Single Lesson', 1, 7500, 'price_1UlDF1AcN6UP75er7CDA4BNP', 'Try a lesson with no commitment', '["1 private lesson","Flexible scheduling"]'::jsonb, 1, false, NULL, true),
('pack_4', '4-Lesson Pack', 4, 28000, 'price_1UlDF1AcN6UP75erTD3Dn9dE', 'A great start or a quick refresher', '["4 private lessons","Flexible scheduling","Skill progress report"]'::jsonb, 2, false, NULL, true),
('pack_6', '6-Lesson Pack', 6, 39000, 'price_1UlDF2AcN6UP75eraiIzBXLt', 'Steady progress for growing swimmers', '["6 private lessons","Priority scheduling","Progress reports"]'::jsonb, 3, false, NULL, true),
('pack_8', '8-Lesson Pack', 8, 48000, 'price_1UlDF2AcN6UP75erAmbqoXxl', 'Our best value for committed swimmers', '["8 private lessons","Priority scheduling","Detailed progress reports","Free reschedule (24hr)"]'::jsonb, 4, false, NULL, true),
('group_8', 'Group Lessons (split pay)', 8, 28000, 'price_1UlDF3AcN6UP75erDa78q1cZ', 'Form a group of 4 swimmers. Each family pays its own $280 share for 8 lessons.', '["8 group lessons","Group of 4 swimmers you choose","Each family pays its own share"]'::jsonb, 5, true, 4, true)
ON CONFLICT (id) DO UPDATE SET name=EXCLUDED.name, lesson_count=EXCLUDED.lesson_count, price_cents=EXCLUDED.price_cents,
  stripe_price_id=EXCLUDED.stripe_price_id, description=EXCLUDED.description, features=EXCLUDED.features,
  display_order=EXCLUDED.display_order, is_group=EXCLUDED.is_group, group_size=EXCLUDED.group_size, is_active=true;

-- Public pricing page reads this copy
INSERT INTO public.site_config (key, value) VALUES ('packages', '[
 {"id":"single_1","name":"Single Lesson","lessons":1,"price_cents":7500,"description":"Try a lesson with no commitment","features":["1 private lesson","Flexible scheduling"]},
 {"id":"pack_4","name":"4-Lesson Pack","lessons":4,"price_cents":28000,"description":"A great start or a quick refresher","features":["4 private lessons","Flexible scheduling","Skill progress report"]},
 {"id":"pack_6","name":"6-Lesson Pack","lessons":6,"price_cents":39000,"description":"Steady progress for growing swimmers","features":["6 private lessons","Priority scheduling","Progress reports"]},
 {"id":"pack_8","name":"8-Lesson Pack","lessons":8,"price_cents":48000,"description":"Our best value for committed swimmers","features":["8 private lessons","Priority scheduling","Detailed progress reports","Free reschedule (24hr)"]},
 {"id":"group_8","name":"Group Lessons (split pay)","lessons":8,"price_cents":28000,"description":"Form a group of 4 swimmers. Each family pays its own $280 share for 8 lessons.","features":["8 group lessons","Group of 4 swimmers you choose","Each family pays its own share"]}
]'::jsonb)
ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value;
