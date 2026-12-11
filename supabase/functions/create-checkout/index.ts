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

    const { packageId, groupId, successUrl, cancelUrl } = await req.json();
    if (!packageId || !successUrl || !cancelUrl) {
      return errorResponse('Missing required fields', 400);
    }

    // Only allow redirects back to our own site (set SITE_URL, e.g. https://yourdomain.com)
    const siteUrl = Deno.env.get('SITE_URL');
    if (siteUrl && !(String(successUrl).startsWith(siteUrl) && String(cancelUrl).startsWith(siteUrl))) {
      return errorResponse('Invalid redirect URL', 400);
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
    if (!pkg.stripe_price_id) return errorResponse('Package not configured for checkout (missing Stripe price)', 500);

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
    } else if (pkg.id === 'group_8') {
      return errorResponse('Group lessons are paid from inside a group', 400);
    }

    const stripeSecret = Deno.env.get('STRIPE_SECRET_KEY');
    if (!stripeSecret) return errorResponse('Stripe not configured', 500);

    const { data: profile } = await supabase
      .from('profiles')
      .select('email')
      .eq('id', auth.userId)
      .maybeSingle();

    // Convenience fee: grossed up so the fee itself is also covered. Defaults to Stripe's 2.9% + 30c;
    // set CONVENIENCE_FEE_PCT=0 and CONVENIENCE_FEE_FIXED_CENTS=0 (Supabase secrets) to turn it off.
    const feePct = Number(Deno.env.get('CONVENIENCE_FEE_PCT') ?? '2.9') / 100;
    const feeFixed = Number(Deno.env.get('CONVENIENCE_FEE_FIXED_CENTS') ?? '30');
    const feeCents = (feePct > 0 || feeFixed > 0) && feePct < 0.2
      ? Math.max(0, Math.ceil((pkg.price_cents + feeFixed) / (1 - feePct)) - pkg.price_cents)
      : 0;

    const sessionRes = await fetch('https://api.stripe.com/v1/checkout/sessions', {
      method: 'POST',
      headers: {
        'Authorization': `Bearer ${stripeSecret}`,
        'Content-Type': 'application/x-www-form-urlencoded',
      },
      body: new URLSearchParams({
        'mode': 'payment',
        'customer_email': profile?.email ?? auth.email,
        'client_reference_id': auth.userId,
        'line_items[0][price]': pkg.stripe_price_id,
        'line_items[0][quantity]': '1',
        ...(feeCents > 0 ? {
          'line_items[1][price_data][currency]': 'usd',
          'line_items[1][price_data][unit_amount]': String(feeCents),
          'line_items[1][price_data][product_data][name]': 'Convenience fee (card processing)',
          'line_items[1][quantity]': '1',
        } : {}),
        'success_url': successUrl,
        'cancel_url': cancelUrl,
        'metadata[client_id]': auth.userId,
        'metadata[package_id]': pkg.id,
        ...(groupId ? { 'metadata[group_id]': String(groupId) } : {}),
      }),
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
