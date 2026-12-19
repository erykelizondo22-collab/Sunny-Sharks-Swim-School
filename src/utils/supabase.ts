// =============================================================================
// Frontend Supabase Client & API Helpers
// =============================================================================

import { createClient } from '@supabase/supabase-js';
import type { SiteConfig, ClientDashboard, InstructorSchedule, PayoutSummary, Package } from '../types';

const supabaseUrl = import.meta.env.VITE_SUPABASE_URL;
const supabaseAnonKey = import.meta.env.VITE_SUPABASE_ANON_KEY;

if (!supabaseUrl || !supabaseAnonKey) {
  throw new Error('Missing Supabase environment variables');
}

// "Stay signed in": on (default) keeps the login on this device until they sign out; off keeps it only until the browser/app is closed.
const REMEMBER_KEY = 'ss-stay-signed-in';
export function getStaySignedIn(): boolean {
  try { return localStorage.getItem(REMEMBER_KEY) !== '0'; } catch { return true; }
}
export function setStaySignedIn(on: boolean) {
  try { localStorage.setItem(REMEMBER_KEY, on ? '1' : '0'); } catch { /* storage blocked */ }
}
const authStorage = {
  getItem: (k: string) => { try { return localStorage.getItem(k) ?? sessionStorage.getItem(k); } catch { return null; } },
  setItem: (k: string, v: string) => {
    try {
      if (getStaySignedIn()) { localStorage.setItem(k, v); sessionStorage.removeItem(k); }
      else { sessionStorage.setItem(k, v); localStorage.removeItem(k); }
    } catch { /* storage blocked */ }
  },
  removeItem: (k: string) => { try { localStorage.removeItem(k); sessionStorage.removeItem(k); } catch { /* storage blocked */ } },
};

export const supabase = createClient(supabaseUrl, supabaseAnonKey, {
  auth: { persistSession: true, autoRefreshToken: true, storage: authStorage },
});

// =============================================================================
// Public API Functions (wrap Edge Functions)
// =============================================================================

async function callFunction<T>(name: string, options?: RequestInit): Promise<T> {
  const { data: { session } } = await supabase.auth.getSession();
  const res = await fetch(`${supabaseUrl}/functions/v1/${name}`, {
    ...options,
    headers: {
      'Content-Type': 'application/json',
      apikey: supabaseAnonKey,
      // Logged-out visitors must send the anon key, not an empty token (empty => 401)
      'Authorization': `Bearer ${session?.access_token ?? supabaseAnonKey}`,
      ...options?.headers,
    },
  });

  let json: any = null;
  try { json = await res.json(); } catch { /* non-JSON response */ }
  if (!res.ok || !json?.success) {
    throw new Error(json?.error ?? json?.message ?? `Request failed (${res.status})`);
  }
  return json.data;
}

// Public (no auth required)
const CONFIG_KEYS = ['theme', 'packages', 'policies', 'branding', 'layout', 'content'] as const;

export async function getSiteConfig(): Promise<SiteConfig> {
  // Read the table directly (it is public-read), so owner edits to any key show up without
  // depending on which version of the get-site-config edge function is deployed.
  const { data, error } = await supabase.from('site_config').select('key, value').in('key', [...CONFIG_KEYS]);
  if (!error && data && data.length) {
    const out: Record<string, unknown> = {};
    for (const row of data as { key: string; value: unknown }[]) out[row.key] = row.value;
    return out as unknown as SiteConfig;
  }
  return callFunction<SiteConfig>('get-site-config');
}

export async function getPackages(): Promise<Package[]> {
  return callFunction<Package[]>('get-packages');
}

export async function getZones(): Promise<any[]> {
  return callFunction<any[]>('get-zones');
}

export async function getMediaUrl(slot: string): Promise<{ url: string }> {
  return callFunction<{ url: string }>(`get-media-url?slot=${encodeURIComponent(slot)}`);
}

// Client Portal
export async function createCheckout(params: {
  packageId?: string;
  creditIds?: string[]; // pay several group packages (one family, several kids) in a single payment
  creditId?: string; // pay a package the owner already added (it is marked paid instead of creating a new one)
  groupId?: string;
  successUrl: string;
  cancelUrl: string;
}): Promise<{ checkoutUrl: string; sessionId: string }> {
  return callFunction('create-checkout', { method: 'POST', body: JSON.stringify(params) });
}

