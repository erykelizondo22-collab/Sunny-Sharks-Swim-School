-- Optional unpaid lunch per seat: no lessons are offered during it, and it is not counted toward the 40 hours.
ALTER TABLE public.seats ADD COLUMN IF NOT EXISTS lunch_start TIME, ADD COLUMN IF NOT EXISTS lunch_minutes INT NOT NULL DEFAULT 0;
ALTER TABLE public.seats DROP CONSTRAINT IF EXISTS seats_lunch_minutes_check;
ALTER TABLE public.seats ADD CONSTRAINT seats_lunch_minutes_check CHECK (lunch_minutes BETWEEN 0 AND 180);
-- seat_windows() was replaced to cut the lunch out of each window (applied via the Supabase connector; see database).
-- Lunch only applies on days longer than 4 hours (seat_windows() updated accordingly).
-- save_seat(): atomic seat save that refuses changes that would leave booked lessons outside the seat's hours, zones or active status.
-- max_booking_days set to 60 (applied via the database connector).
-- booking_horizon_end(): the booking window runs max_booking_days from the later of today and bookings_open_from; get_open_slots, slots_ok and guard_booking_insert use it.
-- book_lesson_block(): books one 30-minute lesson per swimmer back to back in the same seat, all or nothing (siblings at one address).
-- hold_unpaid_credits setting (default true) + credit_needs_payment(): book_lesson_slot / book_lesson_block refuse credits whose payment_status is 'unpaid'.
