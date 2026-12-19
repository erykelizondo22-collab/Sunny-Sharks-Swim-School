// Stripe → Supabase: grants lesson credits after a successful payment.
// Deployed with verify_jwt = false (see config.toml); Stripe's signature is the auth.
import { getServiceRoleClient } from '../_shared/supabase.ts';

const TOLERANCE_SECONDS = 300;

async function hmacHex(secret: string, message: string): Promise<string> {
  const key = await crypto.subtle.importKey(
    'raw',
    new TextEncoder().encode(secret),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign']
  );
  const sig = await crypto.subtle.sign('HMAC', key, new TextEncoder().encode(message));
  return Array.from(new Uint8Array(sig)).map((b) => b.toString(16).padStart(2, '0')).join('');
}

function safeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

async function verifyStripeSignature(payload: string, header: string, secret: string): Promise<boolean> {
  const parts = header.split(',').map((p) => p.split('=') as [string, string]);
  const timestamp = parts.find(([k]) => k === 't')?.[1];
  const signatures = parts.filter(([k]) => k === 'v1').map(([, v]) => v);
  if (!timestamp || signatures.length === 0) return false;

  const age = Math.abs(Date.now() / 1000 - Number(timestamp));
  if (!Number.isFinite(age) || age > TOLERANCE_SECONDS) return false;

  const expected = await hmacHex(secret, `${timestamp}.${payload}`);
  return signatures.some((s) => safeEqual(s, expected));
}

// Bank payments (ACH) confirm days later. While one is pending, mark the package "processing" so it cannot be paid twice.
async function setProcessing(admin: ReturnType<typeof getServiceRoleClient>, creditId: string, on: boolean) {
  const { data } = await admin.from('client_credits').select('metadata').eq('id', creditId).maybeSingle();
  const md: Record<string, unknown> = { ...((data?.metadata as Record<string, unknown>) ?? {}) };
  if (on) md.payment_processing = true; else delete md.payment_processing;
  await admin.from('client_credits').update({ metadata: md }).eq('id', creditId);
}

Deno.serve(async (req) => {
  if (req.method !== 'POST') return new Response('Method not allowed', { status: 405 });

  // Live signing secret, plus an optional test-mode one (STRIPE_TEST_WEBHOOK_SECRET) so test purchases
  // made by the emails in STRIPE_TEST_EMAILS are recorded while the live site stays live.
  const secrets = [Deno.env.get('STRIPE_WEBHOOK_SECRET'), Deno.env.get('STRIPE_TEST_WEBHOOK_SECRET')]
    .filter((x): x is string => !!x);
  const signature = req.headers.get('stripe-signature');
  const payload = await req.text();

  let valid = false;
  if (signature) {
    for (const secret of secrets) {
      if (await verifyStripeSignature(payload, signature, secret)) { valid = true; break; }
    }
  }
  if (!valid) return new Response('Invalid signature', { status: 400 });

  try {
    const event = JSON.parse(payload);

    if (event.type === 'checkout.session.async_payment_failed') {
      const cid = event.data.object?.metadata?.credit_id;
      if (cid) await setProcessing(getServiceRoleClient(), cid, false);
      return new Response(JSON.stringify({ received: true }), { status: 200 });
    }

    if (
      event.type === 'checkout.session.completed' ||
      event.type === 'checkout.session.async_payment_succeeded'
    ) {
      const session = event.data.object;
      if (session.payment_status !== 'paid') {
        if (event.type === 'checkout.session.completed' && session.metadata?.credit_id) {
          await setProcessing(getServiceRoleClient(), session.metadata.credit_id, true);
        }
        return new Response(JSON.stringify({ received: true, skipped: 'unpaid' }), { status: 200 });
      }

      const clientId = session.metadata?.client_id;
      const packageId = session.metadata?.package_id;
      if (!clientId || !packageId) {
        return new Response('Missing metadata', { status: 400 });
      }

      const admin = getServiceRoleClient();

      // "Pay now" on a package the owner added: mark THAT package paid by card instead of creating a new one.
      // The extra "payment_status = unpaid" check means a Stripe retry (or a second payment for the same package)
      // can never mark it twice; a second payment falls through below and becomes its own package so the family
      // is never short-changed (the owner can refund it from Stripe).
      // One payment covering several packages (a family paying for more than one child in a group lesson)
      const multiIds = String(session.metadata?.credit_ids ?? '').split(',').map((x: string) => x.trim()).filter(Boolean);
      if (multiIds.length) {
        const done: string[] = [];
        for (let i = 0; i < multiIds.length; i++) {
          const { data: paid, error: payErr } = await admin.from('client_credits')
            .update({
              payment_status: 'paid',
              payment_method: 'card',
              paid_at: new Date().toISOString(),
              stripe_checkout_session_id: i === 0 ? session.id : `${session.id}#${i + 1}`,
              stripe_payment_intent_id: session.payment_intent ?? null,
            })
            .eq('id', multiIds[i])
            .eq('client_id', clientId)
            .eq('payment_status', 'unpaid')
            .select('id');
          if (payErr && payErr.code !== '23505') throw payErr;
          if (paid && paid.length > 0) done.push(paid[0].id);
        }
        return new Response(JSON.stringify({ received: true, credits: done }), { status: 200 });
      }

      const creditId = session.metadata?.credit_id;
      if (creditId) {
        const { data: paid, error: payErr } = await admin.from('client_credits')
          .update({
            payment_status: 'paid',
            payment_method: 'card',
            paid_at: new Date().toISOString(),
            amount_cents: session.amount_total ?? undefined,
            stripe_checkout_session_id: session.id,
            stripe_payment_intent_id: session.payment_intent ?? null,
          })
          .eq('id', creditId)
          .eq('client_id', clientId)
          .eq('payment_status', 'unpaid')
          .select('id');
        if (payErr && payErr.code !== '23505') throw payErr;
        if (paid && paid.length > 0) {
          await setProcessing(admin, creditId, false);
          return new Response(JSON.stringify({ received: true, credit: paid[0].id }), { status: 200 });
        }
        // Not updated: already paid (a retry of this same event) or paid another way. Continue; the insert below
        // is rejected as a duplicate for a retry, and creates a new package for a genuine second payment.
      }

      const { data: pkg, error: pkgError } = await admin
        .from('packages')
        .select('lesson_count')
        .eq('id', packageId)
        .single();
      if (pkgError) throw pkgError;

      const { data: credit, error } = await admin.from('client_credits').insert({
        client_id: clientId,
        package_id: packageId,
        total_lessons: pkg.lesson_count,
        remaining_lessons: pkg.lesson_count,
        stripe_checkout_session_id: session.id,
        stripe_payment_intent_id: session.payment_intent ?? null,
      }).select('id').single();

      // 23505 = unique violation: Stripe retried an event we already handled. Fine.
      if (error && error.code !== '23505') throw error;

      // Group split-pay: mark this family's share as paid
      const groupId = session.metadata?.group_id;
      if (groupId && credit?.id) {
        const { error: gErr } = await admin.rpc('mark_group_member_paid', {
          p_group: groupId, p_client: clientId, p_credit: credit.id,
        });
        if (gErr) throw gErr;
      }
    }

    return new Response(JSON.stringify({ received: true }), { status: 200 });
  } catch (err) {
    console.error('stripe-webhook error', err);
    // Non-2xx makes Stripe retry later
    return new Response('Webhook handler failed', { status: 500 });
  }
});
