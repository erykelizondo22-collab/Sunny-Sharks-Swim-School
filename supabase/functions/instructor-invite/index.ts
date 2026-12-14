// Text-a-link instructor invites.
//   action "create"  (owner only)  - make a one-time invite link; returns the secret token ONCE (only its hash is stored)
//   action "lookup"  (public)      - is this link still valid? returns the invited person's name
//   action "accept"  (public)      - the invited person sets their email + password; creates the instructor login
// The link itself is the credential, so tokens are 192 random bits, single-use, expire in 7 days and are stored hashed.
import { handleCors } from '../_shared/cors.ts';
import { getServiceRoleClient } from '../_shared/supabase.ts';
import { getAuthContext, requireRole } from '../_shared/auth.ts';
import { successResponse, errorResponse, errorFrom } from '../_shared/response.ts';

const EMAIL = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const INVALID = 'This invite link is no longer valid. Ask for a new one.';
const clean = (v: unknown, max = 200) => (typeof v === 'string' ? v.trim().slice(0, max) : '');

async function sha256(text: string): Promise<string> {
  const buf = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text));
  return [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

function newToken(): string {
  const bytes = new Uint8Array(24);
  crypto.getRandomValues(bytes);
  return btoa(String.fromCharCode(...bytes)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

Deno.serve(async (req) => {
  const cors = handleCors(req);
  if (cors) return cors;

  try {
    const body = await req.json();
    const action = clean(body.action, 20);
    const admin = getServiceRoleClient();

    if (action === 'create') {
      const ctx = requireRole(await getAuthContext(req), ['owner']);
      const fullName = clean(body.fullName, 120);
      const phone = clean(body.phone, 40);
      const workerType = clean(body.workerType, 20) === 'contractor' ? 'contractor' : 'employee';
      const payLevelId = clean(body.payLevelId, 60);
      if (!fullName) return errorResponse('Enter their name', 400);
      if (payLevelId) {
        if (!UUID.test(payLevelId)) return errorResponse('Choose a valid pay level', 400);
        const { data: lvl } = await admin.from('pay_levels').select('id').eq('id', payLevelId).maybeSingle();
        if (!lvl) return errorResponse('That pay level no longer exists', 400);
      }
      const token = newToken();
      const { data, error } = await admin.from('instructor_invites').insert({
        token_hash: await sha256(token), full_name: fullName, phone: phone || null,
        pay_level_id: payLevelId || null, worker_type: workerType, created_by: ctx.userId,
      }).select('id, expires_at').single();
      if (error) throw error;
      return successResponse({ id: data.id, token, expiresAt: data.expires_at });
    }

    if (action === 'lookup') {
      const token = clean(body.token, 80);
      if (!token) return successResponse({ valid: false });
      const { data } = await admin.from('instructor_invites').select('full_name, phone')
        .eq('token_hash', await sha256(token)).is('accepted_at', null).is('revoked_at', null)
        .gt('expires_at', new Date().toISOString()).maybeSingle();
      return successResponse(data ? { valid: true, fullName: data.full_name, phone: data.phone ?? '' } : { valid: false });
    }

    if (action === 'accept') {
      const token = clean(body.token, 80);
      const email = clean(body.email).toLowerCase();
      const password = typeof body.password === 'string' ? body.password : '';
      const phoneIn = clean(body.phone, 40);
      if (!token) return errorResponse(INVALID, 400);
      if (!EMAIL.test(email)) return errorResponse('Enter a valid email address', 400);
      if (password.length < 10) return errorResponse('Your password must be at least 10 characters', 400);

      // Claim the invite first so a link can only ever be used once, even if two people open it at the same moment.
      const hash = await sha256(token);
      const { data: invite } = await admin.from('instructor_invites')
        .update({ accepted_at: new Date().toISOString() })
        .eq('token_hash', hash).is('accepted_at', null).is('revoked_at', null).gt('expires_at', new Date().toISOString())
        .select('id, full_name, phone, pay_level_id, worker_type').maybeSingle();
      if (!invite) return errorResponse(INVALID, 400);

      const release = () => admin.from('instructor_invites').update({ accepted_at: null, accepted_by: null }).eq('id', invite.id);
      const fullName = clean(body.fullName, 120) || invite.full_name;
      const phone = phoneIn || invite.phone || '';

      const { data: created, error: cErr } = await admin.auth.admin.createUser({
        email, password, email_confirm: true, user_metadata: { full_name: fullName, phone },
      });
      if (cErr || !created.user) {
        await release();
        const msg = (cErr?.message ?? '').toLowerCase();
        if (msg.includes('already') || msg.includes('registered') || msg.includes('exists')) {
          return errorResponse('That email already has an account. Use a different email.', 400);
        }
        if (msg.includes('password')) return errorResponse('Choose a stronger password (10+ characters, not a common one).', 400);
        return errorResponse('We could not create your account. Please try again.', 500);
      }
      const userId = created.user.id;

      try {
        const { error: pErr } = await admin.from('profiles').upsert(
          { id: userId, role: 'instructor', full_name: fullName, phone: phone || null, email }, { onConflict: 'id' });
        if (pErr) throw pErr;

        const row: Record<string, unknown> = { id: userId, worker_type: invite.worker_type, is_active: true };
        if (invite.pay_level_id) {
          const { data: lvl } = await admin.from('pay_levels').select('hourly_rate_cents, travel_rate_cents').eq('id', invite.pay_level_id).maybeSingle();
          if (lvl) {
            row.pay_level_id = invite.pay_level_id;
            row.hourly_rate_cents = lvl.hourly_rate_cents;
            row.travel_rate_cents = lvl.travel_rate_cents ?? null;
          }
        }
        const { error: iErr } = await admin.from('instructor_profiles').upsert(row, { onConflict: 'id' });
        if (iErr) throw iErr;

        await admin.from('instructor_invites').update({ accepted_by: userId }).eq('id', invite.id);
      } catch (e) {
        // Leave nothing half-made: remove the login and free the link so it can be used again.
        await admin.auth.admin.deleteUser(userId);
        await release();
        throw e;
      }
      return successResponse({ ok: true });
    }

    return errorResponse('Unknown action', 400);
  } catch (err) {
    return errorFrom(err);
  }
});
