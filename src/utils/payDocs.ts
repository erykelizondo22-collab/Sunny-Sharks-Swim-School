// Printable pay receipts and year-end earnings statements, built from recorded payroll payments.
// They open in a new tab ready to print or "Save as PDF". They are records of payment, NOT IRS tax forms.
import { money, fmtDate } from '@/utils/format'
import { methodLabel } from '@/utils/payroll'

export interface DocContext {
  business: string
  email?: string
  phone?: string
  area?: string
  worker: string
}

const esc = (s: unknown) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c] as string))
const day = (d: string) => new Date(`${d}T12:00:00`).toLocaleDateString('en-US', { month: 'short', day: 'numeric', year: 'numeric' })
const grossOf = (p: any) => (p.wages_cents ?? 0) + (p.mileage_cents ?? 0) + (p.adjustments_cents ?? 0)
const isContractor = (p: any) => p.worker_type === 'contractor'
const taxOf = (p: any) => (isContractor(p) ? p.set_aside_cents : p.withheld_cents) ?? 0

const STYLE = `
  *{box-sizing:border-box} body{font:14px/1.5 -apple-system,Segoe UI,Roboto,Helvetica,Arial,sans-serif;color:#111;margin:0;padding:32px;background:#fff}
  .sheet{max-width:760px;margin:0 auto} h1{font-size:22px;margin:0} h2{font-size:15px;margin:24px 0 8px}
  .muted{color:#555} .row{display:flex;justify-content:space-between;gap:16px} .top{border-bottom:2px solid #111;padding-bottom:12px;margin-bottom:16px}
  table{width:100%;border-collapse:collapse} th,td{padding:7px 8px;text-align:left;border-bottom:1px solid #ddd} th{background:#f4f4f4;font-size:12px;text-transform:none}
  td.r,th.r{text-align:right} tr.total td{font-weight:700;border-top:2px solid #111;border-bottom:none}
  .note{font-size:12px;color:#444;margin-top:24px;border-top:1px solid #ccc;padding-top:10px}
  .btn{margin:0 0 16px;padding:8px 14px;font-size:14px;cursor:pointer}
  @media print{.btn{display:none} body{padding:0}}`

function page(title: string, body: string): string {
  return `<!doctype html><html><head><meta charset="utf-8"><title>${esc(title)}</title><meta name="viewport" content="width=device-width,initial-scale=1"><style>${STYLE}</style></head><body><div class="sheet"><button class="btn" onclick="window.print()">Print or save as PDF</button>${body}</div></body></html>`
}

function header(ctx: DocContext, title: string, right: string): string {
  const lines = [ctx.email, ctx.phone, ctx.area].filter(Boolean).map(esc).join(' · ')
  return `<div class="top row"><div><h1>${esc(ctx.business)}</h1><div class="muted">${lines}</div></div><div style="text-align:right"><strong>${esc(title)}</strong><div class="muted">${right}</div></div></div>`
}

/** One receipt for one recorded payment; `all` is that person's payments, used for the year-to-date totals. */
export function buildReceiptHtml(p: any, all: any[], ctx: DocContext): string {
  const year = String(p.paid_at).slice(0, 4)
  const ytd = all.filter((x) => x.instructor_id === p.instructor_id && String(x.paid_at).slice(0, 4) === year && new Date(x.paid_at) <= new Date(p.paid_at))
  const sum = (f: (x: any) => number) => ytd.reduce((n, x) => n + f(x), 0)
  const taxLabel = isContractor(p) ? 'Suggested tax set-aside (not taken out)' : 'Estimated taxes withheld'
  const rows: [string, number][] = [[`Lesson pay (${p.lessons_count} lesson${p.lessons_count === 1 ? '' : 's'})`, p.wages_cents ?? 0], ['Mileage', p.mileage_cents ?? 0]]
  if (p.adjustments_cents) rows.push(['Bonuses and adjustments', p.adjustments_cents])
  const body = header(ctx, 'Pay receipt', `Receipt ${esc(String(p.id).slice(0, 8).toUpperCase())}<br>Paid ${esc(fmtDate(p.paid_at))}`) + `
    <div class="row"><div><strong>${esc(ctx.worker)}</strong><div class="muted">${isContractor(p) ? 'Independent contractor' : 'Employee'}</div></div>
    <div style="text-align:right"><div class="muted">Pay period</div><strong>${esc(day(p.period_start))} to ${esc(day(p.period_end))}</strong></div></div>
    <h2>Earnings</h2>
    <table><thead><tr><th>Item</th><th class="r">Amount</th></tr></thead><tbody>
      ${rows.map(([l, c]) => `<tr><td>${esc(l)}</td><td class="r">${money(c)}</td></tr>`).join('')}
      <tr class="total"><td>Total before taxes</td><td class="r">${money(grossOf(p))}</td></tr></tbody></table>
    <h2>Payment</h2>
    <table><tbody>
      <tr><td>${esc(taxLabel)}</td><td class="r">${money(taxOf(p))}</td></tr>
      <tr class="total"><td>Amount sent to you</td><td class="r">${money(p.net_paid_cents)}</td></tr>
      <tr><td>Sent by</td><td class="r">${esc(methodLabel(p.method))}${p.reference ? ` · ${esc(p.reference)}` : ''}</td></tr>
      <tr><td>Date sent</td><td class="r">${esc(fmtDate(p.paid_at))}</td></tr></tbody></table>
    <h2>Year to date (${esc(year)}, through this payment)</h2>
    <table><thead><tr><th>Before taxes</th><th class="r">${isContractor(p) ? 'Set aside' : 'Taxes withheld'}</th><th class="r">Sent to you</th></tr></thead><tbody>
      <tr><td>${money(sum(grossOf))}</td><td class="r">${money(sum(taxOf))}</td><td class="r">${money(sum((x) => x.net_paid_cents))}</td></tr></tbody></table>
    ${p.notes ? `<p class="muted">Note: ${esc(p.notes)}</p>` : ''}
    <p class="note">This receipt records a payment. Tax amounts are estimates entered by the business and this is not an IRS tax form. Keep it for your records.</p>`
  return page(`Pay receipt ${ctx.worker} ${fmtDate(p.paid_at)}`, body)
}

