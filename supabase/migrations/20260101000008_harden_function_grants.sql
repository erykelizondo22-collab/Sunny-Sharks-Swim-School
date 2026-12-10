-- Trigger/helper functions must not be callable through the public API.
REVOKE EXECUTE ON FUNCTION public.decrement_credit(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.decrement_credit(uuid) TO service_role;
REVOKE EXECUTE ON FUNCTION public.guard_booking_insert(), public.guard_booking_update(), public.guard_credential_verification(),
  public.guard_instructor_profile_update(), public.guard_lesson_log_insert(), public.guard_profile_update(),
  public.guard_service_zones(), public.handle_new_user(), public.handle_updated_at()
  FROM PUBLIC, anon, authenticated;
