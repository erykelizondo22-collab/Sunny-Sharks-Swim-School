import { handleCors } from '../_shared/cors.ts';
import { getSupabaseClient } from '../_shared/supabase.ts';
import { getAuthContext, requireRole } from '../_shared/auth.ts';
import { successResponse, errorResponse, errorFrom } from '../_shared/response.ts';

Deno.serve(async (req) => {
  const cors = handleCors(req);
  if (cors) return cors;

  try {
    const auth = requireRole(await getAuthContext(req), ['client']);
    const supabase = getSupabaseClient(req);

    const body = await req.json();
    const { groupId, creditId, successUrl, cancelUrl } = body;
    let packageId = body.packageId;
    const creditIds: string[] = Array.isArray(body.creditIds) ? [...new Set<string>(body.creditIds.map(String))] : [];
    if ((!packageId && !creditId && !creditIds.length) || !successUrl || !cancelUrl) {
      return errorResponse('Missing required fields', 400);
    }

    // Only allow redirects back to our own site (set SITE_URL, e.g. https://yourdomain.com)
    const siteUrl = Deno.env.get('SITE_URL');
    if (siteUrl && !(String(successUrl).startsWith(siteUrl) && String(cancelUrl).startsWith(siteUrl))) {
      return errorResponse('Invalid redirect URL', 400);
    }

    // "Pay now" on a package the owner already added: charge exactly that package. The webhook then marks it
    // paid instead of creating a second one. Only the family it belongs to can pay it, and only while it is unpaid.
    let credit: { id: string; package_id: string; amount_cents: number | null } | null = null;
    let crewCredit = false;
    // Several group packages at once (a family with more than one child in the same group): one payment for all of them.
    let multi: { id: string; amount_cents: number | null }[] = [];
    if (creditIds.length) {
      if (creditIds.length > 8) return errorResponse('Too many packages in one payment', 400);
      const { data: cs, error: csErr } = await supabase
        .from('client_credits')
        .select('id, client_id, package_id, payment_status, amount_cents, is_active, metadata')
        .in('id', creditIds);
      if (csErr) throw csErr;
      if (!cs || cs.length !== creditIds.length || cs.some((x: any) => x.client_id !== auth.userId)) return errorResponse('Package not found', 404);
      if (cs.some((x: any) => x.payment_status !== 'unpaid' || x.is_active === false)) {
        return errorResponse('One of these packages is already paid or is no longer waiting for payment', 400);
      }
      if (cs.some((x: any) => x.package_id !== 'group_8' || !x.metadata?.crew_id)) return errorResponse('These packages cannot be paid together', 400);
      multi = cs.map((x: any) => ({ id: x.id, amount_cents: x.amount_cents }));
      crewCredit = true;
      packageId = 'group_8';
    }
    if (creditId) {
      const { data: c, error: cErr } = await supabase
        .from('client_credits')
        .select('id, client_id, package_id, payment_status, amount_cents, is_active, metadata')
        .eq('id', creditId)
        .maybeSingle();
      if (cErr) throw cErr;
      if (!c || c.client_id !== auth.userId) return errorResponse('Package not found', 404);
      if (c.payment_status !== 'unpaid' || c.is_active === false) {
        return errorResponse('This package is already paid or is no longer waiting for payment', 400);
      }
      if ((c as any).metadata?.payment_processing) {
        return errorResponse('Your bank payment is still processing. Your lessons unlock as soon as it clears.', 400);
      }
      if (groupId) return errorResponse('Group lessons are paid from inside a group', 400);
      credit = c;
      crewCredit = !!(c as any).metadata?.crew_id;
      packageId = c.package_id;
    }

    const { data: pkg, error: pkgError } = await supabase
      .from('packages')
      .select('id, name, lesson_count, price_cents, stripe_price_id')
      .eq('id', packageId)
      .eq('is_active', true)
      .maybeSingle();
    if (pkgError) throw pkgError;
    if (!pkg) return errorResponse('Package not found', 404);
    if (!pkg.lesson_count) return errorResponse('This package is not available for online checkout', 400);
    // The owner can change the amount on a package he adds; if it differs from the list price, charge that amount.
    const chargeCents = multi.length
      ? multi.reduce((t, x) => t + (x.amount_cents && x.amount_cents > 0 ? x.amount_cents : pkg.price_cents), 0)
      : credit && credit.amount_cents && credit.amount_cents > 0 ? credit.amount_cents : pkg.price_cents;
    const customAmount = multi.length > 0 || (!!credit && chargeCents !== pkg.price_cents);
    const productName = multi.length ? `${pkg.name} - ${multi.length} children` : pkg.name;

    // Group split-pay: the buyer must be an unpaid member of the group, and the group's package is what gets charged
    if (groupId) {
      const { data: member } = await supabase
        .from('lesson_group_members')
        .select('paid, lesson_groups(package_id)')
        .eq('group_id', groupId)
        .eq('client_id', auth.userId)
        .maybeSingle();
      if (!member) return errorResponse('You are not a member of that group', 403);
      if (member.paid) return errorResponse('You have already paid your share', 400);
      const gp = (member as any).lesson_groups?.package_id;
      if (gp !== pkg.id) return errorResponse('Wrong package for this group', 400);
    } else if (pkg.id === 'group_8' && !crewCredit) {
      return errorResponse('Group lessons are paid from inside a group', 400);
    }

    const { data: profile } = await supabase
      .from('profiles')
      .select('email')
      .eq('id', auth.userId)
      .maybeSingle();
    const buyerEmail = profile?.email ?? auth.email;

    // Test payments: ONLY the emails listed in STRIPE_TEST_EMAILS (comma separated) are charged through
    // Stripe test mode, so you can try checkout with card 4242 4242 4242 4242 while the live site keeps
    // taking real payments for everyone else. Needs STRIPE_TEST_SECRET_KEY to be set.
    const testKey = Deno.env.get('STRIPE_TEST_SECRET_KEY');
    const testEmails = (Deno.env.get('STRIPE_TEST_EMAILS') ?? '')
      .split(',').map((e) => e.trim().toLowerCase()).filter(Boolean);
    const useTest = !!testKey && !!buyerEmail && testEmails.includes(String(buyerEmail).toLowerCase());

    const stripeSecret = useTest ? testKey : Deno.env.get('STRIPE_SECRET_KEY');
    if (!stripeSecret) return errorResponse('Stripe not configured', 500);
    if (!useTest && !customAmount && !pkg.stripe_price_id) {
      return errorResponse('Package not configured for checkout (missing Stripe price)', 500);
    }

    // Live prices don't exist in test mode, so test checkouts build the price inline from the package.
    const priceFields: Record<string, string> = (useTest || customAmount)
      ? {
          'line_items[0][price_data][currency]': 'usd',
          'line_items[0][price_data][unit_amount]': String(chargeCents),
          'line_items[0][price_data][product_data][name]': useTest ? `TEST - ${productName}` : productName,
        }
      : { 'line_items[0][price]': pkg.stripe_price_id };

    const baseParams: Record<string, string> = {
      'mode': 'payment',
      'customer_email': buyerEmail,
      'client_reference_id': auth.userId,
      ...priceFields,
      'line_items[0][quantity]': '1',
      'success_url': successUrl,
      'cancel_url': cancelUrl,
      'metadata[client_id]': auth.userId,
      'metadata[package_id]': pkg.id,
      ...(groupId ? { 'metadata[group_id]': String(groupId) } : {}),
      ...(credit ? { 'metadata[credit_id]': credit.id } : {}),
      ...(multi.length ? { 'metadata[credit_ids]': multi.map((x) => x.id).join(',') } : {}),
    };
    // Card only (includes Apple Pay and Google Pay). Buy-now-pay-later options like Klarna cost the school more
    // per sale, and bank payments are slow and can fail later, so neither is offered.
    const params = new URLSearchParams(baseParams);
    params.append('allowed_payment_method_types[0]', 'card');
    const sessionRes = await fetch('https://api.stripe.com/v1/checkout/sessions', {
      method: 'POST',
      headers: { 'Authorization': `Bearer ${stripeSecret}`, 'Content-Type': 'application/x-www-form-urlencoded' },
      body: params,
    });
    const session = await sessionRes.json();
    if (!sessionRes.ok) throw new Error(session.error?.message ?? 'Stripe error');

    // NOTE: credits are NOT created here. They are created by the stripe-webhook
    // function once Stripe confirms the payment.
    return successResponse({ checkoutUrl: session.url, sessionId: session.id });
  } catch (err) {
    return errorFrom(err);
  }
});
