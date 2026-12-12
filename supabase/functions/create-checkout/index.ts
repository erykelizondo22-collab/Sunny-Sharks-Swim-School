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
    if (!useTest && !pkg.stripe_price_id) {
      return errorResponse('Package not configured for checkout (missing Stripe price)', 500);
    }

    // Live prices don't exist in test mode, so test checkouts build the price inline from the package.
    const priceFields: Record<string, string> = useTest
      ? {
          'line_items[0][price_data][currency]': 'usd',
          'line_items[0][price_data][unit_amount]': String(pkg.price_cents),
          'line_items[0][price_data][product_data][name]': `TEST - ${pkg.name}`,
        }
      : { 'line_items[0][price]': pkg.stripe_price_id };

    const sessionRes = await fetch('https://api.stripe.com/v1/checkout/sessions', {
      method: 'POST',
      headers: {
        'Authorization': `Bearer ${stripeSecret}`,
        'Content-Type': 'application/x-www-form-urlencoded',
      },
      body: new URLSearchParams({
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
