// Owner-only account actions that need the service role:
//   action "create"       - make a client or instructor login (with a password, or send an invite email)
//   action "update_email" - change the email someone signs in with (and the copy on their profile)
// The caller is verified as an owner first; everything else is validated here.
import { handleCors } from '../_shared/cors.ts';
import { getServiceRoleClient } from '../_shared/supabase.ts';
import { getAuthContext, requireRole } from '../_shared/auth.ts';
import { successResponse, errorResponse, errorFrom } from '../_shared/response.ts';

const EMAIL = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const clean = (v: unknown, max = 200) => (typeof v === 'string' ? v.trim().slice(0, max) : '');
const toInt = (v: unknown, fallback: number) => (Number.isFinite(Number(v)) && Number(v) >= 0 ? Math.round(Number(v)) : fallback);

Deno.serve(async (req) => {
  const cors = handleCors(req);
  if (cors) return cors;

  try {
    requireRole(await getAuthContext(req), ['owner']);
    const admin = getServiceRoleClient();
    const body = await req.json();
    const action = clean(body.action, 40);

    if (action === 'create') {
      const email = clean(body.email).toLowerCase();
      const fullName = clean(body.fullName);
      const phone = clean(body.phone, 40);
      const role = clean(body.role, 20);
      const password = typeof body.password === 'string' ? body.password : '';
      if (!EMAIL.test(email)) return errorResponse('Enter a valid email address', 400);
      if (!fullName) return errorResponse('Enter a name', 400);
      if (role !== 'client' && role !== 'instructor') return errorResponse('Role must be client or instructor', 400);
      if (password && password.length < 10) return errorResponse('A password must be at least 10 characters (or leave it blank to email an invite)', 400);

      let userId: string | undefined;
      if (password) {
        const { data, error } = await admin.auth.admin.createUser({
          email, password, email_confirm: true, user_metadata: { full_name: fullName, phone },
        });
        if (error) throw error;
        userId = data.user?.id;
      } else {
        const { data, error } = await admin.auth.admin.inviteUserByEmail(email, { data: { full_name: fullName, phone } });
        if (error) throw error;
        userId = data.user?.id;
      }
      if (!userId) throw new Error('The account could not be created');

      const { error: pErr } = await admin.from('profiles').upsert(
        { id: userId, role, full_name: fullName, phone: phone || null, email }, { onConflict: 'id' });
      if (pErr) throw pErr;

      if (role === 'instructor') {
        const { data: firstZone } = await admin.from('zones').select('id').eq('is_active', true).order('display_name').limit(1).maybeSingle();
        const zones = Array.isArray(body.serviceZones) && body.serviceZones.length
          ? body.serviceZones.map((z: unknown) => clean(z, 60)).filter(Boolean)
          : firstZone ? [firstZone.id] : [];
        const { error: iErr } = await admin.from('instructor_profiles').upsert({
          id: userId,
          service_zones: zones,
          hourly_rate_cents: toInt(body.hourlyRateCents, 3500),
          mileage_rate_cents_per_mile: toInt(body.mileageRateCentsPerMile, 65),
        }, { onConflict: 'id' });
        if (iErr) throw iErr;
      }
      return successResponse({ id: userId, invited: !password });
    }

    if (action === 'update_email') {
      const userId = clean(body.userId, 60);
      const email = clean(body.email).toLowerCase();
      if (!userId) return errorResponse('userId is required', 400);
      if (!EMAIL.test(email)) return errorResponse('Enter a valid email address', 400);
      const { error } = await admin.auth.admin.updateUserById(userId, { email, email_confirm: true });
      if (error) throw error;
      const { error: pErr } = await admin.from('profiles').update({ email }).eq('id', userId);
      if (pErr) throw pErr;
      return successResponse({ id: userId, email });
    }

    return errorResponse('Unknown action', 400);
  } catch (err) {
    return errorFrom(err);
  }
});
