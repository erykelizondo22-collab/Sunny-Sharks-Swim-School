-- =============================================================================
-- Payroll: pay records (Zelle etc.), adjustments, tax estimates for instructors.
--   * Each completed lesson already stores its pay (lesson_logs.instructor_pay_cents + mileage).
--   * A "payment" groups the unpaid lessons + adjustments up to a date and records HOW it was
--     paid (Zelle, cash, check...) and the reference. Lessons can only be in one payment.
--   * Tax numbers are ESTIMATES from rates the owner sets (not tax advice).
-- Safe to re-run.
-- =============================================================================

-- ---- Per-instructor payroll fields (owner-controlled) -----------------------
ALTER TABLE public.instructor_profiles ADD COLUMN IF NOT EXISTS worker_type TEXT NOT NULL DEFAULT 'contractor';
ALTER TABLE public.instructor_profiles DROP CONSTRAINT IF EXISTS instructor_worker_type_check;
ALTER TABLE public.instructor_profiles ADD CONSTRAINT instructor_worker_type_check CHECK (worker_type IN ('contractor', 'employee'));
ALTER TABLE public.instructor_profiles ADD COLUMN IF NOT EXISTS zelle_contact TEXT;
ALTER TABLE public.instructor_profiles ADD COLUMN IF NOT EXISTS income_tax_override_pct NUMERIC(5,2)
  CHECK (income_tax_override_pct IS NULL OR (income_tax_override_pct >= 0 AND income_tax_override_pct <= 60));

CREATE OR REPLACE FUNCTION public.guard_instructor_profile_update() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NOT NULL AND NOT public.is_owner() THEN
    NEW.hourly_rate_cents := OLD.hourly_rate_cents;
    NEW.mileage_rate_cents_per_mile := OLD.mileage_rate_cents_per_mile;
    NEW.service_zones := OLD.service_zones;
    NEW.max_daily_lessons := OLD.max_daily_lessons;
    NEW.buffer_minutes := OLD.buffer_minutes;
    NEW.is_active := OLD.is_active;
    NEW.hire_date := OLD.hire_date;
    NEW.show_on_site := OLD.show_on_site;
    NEW.public_title := OLD.public_title;
    NEW.photo_path := OLD.photo_path;
    NEW.worker_type := OLD.worker_type;
    NEW.zelle_contact := OLD.zelle_contact;
    NEW.income_tax_override_pct := OLD.income_tax_override_pct;
  END IF;
  RETURN NEW;
END; $$;

-- ---- Settings (owner only) --------------------------------------------------
CREATE TABLE IF NOT EXISTS public.payroll_settings (
    id BOOLEAN PRIMARY KEY DEFAULT TRUE CHECK (id),          -- exactly one row
    settings JSONB NOT NULL DEFAULT '{}',
    updated_at TIMESTAMPTZ DEFAULT NOW()
);
INSERT INTO public.payroll_settings (id, settings) VALUES (TRUE, '{
  "frequency": "weekly",
  "anchor_date": "2026-01-05",
  "payday_lag_days": 2,
  "mileage_taxable": false,
  "contractor": { "se_tax_pct": 15.3, "se_taxable_pct": 92.35, "federal_income_pct": 12, "state_income_pct": 0 },
  "employee":   { "social_security_pct": 6.2, "medicare_pct": 1.45, "federal_withholding_pct": 10, "state_withholding_pct": 0,
                  "employer_fica_pct": 7.65, "employer_unemployment_pct": 0 }
}') ON CONFLICT (id) DO NOTHING;

-- ---- Payments and adjustments ----------------------------------------------
CREATE TABLE IF NOT EXISTS public.payroll_payments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    instructor_id UUID NOT NULL REFERENCES public.instructor_profiles(id) ON DELETE CASCADE,
    period_start DATE NOT NULL, period_end DATE NOT NULL,
    lessons_count INT NOT NULL DEFAULT 0,
    wages_cents INT NOT NULL DEFAULT 0, mileage_cents INT NOT NULL DEFAULT 0, adjustments_cents INT NOT NULL DEFAULT 0,
    taxable_cents INT NOT NULL DEFAULT 0,
    withheld_cents INT NOT NULL DEFAULT 0,          -- actually withheld from the payment (employees)
    set_aside_cents INT NOT NULL DEFAULT 0,         -- estimate the instructor should save for taxes (contractors)
    employer_cost_cents INT NOT NULL DEFAULT 0,     -- employer-side payroll taxes (estimate)
    net_paid_cents INT NOT NULL CHECK (net_paid_cents >= 0),
    worker_type TEXT NOT NULL,
    method TEXT NOT NULL CHECK (method IN ('zelle', 'cash', 'check', 'ach', 'other')),
    reference TEXT, notes TEXT,
    paid_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by UUID REFERENCES public.profiles(id),
    created_at TIMESTAMPTZ DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_payroll_payments_instructor ON public.payroll_payments(instructor_id, paid_at DESC);

