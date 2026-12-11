// Owner-only: real driving times and distances between addresses, from the Google Routes API.
// The Google key stays here as a Supabase secret (GOOGLE_MAPS_API_KEY) and never reaches the browser.
import { handleCors } from '../_shared/cors.ts';
import { getAuthContext, requireRole } from '../_shared/auth.ts';
import { successResponse, errorResponse, errorFrom } from '../_shared/response.ts';

const MAX_POINTS = 25; // Google allows 625 matrix elements per request (25 x 25) with address waypoints

Deno.serve(async (req) => {
  const cors = handleCors(req);
  if (cors) return cors;

  try {
    requireRole(await getAuthContext(req), ['owner']);

    const key = Deno.env.get('GOOGLE_MAPS_API_KEY');
    if (!key) return errorResponse('Google Maps is not set up yet (missing GOOGLE_MAPS_API_KEY).', 503);

    const { points } = await req.json() as { points?: { id: string; address: string }[] };
    if (!Array.isArray(points) || points.length < 2) return errorResponse('Send at least two addresses', 400);
    if (points.length > MAX_POINTS) return errorResponse(`At most ${MAX_POINTS} addresses per request`, 400);
    if (points.some((p) => !p?.id || typeof p.address !== 'string' || !p.address.trim() || p.address.length > 300)) {
      return errorResponse('Each point needs an id and an address', 400);
    }

    const wp = points.map((p) => ({ waypoint: { address: p.address.trim() } }));
    const res = await fetch('https://routes.googleapis.com/distanceMatrix/v2:computeRouteMatrix', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-Goog-Api-Key': key,
        'X-Goog-FieldMask': 'originIndex,destinationIndex,duration,distanceMeters,condition',
      },
      body: JSON.stringify({ origins: wp, destinations: wp, travelMode: 'DRIVE', routingPreference: 'TRAFFIC_UNAWARE' }),
    });
    const body = await res.json().catch(() => null);
    if (!res.ok) {
      const msg = body?.error?.message ?? `Google returned ${res.status}`;
      return errorResponse(`Google Maps error: ${msg}`, 502);
    }

    const legs: { from: string; to: string; minutes: number; miles: number }[] = [];
    let missing = 0;
    for (const el of Array.isArray(body) ? body : []) {
      if (el.originIndex === el.destinationIndex) continue;
      if (el.condition && el.condition !== 'ROUTE_EXISTS') { missing++; continue; }
      const seconds = Number(String(el.duration ?? '').replace('s', ''));
      if (!Number.isFinite(seconds)) { missing++; continue; }
      legs.push({
        from: points[el.originIndex].id,
        to: points[el.destinationIndex].id,
        minutes: Math.max(1, Math.round(seconds / 60)),
        miles: Math.round((Number(el.distanceMeters ?? 0) / 1609.344) * 10) / 10,
      });
    }
    return successResponse({ legs, missing });
  } catch (err) {
    return errorFrom(err);
  }
});
