import { getSupabaseClient } from './supabase.ts';

export type UserRole = 'client' | 'instructor' | 'owner';

export interface AuthContext {
  userId: string;
  role: UserRole;
  email: string;
}

export async function getAuthContext(req: Request): Promise<AuthContext | null> {
  const supabase = getSupabaseClient(req);
  const { data: { user }, error } = await supabase.auth.getUser();
  
  if (error || !user) return null;
  
  const { data: profile } = await supabase
    .from('profiles')
    .select('role')
    .eq('id', user.id)
    .maybeSingle();
  
  const role: UserRole = profile?.role ?? 'client';
  // A removed (deactivated) instructor is treated as signed out, even while an old login token is still valid.
  if (role === 'instructor') {
    const { data: active } = await supabase.rpc('is_instructor');
    if (!active) return null;
  }

  return {
    userId: user.id,
    role,
    email: user.email ?? '',
  };
}

export function requireRole(ctx: AuthContext | null, allowedRoles: UserRole[]): AuthContext {
  if (!ctx) throw new Error('Unauthorized');
  if (!allowedRoles.includes(ctx.role)) throw new Error('Forbidden');
  return ctx;
}