CREATE TABLE IF NOT EXISTS public.payroll_adjustments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    instructor_id UUID NOT NULL REFERENCES public.instructor_profiles(id) ON DELETE CASCADE,
    effective_date DATE NOT NULL DEFAULT CURRENT_DATE,
    kind TEXT NOT NULL CHECK (kind IN ('bonus', 'reimbursement', 'deduction', 'correction')),
    description TEXT NOT NULL,
    amount_cents INT NOT NULL CHECK (amount_cents <> 0),   -- negative = deduction
    taxable BOOLEAN NOT NULL DEFAULT TRUE,
    payment_id UUID REFERENCES public.payroll_payments(id) ON DELETE SET NULL,
    created_by UUID REFERENCES public.profiles(id),
    created_at TIMESTAMPTZ DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_payroll_adj_instructor ON public.payroll_adjustments(instructor_id, payment_id);

ALTER TABLE public.lesson_logs ADD COLUMN IF NOT EXISTS payment_id UUID REFERENCES public.payroll_payments(id) ON DELETE SET NULL;
CREATE INDEX IF NOT EXISTS idx_lesson_logs_unpaid ON public.lesson_logs(instructor_id) WHERE payment_id IS NULL;

ALTER TABLE public.payroll_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.payroll_payments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.payroll_adjustments ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "owner_all_payroll_settings" ON public.payroll_settings;
CREATE POLICY "owner_all_payroll_settings" ON public.payroll_settings FOR ALL USING (public.is_owner()) WITH CHECK (public.is_owner());
DROP POLICY IF EXISTS "owner_all_payroll_payments" ON public.payroll_payments;
CREATE POLICY "owner_all_payroll_payments" ON public.payroll_payments FOR ALL USING (public.is_owner()) WITH CHECK (public.is_owner());
DROP POLICY IF EXISTS "instructor_read_own_payments" ON public.payroll_payments;
CREATE POLICY "instructor_read_own_payments" ON public.payroll_payments FOR SELECT USING (instructor_id = auth.uid());
DROP POLICY IF EXISTS "owner_all_payroll_adjustments" ON public.payroll_adjustments;
CREATE POLICY "owner_all_payroll_adjustments" ON public.payroll_adjustments FOR ALL USING (public.is_owner()) WITH CHECK (public.is_owner());
DROP POLICY IF EXISTS "instructor_read_own_adjustments" ON public.payroll_adjustments;
CREATE POLICY "instructor_read_own_adjustments" ON public.payroll_adjustments FOR SELECT USING (instructor_id = auth.uid());

-- Instructors must not be able to mark their own lessons as paid
CREATE OR REPLACE FUNCTION public.guard_lesson_log_insert() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_rate INT; v_mile_rate INT;
BEGIN
  SELECT b.client_id, b.swimmer_id INTO NEW.client_id, NEW.swimmer_id
    FROM public.bookings b WHERE b.id = NEW.booking_id;

  IF auth.uid() IS NULL OR public.is_owner() THEN RETURN NEW; END IF;

  NEW.payment_id := NULL;
  SELECT ip.hourly_rate_cents, ip.mileage_rate_cents_per_mile INTO v_rate, v_mile_rate
    FROM public.instructor_profiles ip WHERE ip.id = NEW.instructor_id;
  NEW.instructor_pay_cents := CASE WHEN NEW.status = 'completed' AND NEW.duration_minutes IS NOT NULL
                                   THEN ROUND(v_rate * NEW.duration_minutes / 60.0)::INT ELSE 0 END;
  NEW.mileage_pay_cents := ROUND(COALESCE(NEW.mileage_miles, 0) * COALESCE(v_mile_rate, 0))::INT;
  RETURN NEW;
END; $$;

-- ---- Tax estimate: ONE place for the math (used by both the pay preview and the payment record) ----
CREATE OR REPLACE FUNCTION public.payroll_estimate(
    p_instructor UUID, p_wages INT, p_mileage INT DEFAULT 0, p_taxable_adj INT DEFAULT 0, p_nontaxable_adj INT DEFAULT 0
) RETURNS JSONB
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE
  s JSONB; v_type TEXT; v_override NUMERIC;
  v_mile_taxable BOOLEAN;
  v_taxable INT; v_nontax INT; v_base INT; v_gross INT;
  v_se INT := 0; v_fed INT := 0; v_state INT := 0; v_ss INT := 0; v_med INT := 0;
  v_withheld INT := 0; v_set_aside INT := 0; v_employer INT := 0;
  v_lines JSONB := '[]'::JSONB;
