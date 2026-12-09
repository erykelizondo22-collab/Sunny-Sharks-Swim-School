import { handleCors } from '../_shared/cors.ts';
import { getSupabaseClient } from '../_shared/supabase.ts';
import { successResponse, errorFrom } from '../_shared/response.ts';

Deno.serve(async (req) => {
  const cors = handleCors(req);
  if (cors) return cors;

  try {
    const supabase = getSupabaseClient(req);
    const { data, error } = await supabase
      .from('packages')
      .select('id, name, lesson_count, price_cents, description, features, display_order')
      .eq('is_active', true)
      .order('display_order');
    if (error) throw error;

    // Sanitized (no Stripe price IDs)
    const packages = (data ?? []).map((p) => ({
      id: p.id,
      name: p.name,
      lessonCount: p.lesson_count,
      priceCents: p.price_cents,
      priceDisplay: `$${(p.price_cents / 100).toFixed(2)}`,
      description: p.description,
      features: Array.isArray(p.features) ? p.features : [],
    }));

    return successResponse(packages);
  } catch (err) {
    return errorFrom(err);
  }
});
