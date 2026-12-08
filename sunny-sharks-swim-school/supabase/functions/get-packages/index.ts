import { handleCors } from '../_shared/cors.ts';
import { getSupabaseClient } from '../_shared/supabase.ts';
import { successResponse, errorResponse } from '../_shared/response.ts';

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
    
    // Return sanitized package data (no Stripe price IDs exposed)
    const packages = data.map(p => ({
      id: p.id,
      name: p.name,
      lessonCount: p.lesson_count,
      priceCents: p.price_cents,
      priceDisplay: `$${(p.price_cents / 100).toFixed(2)}`,
      description: p.description,
      features: p.features,
    }));
    
    return successResponse(packages);
  } catch (err) {
    return errorResponse(err.message, 500);
  }
});
