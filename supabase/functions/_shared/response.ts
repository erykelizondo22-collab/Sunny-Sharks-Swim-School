import { corsHeaders } from './cors.ts';

export function successResponse<T>(data: T, status = 200): Response {
  return new Response(JSON.stringify({ success: true, data }), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  });
}

export function errorResponse(message: string, status = 400): Response {
  return new Response(JSON.stringify({ success: false, error: message }), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  });
}

/** Turn anything thrown (Error, PostgREST error object, string) into a response. */
export function errorFrom(err: unknown): Response {
  const message =
    err instanceof Error
      ? err.message
      : typeof err === 'object' && err !== null && 'message' in err
        ? String((err as { message: unknown }).message)
        : String(err);
  const status = message === 'Unauthorized' ? 401 : message === 'Forbidden' ? 403 : 500;
  return errorResponse(message, status);
}
