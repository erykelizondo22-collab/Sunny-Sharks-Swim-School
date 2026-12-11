-- Adding a level without a driving rate falls back to the $15 default instead of failing.
ALTER TABLE public.pay_levels ALTER COLUMN travel_rate_cents SET DEFAULT 1500;