/** A year-of-earnings statement for one person. NOT a Form W-2: it lists the totals a W-2 would be built from. */
export function buildYearStatementHtml(year: string, payments: any[], ctx: DocContext): string {
  const rows = payments.filter((p) => String(p.paid_at).slice(0, 4) === year).sort((a, b) => String(a.paid_at).localeCompare(String(b.paid_at)))
  const sum = (f: (x: any) => number) => rows.reduce((n, x) => n + f(x), 0)
  const contractor = rows.length > 0 && rows.every(isContractor)
  const body = header(ctx, `${year} earnings statement`, `Prepared ${esc(fmtDate(new Date().toISOString()))}`) + `
    <p><strong>${esc(ctx.worker)}</strong><span class="muted"> · ${contractor ? 'Independent contractor' : 'Employee'}</span></p>
    <h2>${esc(year)} totals</h2>
    <table><tbody>
      <tr><td>Lesson pay</td><td class="r">${money(sum((x) => x.wages_cents))}</td></tr>
      <tr><td>Mileage</td><td class="r">${money(sum((x) => x.mileage_cents))}</td></tr>
      <tr><td>Bonuses and adjustments</td><td class="r">${money(sum((x) => x.adjustments_cents))}</td></tr>
      <tr class="total"><td>Total before taxes</td><td class="r">${money(sum(grossOf))}</td></tr>
      <tr><td>Taxable pay</td><td class="r">${money(sum((x) => x.taxable_cents))}</td></tr>
      <tr><td>${contractor ? 'Suggested tax set-aside' : 'Estimated taxes withheld'}</td><td class="r">${money(sum(taxOf))}</td></tr>
      <tr class="total"><td>Total sent to you</td><td class="r">${money(sum((x) => x.net_paid_cents))}</td></tr></tbody></table>
    <h2>Payments in ${esc(year)}</h2>
    <table><thead><tr><th>Date sent</th><th>Pay period</th><th>Sent by</th><th class="r">Before taxes</th><th class="r">Sent to you</th></tr></thead><tbody>
      ${rows.map((p) => `<tr><td>${esc(fmtDate(p.paid_at))}</td><td>${esc(day(p.period_start))} to ${esc(day(p.period_end))}</td><td>${esc(methodLabel(p.method))}</td><td class="r">${money(grossOf(p))}</td><td class="r">${money(p.net_paid_cents)}</td></tr>`).join('') || '<tr><td colspan="5">No payments this year.</td></tr>'}
    </tbody></table>
    <p class="note"><strong>This is not an IRS Form W-2 or 1099.</strong> It is a summary of the payments ${esc(ctx.business)} recorded for ${esc(year)}. Withholding amounts are estimates. Official tax forms come from the business's payroll service or accountant.</p>`
  return page(`${year} earnings statement ${ctx.worker}`, body)
}

/** Opens a document in a new tab (call from a click so the browser allows it). */
export function openDoc(html: string): void {
  const url = URL.createObjectURL(new Blob([html], { type: 'text/html' }))
  const w = window.open(url, '_blank')
  if (!w) window.location.href = url
  setTimeout(() => URL.revokeObjectURL(url), 60_000)
}
