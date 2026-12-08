import { handleCors } from '../_shared/cors.ts';
import { getSupabaseClient } from '../_shared/supabase.ts';
import { getAuthContext, requireRole } from '../_shared/auth.ts';
import { successResponse, errorResponse } from '../_shared/response.ts';

Deno.serve(async (req) => {
  const cors = handleCors(req);
  if (cors) return cors;

  try {
    const auth = await getAuthContext(req);
    requireRole(auth, ['client']);
    
    const supabase = getSupabaseClient(req);
    const body = await req.json();
    const { packageId, successUrl, cancelUrl } = body;
    
    if (!packageId || !successUrl || !cancelUrl) {
      return errorResponse('Missing required fields', 400);
    }
    
    // Get package with Stripe price ID
    const { data: pkg, error: pkgError } = await supabase
      .from('packages')
      .select('id, name, price_cents, stripe_price_id')
      .eq('id', packageId)
      .eq('is_active', true)
      .single();
    
    if (pkgError || !pkg) return errorResponse('Package not found', 404);
    if (!pkg.stripe_price_id) return errorResponse('Package not configured for checkout', 500);
    
    // Get or create Stripe customer
    const { data: profile } = await supabase
      .from('profiles')
      .select('email, full_name')
      .eq('id', auth.userId)
      .single();
    
    const stripeSecret = Deno.env.get('STRIPE_SECRET_KEY');
    if (!stripeSecret) return errorResponse('Stripe not configured', 500);
    
    // Create Stripe Checkout Session
    const sessionRes = await fetch('https://api.stripe.com/v1/checkout/sessions', {
      method: 'POST',
      headers: {
        'Authorization': `Bearer ${stripeSecret}`,
        'Content-Type': 'application/x-www-form-urlencoded',
      },
      body: new URLSearchParams({
        'mode': 'payment',
        'customer_email': profile?.email ?? auth.email,
        'line_items[0][price]': pkg.stripe_price_id,
        'line_items[0][quantity]': '1',
        'success_url': successUrl,
        'cancel_url': cancelUrl,
        'metadata[client_id]': auth.userId,
        'metadata[package_id]': pkg.id,
      }),
    });
    
    const session = await sessionRes.json();
    if (!sessionRes.ok) throw new Error(session.error?.message ?? 'Stripe error');
    
    // Create pending credit record
    const { error: creditError } = await supabase
      .from('client_credits')
      .insert({
        client_id: auth.userId,
        package_id: pkg.id,
        total_lessons: (await supabase.from('packages').select('lesson_count').eq('id', pkg.id).single()).data?.lesson_count ?? 0,
        remaining_lessons: (await supabase.from('packages').select('lesson_count').eq('id', pkg.id).single()).data?.lesson_count ?? 0,
        stripe_checkout_session_id: session.id,
      });
    
    if (creditError) throw creditError;
    
    return successResponse({ checkoutUrl: session.url, sessionId: session.id });
  } catch (err) {
    return errorResponse(err.message, 500);
  }
});