BEGIN
  IF auth.uid() IS NOT NULL AND auth.uid() <> p_instructor AND NOT public.is_owner() THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  SELECT settings INTO s FROM public.payroll_settings WHERE id = TRUE;
  s := COALESCE(s, '{}'::JSONB);
  SELECT worker_type, income_tax_override_pct INTO v_type, v_override FROM public.instructor_profiles WHERE id = p_instructor;
  IF v_type IS NULL THEN RAISE EXCEPTION 'Instructor not found'; END IF;

  v_mile_taxable := COALESCE((s->>'mileage_taxable')::BOOLEAN, FALSE);
  v_taxable := COALESCE(p_wages, 0) + COALESCE(p_taxable_adj, 0) + CASE WHEN v_mile_taxable THEN COALESCE(p_mileage, 0) ELSE 0 END;
  v_nontax  := COALESCE(p_nontaxable_adj, 0) + CASE WHEN v_mile_taxable THEN 0 ELSE COALESCE(p_mileage, 0) END;
  v_base    := GREATEST(v_taxable, 0);
  v_gross   := v_taxable + v_nontax;

  IF v_type = 'contractor' THEN
    v_se    := ROUND(v_base * COALESCE((s#>>'{contractor,se_taxable_pct}')::NUMERIC, 92.35) / 100
                            * COALESCE((s#>>'{contractor,se_tax_pct}')::NUMERIC, 15.3) / 100)::INT;
    v_fed   := ROUND(v_base * COALESCE(v_override, (s#>>'{contractor,federal_income_pct}')::NUMERIC, 12) / 100)::INT;
    v_state := ROUND(v_base * COALESCE((s#>>'{contractor,state_income_pct}')::NUMERIC, 0) / 100)::INT;
    v_set_aside := v_se + v_fed + v_state;
    v_lines := jsonb_build_array(
      jsonb_build_object('key', 'self_employment', 'label', 'Self-employment tax (Social Security + Medicare)', 'cents', v_se),
      jsonb_build_object('key', 'federal', 'label', 'Federal income tax (estimate)', 'cents', v_fed),
      jsonb_build_object('key', 'state', 'label', 'State income tax (estimate)', 'cents', v_state));
  ELSE
    v_ss    := ROUND(v_base * COALESCE((s#>>'{employee,social_security_pct}')::NUMERIC, 6.2) / 100)::INT;
    v_med   := ROUND(v_base * COALESCE((s#>>'{employee,medicare_pct}')::NUMERIC, 1.45) / 100)::INT;
    v_fed   := ROUND(v_base * COALESCE(v_override, (s#>>'{employee,federal_withholding_pct}')::NUMERIC, 10) / 100)::INT;
    v_state := ROUND(v_base * COALESCE((s#>>'{employee,state_withholding_pct}')::NUMERIC, 0) / 100)::INT;
    v_withheld := v_ss + v_med + v_fed + v_state;
    v_employer := ROUND(v_base * COALESCE((s#>>'{employee,employer_fica_pct}')::NUMERIC, 7.65) / 100)::INT
                + ROUND(v_base * COALESCE((s#>>'{employee,employer_unemployment_pct}')::NUMERIC, 0) / 100)::INT;
    v_lines := jsonb_build_array(
      jsonb_build_object('key', 'social_security', 'label', 'Social Security', 'cents', v_ss),
      jsonb_build_object('key', 'medicare', 'label', 'Medicare', 'cents', v_med),
      jsonb_build_object('key', 'federal', 'label', 'Federal income tax withholding (estimate)', 'cents', v_fed),
      jsonb_build_object('key', 'state', 'label', 'State income tax withholding', 'cents', v_state));
  END IF;

  RETURN jsonb_build_object(
    'workerType', v_type,
    'grossCents', v_gross,
    'taxableCents', v_taxable,
    'nontaxableCents', v_nontax,
    'withheldCents', v_withheld,
    'setAsideCents', v_set_aside,
    'employerCostCents', v_employer,
    'netPaidCents', v_gross - v_withheld,
    'takeHomeCents', v_gross - v_withheld - v_set_aside,
    'lines', v_lines);
END; $$;

-- ---- Record a payment (atomic): pays every unpaid lesson + adjustment up to a date ----
CREATE OR REPLACE FUNCTION public.owner_record_payment(
    p_instructor UUID, p_through DATE, p_method TEXT, p_reference TEXT DEFAULT NULL,
    p_paid_at TIMESTAMPTZ DEFAULT NOW(), p_notes TEXT DEFAULT NULL
) RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_wages INT; v_mile INT; v_n INT; v_start DATE;
  v_adj_taxable INT; v_adj_non INT; v_adj_n INT; v_adj_start DATE;
  est JSONB; v_id UUID; v_type TEXT;
BEGIN
  IF auth.uid() IS NOT NULL AND NOT public.is_owner() THEN RAISE EXCEPTION 'Only the owner can record payments'; END IF;
  IF p_method NOT IN ('zelle', 'cash', 'check', 'ach', 'other') THEN RAISE EXCEPTION 'Unknown payment method'; END IF;

  PERFORM 1 FROM public.instructor_profiles WHERE id = p_instructor FOR UPDATE;   -- serialises double clicks
  IF NOT FOUND THEN RAISE EXCEPTION 'Instructor not found'; END IF;

  SELECT COALESCE(SUM(COALESCE(instructor_pay_cents, 0)), 0), COALESCE(SUM(COALESCE(mileage_pay_cents, 0)), 0), COUNT(*),
         MIN((COALESCE(started_at, created_at) AT TIME ZONE 'America/New_York')::DATE)
    INTO v_wages, v_mile, v_n, v_start
    FROM public.lesson_logs
   WHERE instructor_id = p_instructor AND payment_id IS NULL
     AND (COALESCE(started_at, created_at) AT TIME ZONE 'America/New_York')::DATE <= p_through;

  SELECT COALESCE(SUM(amount_cents) FILTER (WHERE taxable), 0), COALESCE(SUM(amount_cents) FILTER (WHERE NOT taxable), 0),
         COUNT(*), MIN(effective_date)
    INTO v_adj_taxable, v_adj_non, v_adj_n, v_adj_start
    FROM public.payroll_adjustments
   WHERE instructor_id = p_instructor AND payment_id IS NULL AND effective_date <= p_through;

  IF v_n = 0 AND v_adj_n = 0 THEN RAISE EXCEPTION 'Nothing unpaid up to that date'; END IF;

  est := public.payroll_estimate(p_instructor, v_wages, v_mile, v_adj_taxable, v_adj_non);
  IF (est->>'netPaidCents')::INT < 0 THEN
    RAISE EXCEPTION 'Deductions are larger than what is owed (net would be negative). Reduce the deduction first.';
  END IF;
  v_type := est->>'workerType';

  INSERT INTO public.payroll_payments (
      instructor_id, period_start, period_end, lessons_count, wages_cents, mileage_cents, adjustments_cents,
      taxable_cents, withheld_cents, set_aside_cents, employer_cost_cents, net_paid_cents, worker_type,
      method, reference, notes, paid_at, created_by)
  VALUES (
      p_instructor, LEAST(COALESCE(v_start, p_through), COALESCE(v_adj_start, p_through)), p_through, v_n,
      v_wages, v_mile, v_adj_taxable + v_adj_non,
      (est->>'taxableCents')::INT, (est->>'withheldCents')::INT, (est->>'setAsideCents')::INT,
      (est->>'employerCostCents')::INT, (est->>'netPaidCents')::INT, v_type,
      p_method, NULLIF(btrim(p_reference), ''), NULLIF(btrim(p_notes), ''), COALESCE(p_paid_at, NOW()), auth.uid())
  RETURNING id INTO v_id;

  UPDATE public.lesson_logs SET payment_id = v_id
   WHERE instructor_id = p_instructor AND payment_id IS NULL
     AND (COALESCE(started_at, created_at) AT TIME ZONE 'America/New_York')::DATE <= p_through;
  UPDATE public.payroll_adjustments SET payment_id = v_id
   WHERE instructor_id = p_instructor AND payment_id IS NULL AND effective_date <= p_through;

  RETURN est || jsonb_build_object('paymentId', v_id, 'lessons', v_n);
END; $$;

-- ---- Undo a payment recorded by mistake: lessons and adjustments become unpaid again ----
CREATE OR REPLACE FUNCTION public.owner_void_payment(p_payment UUID) RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NOT NULL AND NOT public.is_owner() THEN RAISE EXCEPTION 'Only the owner can void payments'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.payroll_payments WHERE id = p_payment) THEN RAISE EXCEPTION 'Payment not found'; END IF;
  UPDATE public.lesson_logs SET payment_id = NULL WHERE payment_id = p_payment;
  UPDATE public.payroll_adjustments SET payment_id = NULL WHERE payment_id = p_payment;
  DELETE FROM public.payroll_payments WHERE id = p_payment;
END; $$;

REVOKE ALL ON FUNCTION public.payroll_estimate(UUID, INT, INT, INT, INT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.owner_record_payment(UUID, DATE, TEXT, TEXT, TIMESTAMPTZ, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.owner_void_payment(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.payroll_estimate(UUID, INT, INT, INT, INT) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.owner_record_payment(UUID, DATE, TEXT, TEXT, TIMESTAMPTZ, TEXT) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.owner_void_payment(UUID) TO authenticated, service_role;
