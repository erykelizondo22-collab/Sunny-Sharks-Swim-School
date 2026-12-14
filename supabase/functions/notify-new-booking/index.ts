// Emails the owner when a family books lessons. Called by a database trigger (via pg_net) with only a booking id.
// Public on purpose (the trigger has no login), so it only ever emails the owner, only once per booking, and only
// reveals nothing to the caller.
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const esc = (s: unknown) =>
  String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]!));

const tz = 'America/New_York';
const dayFmt = (d: string) =>
  new Date(d).toLocaleDateString('en-US', { weekday: 'short', month: 'short', day: 'numeric', year: 'numeric', timeZone: tz });
const timeFmt = (d: string) =>
  new Date(d).toLocaleTimeString('en-US', { hour: 'numeric', minute: '2-digit', timeZone: tz });

Deno.serve(async (req) => {
  const json = (body: unknown, status = 200) =>
    new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } });
  try {
    const { booking_id } = await req.json().catch(() => ({}));
    if (!booking_id || typeof booking_id !== 'string') return json({ ok: false, error: 'booking_id required' }, 400);

    const resendKey = Deno.env.get('RESEND_API_KEY');
    if (!resendKey) return json({ ok: true, skipped: 'email not set up yet' });

    const db = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, {
      auth: { persistSession: false },
    });

    const { data: first } = await db.from('bookings').select('id, client_id, created_at').eq('id', booking_id).maybeSingle();
    if (!first) return json({ ok: true, skipped: 'not found' });

    // Claim every not-yet-announced lesson this family just booked, so one booking session = one email
    const since = new Date(new Date(first.created_at).getTime() - 10 * 60 * 1000).toISOString();
    const { data: claimed, error: claimErr } = await db
      .from('bookings')
      .update({ owner_notified_at: new Date().toISOString() })
      .eq('client_id', first.client_id)
      .is('owner_notified_at', null)
      .gte('created_at', since)
      .select('id, scheduled_start, scheduled_end, window_start, window_end, time_pending, swimmer_id, address_id, package_id, status');
    if (claimErr) throw claimErr;
    if (!claimed || claimed.length === 0) return json({ ok: true, skipped: 'already sent' });

    const ids = claimed.map((b) => b.id);
    const release = () => db.from('bookings').update({ owner_notified_at: null }).in('id', ids);

    try {
      const [{ data: client }, { data: swimmers }, { data: addrs }, { data: pkgs }] = await Promise.all([
        db.from('profiles').select('full_name, email, phone').eq('id', first.client_id).maybeSingle(),
        db.from('swimmers').select('id, nickname').in('id', [...new Set(claimed.map((b) => b.swimmer_id))]),
        db.from('client_addresses').select('id, address_line1, city, state, zip_code').in('id', [...new Set(claimed.map((b) => b.address_id))]),
        db.from('packages').select('id, name').in('id', [...new Set(claimed.map((b) => b.package_id).filter(Boolean))]),
      ]);
      const swimmerName = (id: string) => swimmers?.find((s) => s.id === id)?.nickname ?? 'Swimmer';
      const addr = (id: string) => {
        const a = addrs?.find((x) => x.id === id);
        return a ? `${a.address_line1}, ${a.city}, ${a.state} ${a.zip_code}` : '';
      };
      const pkgName = (id: string | null) => (id ? pkgs?.find((p) => p.id === id)?.name ?? id : '');

      const rows = [...claimed].sort((a, b) => a.scheduled_start.localeCompare(b.scheduled_start));
      const lines = rows.map((b) => {
        const when =
          b.time_pending && b.window_start && b.window_end
            ? `${dayFmt(b.window_start)}, between ${timeFmt(b.window_start)} and ${timeFmt(b.window_end)} (time to be set)`
            : `${dayFmt(b.scheduled_start)} at ${timeFmt(b.scheduled_start)}`;
        return `<li>${esc(when)} — ${esc(swimmerName(b.swimmer_id))}</li>`;
      });
      const first0 = rows[0];
      const site = Deno.env.get('SITE_URL') || 'https://www.sunnysharks.com';
      const clientName = client?.full_name || client?.email || 'A family';
      const html = `<div style="font-family:system-ui,sans-serif;max-width:560px">
<h2 style="margin:0 0 8px">New booking from ${esc(clientName)}</h2>
<p style="margin:0 0 12px">${rows.length} lesson${rows.length === 1 ? '' : 's'} requested${pkgName(first0.package_id) ? ` (${esc(pkgName(first0.package_id))})` : ''}:</p>
<ul>${lines.join('')}</ul>
<p><b>Where:</b> ${esc(addr(first0.address_id))}</p>
<p><b>Contact:</b> ${esc(client?.email ?? '')}${client?.phone ? ` · ${esc(client.phone)}` : ''}</p>
<p><a href="${esc(site)}/owner/lessons">Open lessons</a></p></div>`;

      const to = Deno.env.get('NOTIFY_EMAIL') || 'erykelizondo@gmail.com';
      const from = Deno.env.get('NOTIFY_FROM') || 'Sunny Sharks <onboarding@resend.dev>';
      const resp = await fetch('https://api.resend.com/emails', {
        method: 'POST',
        headers: { Authorization: `Bearer ${resendKey}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({
          from,
          to: [to],
          subject: `New booking: ${clientName}, ${rows.length} lesson${rows.length === 1 ? '' : 's'} starting ${dayFmt(first0.scheduled_start)}`,
          html,
        }),
      });
      if (!resp.ok) throw new Error(`Email service said ${resp.status}: ${(await resp.text()).slice(0, 200)}`);
      return json({ ok: true, sent: rows.length });
    } catch (e) {
      await release();
      throw e;
    }
  } catch (e) {
    console.error('notify-new-booking failed', e instanceof Error ? e.message : e);
    return json({ ok: false, error: 'could not send' }, 500);
  }
});