export async function getClientDashboard(): Promise<ClientDashboard> {
  return callFunction<ClientDashboard>('get-client-dashboard');
}

export async function rescheduleBooking(bookingId: string, newStartTime: string, newEndTime: string) {
  return callFunction('reschedule-booking', { method: 'POST', body: JSON.stringify({ bookingId, newStartTime, newEndTime }) });
}

// Instructor Portal
export async function getInstructorSchedule(date?: string): Promise<InstructorSchedule> {
  const params = date ? `?date=${date}` : '';
  return callFunction<InstructorSchedule>(`get-instructor-schedule${params}`);
}

export async function completeLesson(params: {
  bookingId: string;
  status: 'completed' | 'weather_hold' | 'no_show';
  startedAt?: string;
  endedAt?: string;
  skillsCovered?: string[];
  progressNotes?: string;
  nextFocus?: string;
  mileageMiles?: number;
  weatherFlag?: boolean;
  safetyIncident?: boolean;
  incidentNotes?: string;
}) {
  return callFunction('complete-lesson', { method: 'POST', body: JSON.stringify(params) });
}

// Owner Portal
export async function uploadMedia(file: File, slot: string, altText?: string) {
  const formData = new FormData();
  formData.append('file', file);
  formData.append('slot', slot);
  if (altText) formData.append('alt_text', altText);
  
  const { data: { session } } = await supabase.auth.getSession();
  const res = await fetch(`${supabaseUrl}/functions/v1/upload-media`, {
    method: 'POST',
    headers: { apikey: supabaseAnonKey, 'Authorization': `Bearer ${session?.access_token ?? supabaseAnonKey}` },
    body: formData,
  });
  const json = await res.json();
  if (!res.ok || !json.success) throw new Error(json.error ?? 'Upload failed');
  return json.data;
}

/** Owner-only account actions that need the service role (create a login, change a login email). */
export async function ownerManageUser(body: Record<string, unknown>): Promise<any> {
  return callFunction('owner-manage-user', { method: 'POST', body: JSON.stringify(body) });
}

/** Text-a-link instructor invites: owner "create"; public "lookup" and "accept" (used by the /join page). */
export async function instructorInvite<T = any>(body: Record<string, unknown>): Promise<T> {
  return callFunction<T>('instructor-invite', { method: 'POST', body: JSON.stringify(body) });
}

/** Owner-only: real driving times between addresses via Google Maps (key is a server-side secret). */
export async function ownerRouteMatrix(points: { id: string; address: string }[]): Promise<{ legs: { from: string; to: string; minutes: number; miles: number }[]; missing: number }> {
  return callFunction('owner-route-matrix', { method: 'POST', body: JSON.stringify({ points }) });
}

export async function ownerDispatch(action: 'assign' | 'unassign' | 'optimize', params: Record<string, unknown>) {
  return callFunction('owner-dispatch', { method: 'POST', body: JSON.stringify({ action, ...params }) });
}

export async function getOwnerPayouts(start?: string, end?: string): Promise<PayoutSummary> {
  const params = new URLSearchParams();
  if (start) params.set('start', start);
  if (end) params.set('end', end);
  return callFunction<PayoutSummary>(`owner-payouts?${params.toString()}`);
}

// Auth Helpers
export async function signUp(email: string, password: string, metadata: { full_name?: string; phone?: string; referral_code?: string }) {
  const { data, error } = await supabase.auth.signUp({ email, password, options: { data: metadata } });
  if (error) throw error;
  return data;
}

export async function signIn(email: string, password: string) {
  const { data, error } = await supabase.auth.signInWithPassword({ email, password });
  if (error) throw error;
  return data;
}

export async function signOut() {
  const { error } = await supabase.auth.signOut({ scope: 'local' });
  if (error) throw error;
}

export async function getCurrentUser() {
  const { data: { user } } = await supabase.auth.getUser();
  return user;
}

export function onAuthStateChange(callback: (user: unknown) => void) {
  return supabase.auth.onAuthStateChange((_event, session) => callback(session?.user ?? null));
}
