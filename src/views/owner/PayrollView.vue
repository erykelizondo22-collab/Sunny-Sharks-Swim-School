<template>
  <div>
    <div class="flex flex-wrap items-start justify-between gap-4 mb-6">
      <div>
        <h1 class="text-3xl font-bold">Payroll</h1>
        <p class="text-gray-600 max-w-2xl">See what each instructor is owed, pay them (Zelle for now), and keep a record of every payment. Instructors see their own pay with before- and after-tax estimates in their portal.</p>
      </div>
    </div>

    <p v-if="error" class="text-red-600 mb-4" role="alert">{{ error }}</p>
    <p v-if="notice" class="text-green-700 mb-4" role="status">{{ notice }}
      <button v-if="lastPaid" type="button" class="ml-2 underline font-medium" @click="openReceipt(lastPaid)">Open the pay receipt</button></p>

    <div class="flex gap-2 mb-6 border-b border-gray-200" role="tablist">
      <button v-for="t in TABS" :key="t.id" type="button" role="tab" :aria-selected="tab === t.id" class="px-4 py-2 text-sm font-medium border-b-2 -mb-px" :class="tab === t.id ? 'border-primary text-primary' : 'border-transparent text-gray-600 hover:text-text'" @click="tab = t.id">{{ t.label }}</button>
    </div>
    <p v-if="loading" class="text-gray-500">Loading…</p>

    <template v-else>
      <!-- RUN PAYROLL -->
      <section v-show="tab === 'run'">
        <p v-if="nextPay" class="mb-3 text-sm text-gray-700">Next payday: <strong>{{ shortDate(nextPay.payDate) }}</strong>. It pays everything earned through <strong>{{ shortDate(nextPay.periodEnd) }}</strong>.</p>
        <div class="flex flex-wrap items-end gap-3 mb-5">
          <div><label class="label" for="py-through">Pay everything earned through</label><input id="py-through" v-model="through" type="date" class="input" @change="recalc" /></div>
          <button type="button" class="btn-outline px-4 py-3" @click="useLastPeriod">End of last {{ schedule.frequency === 'weekly' ? 'week' : schedule.frequency === 'biweekly' ? 'pay period' : schedule.frequency === 'semimonthly' ? 'pay period' : 'month' }}</button>
          <button type="button" class="btn-ghost px-4 py-3" @click="useYesterday">Through yesterday</button>
        </div>

        <p v-if="!rows.length" class="text-gray-600">No active instructors yet. Add them on the Instructors page.</p>
        <div v-else class="space-y-4">
          <article v-for="r in rows" :key="r.id" class="card p-5">
            <div class="flex flex-wrap items-start justify-between gap-3">
              <div>
                <h2 class="font-semibold text-lg"><button type="button" class="hover:underline text-left" :aria-label="`See ${r.name}'s pay details`" @click="openDetail(r.id)">{{ r.name }}</button> <span class="badge-primary ml-1">{{ r.worker_type === 'contractor' ? '1099 contractor' : 'W-2 employee' }}</span></h2>
                <p class="text-sm text-gray-500">{{ r.lessons.length }} lesson{{ r.lessons.length === 1 ? '' : 's' }} · {{ r.adjustments.length }} adjustment{{ r.adjustments.length === 1 ? '' : 's' }} to pay</p>
              </div>
              <div class="text-right">
                <p class="text-sm text-gray-500">Send</p>
                <p class="text-3xl font-bold">{{ r.est ? money(r.est.netPaidCents) : '—' }}</p>
              </div>
            </div>

            <ul v-if="warningsFor(r).length" class="mt-3 space-y-1 text-sm">
              <li v-for="w in warningsFor(r)" :key="w" class="text-amber-800 bg-amber-50 border border-amber-200 rounded-lg px-3 py-2">⚠ {{ w }}</li>
            </ul>

            <template v-if="r.est && (r.lessons.length || r.adjustments.length)">
              <dl class="mt-4 grid grid-cols-2 sm:grid-cols-4 gap-3 text-sm">
                <div><dt class="text-gray-500">Lesson pay</dt><dd class="font-semibold">{{ money(r.wages) }}</dd></div>
                <div><dt class="text-gray-500">Mileage</dt><dd class="font-semibold">{{ money(r.mileage) }}</dd></div>
                <div><dt class="text-gray-500">Adjustments</dt><dd class="font-semibold">{{ money(r.adjTotal) }}</dd></div>
                <div><dt class="text-gray-500">Before taxes</dt><dd class="font-semibold">{{ money(r.est.grossCents) }}</dd></div>
                <div v-if="r.worker_type === 'employee'"><dt class="text-gray-500">Withheld from pay</dt><dd class="font-semibold">{{ money(r.est.withheldCents) }}</dd></div>
                <div v-if="r.worker_type === 'employee'"><dt class="text-gray-500">Your employer taxes (est.)</dt><dd class="font-semibold">{{ money(r.est.employerCostCents) }}</dd></div>
                <div v-if="r.worker_type === 'contractor'"><dt class="text-gray-500">They should set aside (est.)</dt><dd class="font-semibold">{{ money(r.est.setAsideCents) }}</dd></div>
                <div v-if="r.worker_type === 'contractor'"><dt class="text-gray-500">Their take-home after taxes</dt><dd class="font-semibold">{{ money(r.est.takeHomeCents) }}</dd></div>
              </dl>

              <div class="mt-4 flex flex-wrap items-center gap-3">
                <button type="button" class="btn-primary px-5 py-2" @click="openPay(r)">Pay {{ r.name.split(' ')[0] }}…</button>
                <button type="button" class="btn-ghost px-4 py-2 text-sm" @click="r.open = !r.open">{{ r.open ? 'Hide' : 'Show' }} lessons</button>
                <span v-if="r.zelle_contact" class="text-sm text-gray-600">Zelle: <strong>{{ r.zelle_contact }}</strong> <button type="button" class="text-primary underline ml-1" @click="copy(r.zelle_contact)">copy</button></span>
                <span v-else class="text-sm text-yellow-700">No Zelle email/phone saved. Add it on the Instructors page.</span>
              </div>

              <!-- Pay form -->
              <form v-if="payingId === r.id" class="mt-4 pt-4 border-t border-gray-100 grid md:grid-cols-4 gap-3 items-end" @submit.prevent="recordPayment(r)">
                <p class="md:col-span-4 text-sm text-gray-700"><strong>Step 1:</strong> send <strong>{{ money(r.est.netPaidCents) }}</strong> to {{ r.name }} ({{ r.zelle_contact || 'ask for their Zelle details' }}). <strong>Step 2:</strong> record it here so the lessons are marked paid.</p>
                <div><label class="label" :for="`pm-${r.id}`">How you paid</label>
                  <select :id="`pm-${r.id}`" v-model="payForm.method" class="input"><option v-for="m in PAY_METHODS" :key="m" :value="m">{{ methodLabel(m) }}</option></select>
                </div>
                <div><label class="label" :for="`pr-${r.id}`">{{ payForm.method === 'zelle' ? 'Zelle confirmation #' : 'Reference / check #' }}</label><input :id="`pr-${r.id}`" v-model="payForm.reference" class="input" /></div>
                <div><label class="label" :for="`pd-${r.id}`">Date paid</label><input :id="`pd-${r.id}`" v-model="payForm.date" type="date" class="input" required /></div>
                <div><label class="label" :for="`pn-${r.id}`">Note (optional)</label><input :id="`pn-${r.id}`" v-model="payForm.notes" class="input" /></div>
                <div class="md:col-span-4 flex gap-3">
                  <button class="btn-primary px-5 py-2" :disabled="saving">{{ saving ? 'Recording…' : `Mark ${money(r.est.netPaidCents)} as paid` }}</button>
                  <button type="button" class="btn-ghost px-4 py-2" @click="payingId = ''">Cancel</button>
                </div>
              </form>

              <!-- Lesson detail -->
              <div v-if="r.open" class="mt-4 overflow-x-auto">
                <table class="w-full text-sm">
                  <thead class="bg-gray-50 text-left text-gray-600"><tr><th class="p-2">Date</th><th class="p-2">Swimmer</th><th class="p-2">Result</th><th class="p-2 text-right">Min</th><th class="p-2 text-right">Lesson pay ($)</th><th class="p-2 text-right">Mileage ($)</th><th class="p-2"></th></tr></thead>
                  <tbody>
                    <tr v-for="l in r.lessons" :key="l.id" class="border-t border-gray-100">
                      <td class="p-2">{{ fmtDateTime(l.started_at ?? l.created_at) }}</td><td class="p-2">{{ l.swimmer?.nickname }}</td><td class="p-2">{{ label(l.status) }}</td><td class="p-2 text-right">{{ l.duration_minutes ?? '—' }}</td>
                      <td class="p-2 text-right"><input v-model="l.pay_text" class="input w-24 text-right py-1" inputmode="decimal" :aria-label="`Lesson pay for ${l.swimmer?.nickname}`" /></td>
                      <td class="p-2 text-right"><input v-model="l.mile_text" class="input w-24 text-right py-1" inputmode="decimal" :aria-label="`Mileage pay for ${l.swimmer?.nickname}`" /></td>
                      <td class="p-2"><button type="button" class="btn-ghost px-2 py-1 text-xs" :disabled="!lessonChanged(l)" @click="saveLesson(l)">Save</button></td>
                    </tr>
                  </tbody>
                </table>
                <p class="text-xs text-gray-500 mt-2">Change an amount if a lesson should pay differently (for example, a no-show you don’t want to pay for).</p>
              </div>
            </template>
            <p v-else class="mt-3 text-gray-500 text-sm">Nothing unpaid up to {{ through }}.</p>
          </article>
        </div>

        <div v-if="rows.length" class="mt-6 card p-5 flex flex-wrap gap-8 text-sm">
          <div><p class="text-gray-500">Total to send</p><p class="text-2xl font-bold">{{ money(totalSend) }}</p></div>
          <div v-if="totalEmployer"><p class="text-gray-500">Employer payroll taxes you owe (est.)</p><p class="text-2xl font-bold">{{ money(totalEmployer) }}</p></div>
        </div>
      </section>

      <!-- ADJUSTMENTS -->
      <section v-show="tab === 'adjust'">
        <form class="card p-6 mb-6 grid md:grid-cols-6 gap-3 items-end" @submit.prevent="addAdjustment">
          <h2 class="font-semibold text-lg md:col-span-6">Add a bonus, reimbursement or deduction</h2>
          <div class="md:col-span-2"><label class="label" for="a-who">Instructor</label>
            <select id="a-who" v-model="adj.instructor_id" class="input" required><option value="" disabled>Choose…</option><option v-for="i in instructors" :key="i.id" :value="i.id">{{ i.name }}</option></select></div>
          <div><label class="label" for="a-kind">Type</label>
            <select id="a-kind" v-model="adj.kind" class="input" @change="kindChanged"><option value="bonus">Bonus</option><option value="reimbursement">Reimbursement</option><option value="deduction">Deduction</option><option value="correction">Correction (+/−)</option></select></div>
          <div><label class="label" for="a-amt">Amount ($)</label><input id="a-amt" v-model="adj.amount" class="input" inputmode="decimal" required :placeholder="adj.kind === 'correction' ? 'negative to subtract' : '25.00'" /></div>
          <div><label class="label" for="a-date">Counts as of</label><input id="a-date" v-model="adj.date" type="date" class="input" required /></div>
          <div class="flex items-end"><label class="flex items-center gap-2 text-sm"><input v-model="adj.taxable" type="checkbox" class="w-4 h-4" /> Counts as taxable pay</label></div>
          <div class="md:col-span-6"><label class="label" for="a-desc">Description</label><input id="a-desc" v-model="adj.description" class="input" required placeholder="e.g. Pool chemicals bought for a lesson" /></div>
          <div class="md:col-span-6"><button class="btn-primary px-5 py-2" :disabled="saving">{{ saving ? 'Saving…' : 'Add adjustment' }}</button></div>
        </form>

        <h2 class="font-semibold text-lg mb-3">Waiting for the next payment</h2>
        <p v-if="!allAdjustments.length" class="text-gray-600">None.</p>
        <ul class="space-y-2">
          <li v-for="a in allAdjustments" :key="a.id" class="card p-4 flex flex-wrap items-center justify-between gap-3">
            <div><p class="font-medium">{{ nameOf(a.instructor_id) }} · {{ a.description }}</p><p class="text-sm text-gray-500">{{ label(a.kind) }} · {{ a.effective_date }} · {{ a.taxable ? 'taxable' : 'not taxable' }}</p></div>
            <div class="flex items-center gap-3"><span class="font-semibold" :class="a.amount_cents < 0 ? 'text-red-600' : ''">{{ money(a.amount_cents) }}</span><button type="button" class="text-sm text-red-600 hover:underline" @click="removeAdjustment(a)">Remove</button></div>
          </li>
        </ul>
      </section>

      <!-- HISTORY -->
      <section v-show="tab === 'history'">
        <div class="flex flex-wrap items-end gap-3 mb-4">
          <div><label class="label" for="h-who">Instructor</label><select id="h-who" v-model="hist.who" class="input"><option value="">Everyone</option><option v-for="i in instructors" :key="i.id" :value="i.id">{{ i.name }}</option></select></div>
          <div><label class="label" for="h-year">Year</label><select id="h-year" v-model="hist.year" class="input"><option value="">All</option><option v-for="y in years" :key="y" :value="y">{{ y }}</option></select></div>
          <button type="button" class="btn-outline px-4 py-3" :disabled="!shownPayments.length" @click="exportHistory">Download CSV</button>
        </div>
        <p v-if="!shownPayments.length" class="text-gray-600">No payments recorded yet.</p>
        <div v-else class="card overflow-x-auto mb-8">
          <table class="w-full text-sm">
            <thead class="bg-gray-50 text-left text-gray-600"><tr><th class="p-3">Paid</th><th class="p-3">Instructor</th><th class="p-3">Period</th><th class="p-3 text-right">Lessons</th><th class="p-3 text-right">Before taxes</th><th class="p-3 text-right">Withheld</th><th class="p-3 text-right">Set-aside (est.)</th><th class="p-3 text-right">Sent</th><th class="p-3">How</th><th class="p-3"></th></tr></thead>
            <tbody>
              <tr v-for="p in shownPayments" :key="p.id" class="border-t border-gray-100">
                <td class="p-3">{{ fmtDate(p.paid_at) }}</td><td class="p-3 font-medium"><button type="button" class="hover:underline text-left" @click="openDetail(p.instructor_id)">{{ nameOf(p.instructor_id) }}</button></td>
                <td class="p-3 text-gray-600">{{ shortDate(p.period_start) }} – {{ shortDate(p.period_end) }}</td><td class="p-3 text-right">{{ p.lessons_count }}</td>
                <td class="p-3 text-right">{{ money(p.wages_cents + p.mileage_cents + p.adjustments_cents) }}</td><td class="p-3 text-right">{{ money(p.withheld_cents) }}</td><td class="p-3 text-right">{{ money(p.set_aside_cents) }}</td>
                <td class="p-3 text-right font-semibold">{{ money(p.net_paid_cents) }}</td>
                <td class="p-3">{{ methodLabel(p.method) }}<span v-if="p.reference" class="text-gray-500"> · {{ p.reference }}</span></td>
                <td class="p-3"><button type="button" class="text-xs text-primary hover:underline mr-3" @click="openReceipt(p)">Receipt</button><button type="button" class="text-xs text-red-600 hover:underline" @click="voidPayment(p)">Undo</button></td>
              </tr>
            </tbody>
          </table>
        </div>

        <h2 class="font-semibold text-lg mb-1">Totals paid per instructor{{ hist.year ? ` in ${hist.year}` : '' }}</h2>
        <p class="text-sm text-gray-500 mb-3">Handy for your accountant and year-end tax forms.</p>
        <div class="card overflow-x-auto">
          <table class="w-full text-sm">
            <thead class="bg-gray-50 text-left text-gray-600"><tr><th class="p-3">Instructor</th><th class="p-3">Type</th><th class="p-3 text-right">Total sent</th><th class="p-3 text-right">Taxable pay</th><th class="p-3 text-right">Withheld</th><th class="p-3 text-right">Employer taxes (est.)</th></tr></thead>
            <tbody>
              <tr v-for="t in yearTotals" :key="t.id" class="border-t border-gray-100"><td class="p-3 font-medium"><button type="button" class="hover:underline text-left" @click="openDetail(t.id)">{{ t.name }}</button><button type="button" class="block text-xs font-normal text-primary hover:underline" @click="openYearStatement(t.id)">Year statement</button></td><td class="p-3">{{ t.type === 'contractor' ? '1099' : 'W-2' }}</td><td class="p-3 text-right font-semibold">{{ money(t.net) }}</td><td class="p-3 text-right">{{ money(t.taxable) }}</td><td class="p-3 text-right">{{ money(t.withheld) }}</td><td class="p-3 text-right">{{ money(t.employer) }}</td></tr>
              <tr v-if="!yearTotals.length"><td colspan="6" class="p-4 text-gray-500">Nothing yet.</td></tr>
            </tbody>
          </table>
        </div>
      </section>


      <!-- INSTRUCTOR PAY DETAILS -->
      <div v-if="detail" class="fixed inset-0 z-50 flex items-start justify-center overflow-y-auto bg-black/40 p-4" @click.self="closeDetail">
        <div class="card w-full max-w-2xl my-8 p-6 bg-white" role="dialog" aria-modal="true" :aria-label="`${detail.name} pay details`">
          <div class="flex items-start justify-between gap-3">
            <div><h2 class="text-xl font-bold">{{ detail.name }}</h2><p class="text-sm text-gray-500">{{ detail.type === 'contractor' ? '1099 contractor' : 'W-2 employee' }}<span v-if="detail.zelle"> · Zelle: {{ detail.zelle }}</span></p></div>
            <button ref="detailClose" type="button" class="btn-outline px-3 py-1" @click="closeDetail">Close</button>
          </div>

          <h3 class="font-semibold mt-5">Upcoming payment</h3>
          <p v-if="detail.payDate" class="text-sm text-gray-600">Payday <strong>{{ shortDate(detail.payDate) }}</strong> · covers lessons through {{ shortDate(detail.periodEnd) }}</p>
          <p v-if="detailBusy" class="text-sm text-gray-500 mt-2">Working it out…</p>
          <p v-else-if="!detail.upLessons && !detail.upAdj" class="text-sm text-gray-600 mt-2">Nothing to pay for this period yet.</p>
          <dl v-else class="mt-2 grid grid-cols-2 sm:grid-cols-3 gap-3 text-sm">
            <div><dt class="text-gray-500">Lessons</dt><dd class="font-semibold">{{ detail.upLessons }}</dd></div>
            <div><dt class="text-gray-500">Before taxes</dt><dd class="font-semibold">{{ detailUp ? money(detailUp.grossCents) : '—' }}</dd></div>
            <div v-if="detail.type === 'employee'"><dt class="text-gray-500">Withheld (est.)</dt><dd class="font-semibold">{{ detailUp ? money(detailUp.withheldCents) : '—' }}</dd></div>
            <div v-if="detail.type === 'contractor'"><dt class="text-gray-500">They set aside (est.)</dt><dd class="font-semibold">{{ detailUp ? money(detailUp.setAsideCents) : '—' }}</dd></div>
            <div><dt class="text-gray-500">You send</dt><dd class="font-semibold text-lg">{{ detailUp ? money(detailUp.netPaidCents) : '—' }}</dd></div>
          </dl>
          <p v-if="detail.laterLessons" class="text-xs text-gray-500 mt-2">Also earned after that date, paid on a later payday: {{ detail.laterLessons }} lesson{{ detail.laterLessons === 1 ? '' : 's' }} ({{ money(detail.laterPay) }} before taxes).</p>

          <h3 class="font-semibold mt-5">{{ detail.year }} so far</h3>
          <dl class="mt-2 grid grid-cols-2 sm:grid-cols-3 gap-3 text-sm">
            <div><dt class="text-gray-500">Payments</dt><dd class="font-semibold">{{ detail.ytdCount }}</dd></div>
            <div><dt class="text-gray-500">Lessons paid</dt><dd class="font-semibold">{{ detail.ytdLessons }}</dd></div>
            <div><dt class="text-gray-500">Before taxes</dt><dd class="font-semibold">{{ money(detail.ytdGross) }}</dd></div>
            <div><dt class="text-gray-500">Taxable pay</dt><dd class="font-semibold">{{ money(detail.ytdTaxable) }}</dd></div>
            <div v-if="detail.type === 'employee'"><dt class="text-gray-500">Withheld</dt><dd class="font-semibold">{{ money(detail.ytdWithheld) }}</dd></div>
            <div v-if="detail.type === 'employee'"><dt class="text-gray-500">Your employer taxes (est.)</dt><dd class="font-semibold">{{ money(detail.ytdEmployer) }}</dd></div>
            <div><dt class="text-gray-500">Total sent</dt><dd class="font-semibold">{{ money(detail.ytdNet) }}</dd></div>
          </dl>
          <p v-if="detail.lastPaid" class="text-xs text-gray-500 mt-2">Last paid {{ fmtDate(detail.lastPaid) }}.</p>

          <div class="mt-5 flex items-center justify-between"><h3 class="font-semibold">Recent payments</h3><button type="button" class="text-sm text-primary hover:underline" @click="openYearStatement(detail.id)">Year statement</button></div>
          <p v-if="!detail.recent.length" class="text-sm text-gray-600 mt-1">No payments yet.</p>
          <ul v-else class="mt-1 divide-y divide-gray-100 text-sm">
            <li v-for="p in detail.recent" :key="p.id" class="py-2 flex flex-wrap items-center justify-between gap-2">
              <span>{{ fmtDate(p.paid_at) }} <span class="text-gray-500">· {{ shortDate(p.period_start) }} – {{ shortDate(p.period_end) }} · {{ methodLabel(p.method) }}</span></span>
              <span><strong>{{ money(p.net_paid_cents) }}</strong> <button type="button" class="ml-2 text-xs text-primary hover:underline" @click="openReceipt(p)">Receipt</button></span>
            </li>
          </ul>
        </div>
      </div>

      <!-- SETTINGS -->
      <section v-show="tab === 'settings'" class="max-w-3xl">
        <form class="space-y-6" @submit.prevent="saveSettings">
          <div class="card p-6 space-y-4">
            <h2 class="font-semibold text-lg">Pay schedule</h2>
            <div class="grid sm:grid-cols-2 gap-4">
              <div><label class="label" for="ps-f">How often you pay</label>
                <select id="ps-f" v-model="settings.frequency" class="input"><option value="weekly">Weekly</option><option value="biweekly">Every two weeks</option><option value="semimonthly">Twice a month (1st–15th, 16th–end)</option><option value="monthly">Monthly</option></select></div>
              <div v-if="settings.frequency === 'weekly' || settings.frequency === 'biweekly'"><label class="label" for="ps-a">First day of any one pay period</label><input id="ps-a" v-model="settings.anchor_date" type="date" class="input" /><p class="text-xs text-gray-500 mt-1">Used to work out where each period starts and ends.</p></div>
              <div v-if="settings.frequency === 'weekly' || settings.frequency === 'biweekly'"><label class="label" for="ps-l">Days from period end to payday</label><input id="ps-l" v-model.number="settings.payday_lag_days" type="number" min="0" max="30" class="input" /><p class="text-xs text-gray-500 mt-1">7 means each period closes a week before you pay.</p></div>
            </div>
          </div>

          <div class="card p-6 space-y-4">
            <h2 class="font-semibold text-lg">Pay levels (by experience)</h2>
            <p class="text-sm text-gray-600">Pick a level on each instructor and their hourly pay follows it. Changing a level’s rate updates everyone on it from then on; lessons already logged keep the pay they were logged with. Every rate must be at least the minimum wage below.</p>
            <div v-for="l in levels" :key="l.id" class="flex flex-wrap items-end gap-3">
              <div class="flex-1 min-w-[10rem]"><label class="label" :for="`lv-n-${l.id}`">Level name</label><input :id="`lv-n-${l.id}`" v-model="l.name" class="input" /></div>
              <div><label class="label" :for="`lv-r-${l.id}`">Teaching pay ($/hr)</label><input :id="`lv-r-${l.id}`" v-model.number="l.dollars" type="number" min="0" step="0.25" class="input w-32" /></div>
              <div><label class="label" :for="`lv-t-${l.id}`">Driving &amp; waiting ($/hr)</label><input :id="`lv-t-${l.id}`" v-model.number="l.travel" type="number" min="0" step="0.25" class="input w-32" /></div>
              <button type="button" class="btn-outline px-4 py-3" @click="saveLevel(l)">Save</button>
              <button type="button" class="btn-ghost px-4 py-3" @click="deleteLevel(l)">Remove</button>
            </div>
            <p v-if="error" class="text-red-600 text-sm" role="alert">{{ error }}</p>
            <p v-if="notice" class="text-green-700 text-sm" role="status">{{ notice }}</p>
            <div class="flex flex-wrap items-end gap-3 pt-2 border-t border-gray-100">
              <div class="flex-1 min-w-[10rem]"><label class="label" for="lv-new-n">New level</label><input id="lv-new-n" v-model="newLevel.name" class="input" placeholder="e.g. 1 year experience" /></div>
              <div><label class="label" for="lv-new-r">Teaching pay ($/hr)</label><input id="lv-new-r" v-model.number="newLevel.dollars" type="number" min="0" step="0.25" class="input w-32" /></div>
              <div><label class="label" for="lv-new-t">Driving &amp; waiting ($/hr)</label><input id="lv-new-t" v-model.number="newLevel.travel" type="number" min="0" step="0.25" class="input w-32" /></div>
              <button type="button" class="btn-primary px-4 py-3" @click="addLevel">Add level</button>
            </div>
          </div>

          <div class="card p-6 space-y-4">
            <h2 class="font-semibold text-lg">What counts as paid time</h2>
            <label class="flex items-center gap-2"><input v-model="settings.pay.pay_gaps" type="checkbox" class="w-4 h-4" /> Pay driving and waiting time between lessons (at each level’s driving &amp; waiting rate)</label>
            <p class="text-xs text-gray-500">Time between two lessons on the same day counts as work. A gap this long or longer is treated as an unpaid break (the instructor must be fully off duty). Not legal advice; confirm with a payroll advisor.</p>
            <div class="grid sm:grid-cols-3 gap-4">
              <div><label class="label" for="pr-ub">Unpaid break at (minutes)</label><input id="pr-ub" v-model.number="settings.pay.unpaid_break_minutes" type="number" min="0" max="240" class="input" /></div>
              <div><label class="label" for="pr-mw">Minimum wage ($/hr)</label><input id="pr-mw" v-model.number="settings.pay.min_wage" type="number" min="0" step="0.05" class="input" /></div>
              <div><label class="label" for="pr-ot">Overtime after (hours/week)</label><input id="pr-ot" v-model.number="settings.pay.overtime_after_hours" type="number" min="1" max="168" class="input" /></div>
            </div>
          </div>

          <div class="card p-6 space-y-4">
            <h2 class="font-semibold text-lg">Independent contractors (1099)</h2>
            <p class="text-sm text-gray-600">Nothing is withheld. These rates drive the “set aside for taxes” estimate instructors see.</p>
            <div class="grid sm:grid-cols-2 gap-4">
              <div v-for="f in CONTRACTOR_FIELDS" :key="f.key"><label class="label" :for="`c-${f.key}`">{{ f.label }}</label><input :id="`c-${f.key}`" v-model="settings.contractor[f.key]" class="input" inputmode="decimal" /><p v-if="f.hint" class="text-xs text-gray-500 mt-1">{{ f.hint }}</p></div>
            </div>
          </div>

          <div class="card p-6 space-y-4">
            <h2 class="font-semibold text-lg">Employees (W-2)</h2>
            <p class="text-sm text-gray-600">Withheld from each payment. Flat percentages are an approximation; real withholding depends on each employee’s W-4. When you move to a payroll service these become theirs to calculate.</p>
            <div class="grid sm:grid-cols-2 gap-4">
              <div v-for="f in EMPLOYEE_FIELDS" :key="f.key"><label class="label" :for="`e-${f.key}`">{{ f.label }}</label><input :id="`e-${f.key}`" v-model="settings.employee[f.key]" class="input" inputmode="decimal" /></div>
            </div>
          </div>

          <div class="card p-6 space-y-3">
            <label class="flex items-center gap-2"><input v-model="settings.mileage_taxable" type="checkbox" class="w-4 h-4" /> Treat mileage reimbursement as taxable pay</label>
            <p class="text-xs text-gray-500">Normally mileage reimbursed at a reasonable rate for real business miles isn’t taxed. Leave this off unless your accountant says otherwise.</p>
          </div>

          <div class="flex items-center gap-3"><button class="btn-primary px-5 py-2" :disabled="saving">{{ saving ? 'Saving…' : 'Save payroll settings' }}</button></div>
          <p class="text-xs text-gray-500">These are planning estimates, not tax advice. Check the rates with your accountant. To switch to a payroll provider later, download the history CSV and use each instructor’s totals to set them up.</p>
        </form>
      </section>
    </template>
  </div>
</template>

<script setup lang="ts">
import { computed, nextTick, onMounted, onUnmounted, reactive, ref } from 'vue'
import { supabase } from '@/utils/supabase'
import { addDays, dateET, fmtDate, fmtDateTime, label, money, todayET } from '@/utils/format'
import { PAY_METHODS, downloadCsv, lastPeriodEnd, methodLabel, nextPayday, type PayEstimate, type PaySchedule } from '@/utils/payroll'
import { buildReceiptHtml, buildYearStatementHtml, openDoc, type DocContext } from '@/utils/payDocs'
import { useSiteConfigStore } from '@/stores/siteConfig'

const TABS = [{ id: 'run', label: 'Run payroll' }, { id: 'adjust', label: 'Bonuses & adjustments' }, { id: 'history', label: 'History' }, { id: 'settings', label: 'Rates & schedule' }] as const
const CONTRACTOR_FIELDS = [
  { key: 'se_tax_pct', label: 'Self-employment tax rate (%)', hint: 'Social Security + Medicare for the self-employed: 15.3%' },
  { key: 'se_taxable_pct', label: 'Share of earnings it applies to (%)', hint: 'Normally 92.35%' },
  { key: 'federal_income_pct', label: 'Federal income tax estimate (%)', hint: 'A flat planning figure' },
  { key: 'state_income_pct', label: 'State income tax estimate (%)', hint: 'Florida has no state income tax, so 0' },
] as const
const EMPLOYEE_FIELDS = [
  { key: 'social_security_pct', label: 'Social Security, employee share (%)' }, { key: 'medicare_pct', label: 'Medicare, employee share (%)' },
  { key: 'federal_withholding_pct', label: 'Federal income tax withholding (%)' }, { key: 'state_withholding_pct', label: 'State withholding (%)' },
  { key: 'employer_fica_pct', label: 'Employer Social Security + Medicare (%)' }, { key: 'employer_unemployment_pct', label: 'Employer unemployment tax (%)' },
] as const

interface LessonRow { id: string; instructor_id: string; status: string; started_at: string | null; created_at: string; duration_minutes: number | null; instructor_pay_cents: number; mileage_pay_cents: number; swimmer: any; pay_text: string; mile_text: string }
interface Row {
  id: string; name: string; worker_type: 'contractor' | 'employee'; zelle_contact: string
  lessons: LessonRow[]; adjustments: any[]; wages: number; mileage: number; adjTotal: number; est: PayEstimate | null; open: boolean
}

const tab = ref<(typeof TABS)[number]['id']>('run')
const loading = ref(true)
const saving = ref(false)
const error = ref('')
const notice = ref('')
const site = useSiteConfigStore()
const lastPaid = ref<any>(null)
const docCtx = (id: string): DocContext => ({ business: site.branding?.brand_name || 'Sunny Sharks Swim School', email: site.branding?.contact_email, phone: site.branding?.contact_phone, area: site.branding?.service_area, worker: nameOf(id) })
const openReceipt = (p: any) => openDoc(buildReceiptHtml(p, payments.value, docCtx(p.instructor_id)))
function openYearStatement(id: string) {
  const mine = payments.value.filter((p) => p.instructor_id === id)
  const yr = hist.year || (mine.map((p) => String(p.paid_at).slice(0, 4)).sort().pop() ?? todayET().slice(0, 4))
  openDoc(buildYearStatementHtml(yr, mine, docCtx(id)))
}
const instructors = ref<{ id: string; name: string; worker_type: 'contractor' | 'employee'; zelle_contact: string; is_active: boolean }[]>([])
const logs = ref<LessonRow[]>([])
const allAdjustments = ref<any[]>([])
const payments = ref<any[]>([])
const rows = ref<Row[]>([])
const nextPay = computed(() => nextPayday(schedule, todayET()))
const schedule = reactive<PaySchedule>({ frequency: 'weekly', anchor_date: '2026-01-05' })
const through = ref(todayET())
const payingId = ref('')
const payForm = reactive({ method: 'zelle', reference: '', date: todayET(), notes: '' })
const settings = reactive<any>({ payday_lag_days: 0, frequency: 'weekly', anchor_date: '2026-01-05', mileage_taxable: false, contractor: {}, employee: {}, pay: { pay_gaps: true, unpaid_break_minutes: 30, min_wage: 15, overtime_after_hours: 40 } })
interface Level { id: string; name: string; hourly_rate_cents: number; travel_rate_cents: number; dollars: number; travel: number }
const levels = ref<Level[]>([])
const newLevel = reactive({ name: '', dollars: 20, travel: 15 })
const levelRows = (d: any[]): Level[] => d.map((l) => ({ ...l, dollars: l.hourly_rate_cents / 100, travel: l.travel_rate_cents / 100 }))
async function reloadLevels() {
  const { data } = await supabase.from('pay_levels').select('id, name, hourly_rate_cents, travel_rate_cents').order('sort_order').order('hourly_rate_cents')
  levels.value = levelRows(data ?? [])
}
async function saveLevel(l: Level) {
  error.value = ''; notice.value = ''
  const { error: err } = await supabase.from('pay_levels').update({ name: l.name, hourly_rate_cents: Math.round((l.dollars || 0) * 100), travel_rate_cents: Math.round((l.travel || 0) * 100) }).eq('id', l.id)
  if (err) { error.value = err.message; return }
  notice.value = 'Level saved. Instructors on it now use the new rate.'; await reloadLevels()
}
async function addLevel() {
  error.value = ''; notice.value = ''
  if (!newLevel.name.trim()) { error.value = 'Name the level.'; return }
  const { error: err } = await supabase.from('pay_levels').insert({ name: newLevel.name, hourly_rate_cents: Math.round((newLevel.dollars || 0) * 100), travel_rate_cents: Math.round((newLevel.travel || 0) * 100), sort_order: levels.value.length + 1 })
  if (err) { error.value = err.message.includes('uq_pay_levels_name') ? 'A level with that name already exists.' : err.message; return }
  newLevel.name = ''; notice.value = 'Level added. Choose it on the Instructors page.'; await reloadLevels()
}
async function deleteLevel(l: Level) {
  if (!window.confirm(`Remove “${l.name}”? Instructors on it keep their current hourly pay as a custom rate.`)) return
  const { error: err } = await supabase.from('pay_levels').delete().eq('id', l.id)
  if (err) { error.value = err.message; return }
  await reloadLevels()
}
/** Weekly hours (teaching + paid gaps) and pay per hour, for overtime and minimum-wage flags. Employees only. */
function warningsFor(r: Row): string[] {
  if (r.worker_type !== 'employee') return []
  const byWeek = new Map<string, { mins: number; cents: number }>()
  for (const l of r.lessons) {
    const d = lessonDate(l)
    const wk = lastPeriodEnd({ frequency: 'weekly', anchor_date: '2026-01-05' } as any, d)
    const e = byWeek.get(wk) ?? { mins: 0, cents: 0 }
    e.mins += (l.duration_minutes ?? 0) + ((l as any).paid_gap_minutes ?? 0); e.cents += l.instructor_pay_cents ?? 0
    byWeek.set(wk, e)
  }
  const out: string[] = []
  const otH = Number(settings.pay.overtime_after_hours) || 40, minWage = Number(settings.pay.min_wage) || 15
  for (const [wk, e] of byWeek) {
    const hrs = e.mins / 60
    if (hrs > otH) out.push(`Week of ${addDays(wk, 1)}: ${hrs.toFixed(1)} hours. Hours over ${otH} are overtime at 1.5× your weighted-average rate (teaching and driving rates blended) — adjust pay by hand.`)
    if (hrs > 0 && e.cents / 100 / hrs < minWage - 0.005) out.push(`Week of ${addDays(wk, 1)}: pay works out to $${(e.cents / 100 / hrs).toFixed(2)}/hr, under the $${minWage.toFixed(2)} minimum wage.`)
  }
  return out
}
const adj = reactive({ instructor_id: '', kind: 'bonus', amount: '', date: todayET(), taxable: true, description: '' })
const hist = reactive({ who: '', year: String(todayET().slice(0, 4)) })

const nameOf = (id: string) => instructors.value.find((i) => i.id === id)?.name ?? 'Instructor'
const shortDate = (d: string) => new Date(`${d}T12:00:00`).toLocaleDateString('en-US', { month: 'short', day: 'numeric' })
const dollarsToCents = (t: string): number | null => {
  const n = Number(String(t).replace(/[$,\s]/g, ''))
  return Number.isFinite(n) ? Math.round(n * 100) : null
}
const lessonDate = (l: LessonRow) => dateET(l.started_at ?? l.created_at)

const totalSend = computed(() => rows.value.reduce((n, r) => n + (r.est?.netPaidCents ?? 0), 0))
const totalEmployer = computed(() => rows.value.reduce((n, r) => n + (r.worker_type === 'employee' ? r.est?.employerCostCents ?? 0 : 0), 0))
const years = computed(() => [...new Set(payments.value.map((p) => String(p.paid_at).slice(0, 4)))].sort().reverse())
const shownPayments = computed(() => payments.value.filter((p) => (!hist.who || p.instructor_id === hist.who) && (!hist.year || String(p.paid_at).slice(0, 4) === hist.year)))
const yearTotals = computed(() => {
  const m = new Map<string, { id: string; name: string; type: string; net: number; taxable: number; withheld: number; employer: number }>()
  for (const p of payments.value.filter((x) => !hist.year || String(x.paid_at).slice(0, 4) === hist.year)) {
    const t = m.get(p.instructor_id) ?? m.set(p.instructor_id, { id: p.instructor_id, name: nameOf(p.instructor_id), type: p.worker_type, net: 0, taxable: 0, withheld: 0, employer: 0 }).get(p.instructor_id)!
    t.net += p.net_paid_cents; t.taxable += p.taxable_cents; t.withheld += p.withheld_cents; t.employer += p.employer_cost_cents
  }
  return [...m.values()].sort((a, b) => a.name.localeCompare(b.name))
})


// ---- Instructor pay details (click a name) ----
const detailId = ref('')
const detailUp = ref<PayEstimate | null>(null)
const detailBusy = ref(false)
const detailClose = ref<HTMLButtonElement | null>(null)
const detail = computed(() => {
  const i = instructors.value.find((x) => x.id === detailId.value)
  if (!i) return null
  const np = nextPay.value
  const periodEnd = np?.periodEnd ?? through.value
  const mine = logs.value.filter((l) => l.instructor_id === i.id)
  const up = mine.filter((l) => lessonDate(l) <= periodEnd)
  const later = mine.filter((l) => lessonDate(l) > periodEnd)
  const upAdj = allAdjustments.value.filter((a) => a.instructor_id === i.id && a.effective_date <= periodEnd)
  const year = todayET().slice(0, 4)
  const pays = payments.value.filter((p) => p.instructor_id === i.id)
  const ytd = pays.filter((p) => String(p.paid_at).slice(0, 4) === year)
  const sum = (f: (p: any) => number) => ytd.reduce((n, p) => n + f(p), 0)
  return {
    id: i.id, name: i.name, type: i.worker_type, zelle: i.zelle_contact, year, payDate: np?.payDate ?? '', periodEnd,
    upLessons: up.length, upAdj: upAdj.length, laterLessons: later.length, laterPay: later.reduce((n, l) => n + (l.instructor_pay_cents ?? 0) + (l.mileage_pay_cents ?? 0), 0),
    ytdCount: ytd.length, ytdLessons: sum((p) => p.lessons_count), ytdGross: sum((p) => p.wages_cents + p.mileage_cents + p.adjustments_cents), ytdTaxable: sum((p) => p.taxable_cents),
    ytdWithheld: sum((p) => p.withheld_cents), ytdEmployer: sum((p) => p.employer_cost_cents), ytdNet: sum((p) => p.net_paid_cents),
    lastPaid: pays[0]?.paid_at ?? '', recent: pays.slice(0, 6),
    _up: up, _adj: upAdj,
  }
})
async function openDetail(id: string) {
  detailId.value = id; detailUp.value = null
  nextTick(() => detailClose.value?.focus())
  const d = detail.value
  if (!d || (!d._up.length && !d._adj.length)) return
  detailBusy.value = true
  try {
    const wages = d._up.reduce((n, l) => n + (l.instructor_pay_cents ?? 0), 0)
    const mileage = d._up.reduce((n, l) => n + (l.mileage_pay_cents ?? 0), 0)
    const taxAdj = d._adj.filter((a) => a.taxable).reduce((n, a) => n + a.amount_cents, 0)
    const nonAdj = d._adj.filter((a) => !a.taxable).reduce((n, a) => n + a.amount_cents, 0)
    const { data, error: err } = await supabase.rpc('payroll_estimate', { p_instructor: id, p_wages: wages, p_mileage: mileage, p_taxable_adj: taxAdj, p_nontaxable_adj: nonAdj })
    if (!err && detailId.value === id) detailUp.value = data as PayEstimate
  } finally { detailBusy.value = false }
}
const closeDetail = () => { detailId.value = ''; detailUp.value = null }
const onEsc = (e: KeyboardEvent) => { if (e.key === 'Escape' && detailId.value) closeDetail() }
onMounted(() => window.addEventListener('keydown', onEsc))
onUnmounted(() => window.removeEventListener('keydown', onEsc))

const lessonChanged = (l: LessonRow) => dollarsToCents(l.pay_text) !== l.instructor_pay_cents || dollarsToCents(l.mile_text) !== l.mileage_pay_cents
const toText = (c: number) => (c / 100).toFixed(2)

async function loadAll() {
  loading.value = true; error.value = ''
  try {
    const [ip, lg, ad, pm, st] = await Promise.all([
      supabase.from('instructor_profiles').select('id, worker_type, zelle_contact, is_active, profiles(full_name, role)').order('hire_date'),
      supabase.from('lesson_logs').select('id, instructor_id, status, started_at, created_at, duration_minutes, paid_gap_minutes, instructor_pay_cents, mileage_pay_cents, swimmer:swimmers(nickname)').is('payment_id', null).order('started_at'),
      supabase.from('payroll_adjustments').select('*').is('payment_id', null).order('effective_date'),
      supabase.from('payroll_payments').select('*').order('paid_at', { ascending: false }).limit(1000),
      supabase.from('payroll_settings').select('settings').eq('id', true).maybeSingle(),
    ])
    const err = ip.error ?? lg.error ?? ad.error ?? pm.error ?? st.error
    if (err) throw err
    instructors.value = (ip.data ?? []).filter((i: any) => i.profiles?.role !== 'owner').map((i: any) => ({ id: i.id, name: i.profiles?.full_name ?? 'Unnamed', worker_type: i.worker_type ?? 'contractor', zelle_contact: i.zelle_contact ?? '', is_active: i.is_active }))
    logs.value = (lg.data ?? []).map((l: any) => ({ ...l, pay_text: toText(l.instructor_pay_cents ?? 0), mile_text: toText(l.mileage_pay_cents ?? 0) }))
    allAdjustments.value = ad.data ?? []
    payments.value = pm.data ?? []
    const s: any = st.data?.settings ?? {}
    Object.assign(settings, { frequency: s.frequency ?? 'weekly', anchor_date: s.anchor_date ?? '2026-01-05', mileage_taxable: !!s.mileage_taxable, payday_lag_days: s.payday_lag_days ?? 0 })
    settings.contractor = { se_tax_pct: 15.3, se_taxable_pct: 92.35, federal_income_pct: 12, state_income_pct: 0, ...(s.contractor ?? {}) }
    settings.employee = { social_security_pct: 6.2, medicare_pct: 1.45, federal_withholding_pct: 10, state_withholding_pct: 0, employer_fica_pct: 7.65, employer_unemployment_pct: 0, ...(s.employee ?? {}) }
    settings.pay = { pay_gaps: s.pay?.pay_gaps !== false, unpaid_break_minutes: s.pay?.unpaid_break_minutes ?? 30, min_wage: (s.pay?.min_wage_cents ?? 1500) / 100, overtime_after_hours: s.pay?.overtime_after_hours ?? 40 }
    await reloadLevels()
    schedule.frequency = settings.frequency; schedule.anchor_date = settings.anchor_date; schedule.payday_lag_days = settings.payday_lag_days
    through.value = lastPeriodEnd(schedule, todayET())
    await recalc()
  } catch (e: any) {
    error.value = e?.message ?? 'Could not load payroll. Have you run the payroll database update (migration 000006)?'
  } finally { loading.value = false }
}

/** Rebuild the per-instructor rows for the chosen "through" date; tax numbers come from the database function. */
async function recalc() {
  const keepOpen = new Set(rows.value.filter((r) => r.open).map((r) => r.id))
  const out: Row[] = []
  for (const i of instructors.value) {
    const lessons = logs.value.filter((l) => l.instructor_id === i.id && lessonDate(l) <= through.value)
    const adjustments = allAdjustments.value.filter((a) => a.instructor_id === i.id && a.effective_date <= through.value)
    if (!i.is_active && !lessons.length && !adjustments.length) continue
    const wages = lessons.reduce((n, l) => n + (l.instructor_pay_cents ?? 0), 0)
    const mileage = lessons.reduce((n, l) => n + (l.mileage_pay_cents ?? 0), 0)
    const taxableAdj = adjustments.filter((a) => a.taxable).reduce((n, a) => n + a.amount_cents, 0)
    const nonTaxAdj = adjustments.filter((a) => !a.taxable).reduce((n, a) => n + a.amount_cents, 0)
    let est: PayEstimate | null = null
    if (lessons.length || adjustments.length) {
      const { data, error: err } = await supabase.rpc('payroll_estimate', { p_instructor: i.id, p_wages: wages, p_mileage: mileage, p_taxable_adj: taxableAdj, p_nontaxable_adj: nonTaxAdj })
      if (err) { error.value = err.message } else est = data as PayEstimate
    }
    out.push({ id: i.id, name: i.name, worker_type: i.worker_type, zelle_contact: i.zelle_contact, lessons, adjustments, wages, mileage, adjTotal: taxableAdj + nonTaxAdj, est, open: keepOpen.has(i.id) })
  }
  rows.value = out
}

const useLastPeriod = () => { through.value = lastPeriodEnd(schedule, todayET()); recalc() }
const useYesterday = () => { through.value = addDays(todayET(), -1); recalc() }

function openPay(r: Row) { payingId.value = r.id; Object.assign(payForm, { method: 'zelle', reference: '', date: todayET(), notes: '' }) }
async function copy(text: string) { try { await navigator.clipboard.writeText(text); notice.value = 'Copied.' } catch { notice.value = text } }

async function recordPayment(r: Row) {
  error.value = ''; notice.value = ''; lastPaid.value = null; saving.value = true
  try {
    const { data, error: err } = await supabase.rpc('owner_record_payment', {
      p_instructor: r.id, p_through: through.value, p_method: payForm.method, p_reference: payForm.reference.trim() || null,
      p_paid_at: new Date(`${payForm.date}T12:00:00`).toISOString(), p_notes: payForm.notes.trim() || null,
    })
    if (err) throw err
    notice.value = `Recorded ${money((data as any).netPaidCents)} paid to ${r.name}.`
    payingId.value = ''
    await loadAll()
    lastPaid.value = payments.value.filter((x) => x.instructor_id === r.id).sort((a, b) => String(b.created_at).localeCompare(String(a.created_at)))[0] ?? null
  } catch (e: any) { error.value = e?.message ?? 'Could not record the payment' } finally { saving.value = false }
}

async function saveLesson(l: LessonRow) {
  const pay = dollarsToCents(l.pay_text), mile = dollarsToCents(l.mile_text)
  if (pay === null || mile === null || pay < 0 || mile < 0) { error.value = 'Enter amounts of $0 or more.'; return }
  error.value = ''
  const { error: err } = await supabase.from('lesson_logs').update({ instructor_pay_cents: pay, mileage_pay_cents: mile }).eq('id', l.id)
  if (err) { error.value = err.message; return }
  l.instructor_pay_cents = pay; l.mileage_pay_cents = mile
  await recalc()
}

function kindChanged() {
  adj.taxable = adj.kind === 'bonus' || adj.kind === 'correction'
}

async function addAdjustment() {
  error.value = ''; notice.value = ''
  const cents = dollarsToCents(adj.amount)
  if (cents === null || cents === 0) { error.value = 'Enter an amount other than zero.'; return }
  // bonus / reimbursement are always additions; a deduction is always a subtraction; a correction keeps its sign
  const signed = adj.kind === 'deduction' ? -Math.abs(cents) : adj.kind === 'correction' ? cents : Math.abs(cents)
  saving.value = true
  const { error: err } = await supabase.from('payroll_adjustments').insert({ instructor_id: adj.instructor_id, kind: adj.kind, description: adj.description.trim(), amount_cents: signed, taxable: adj.taxable, effective_date: adj.date })
  saving.value = false
  if (err) { error.value = err.message; return }
  notice.value = 'Added. It will be included the next time you pay that instructor.'
  Object.assign(adj, { amount: '', description: '' })
  await loadAll()
}

async function removeAdjustment(a: any) {
  if (!window.confirm('Remove this adjustment?')) return
  const { error: err } = await supabase.from('payroll_adjustments').delete().eq('id', a.id).is('payment_id', null)
  if (err) { error.value = err.message; return }
  await loadAll()
}

async function voidPayment(p: any) {
  if (!window.confirm(`Undo this ${money(p.net_paid_cents)} payment to ${nameOf(p.instructor_id)}? Its lessons become unpaid again. (This does NOT send any money back; use it to fix a payment you recorded by mistake.)`)) return
  error.value = ''; notice.value = ''
  const { error: err } = await supabase.rpc('owner_void_payment', { p_payment: p.id })
  if (err) { error.value = err.message; return }
  notice.value = 'Payment undone.'
  await loadAll()
}

function exportHistory() {
  const c = (n: number) => (n / 100).toFixed(2)
  downloadCsv(`payroll-${hist.year || 'all'}.csv`, [
    ['Paid on', 'Instructor', 'Type', 'Period start', 'Period end', 'Lessons', 'Lesson pay', 'Mileage', 'Adjustments', 'Taxable pay', 'Withheld', 'Suggested set-aside', 'Employer taxes', 'Sent', 'Method', 'Reference', 'Notes'],
    ...shownPayments.value.map((p) => [dateET(p.paid_at), nameOf(p.instructor_id), p.worker_type, p.period_start, p.period_end, p.lessons_count, c(p.wages_cents), c(p.mileage_cents), c(p.adjustments_cents), c(p.taxable_cents), c(p.withheld_cents), c(p.set_aside_cents), c(p.employer_cost_cents), c(p.net_paid_cents), p.method, p.reference ?? '', p.notes ?? '']),
  ])
}

async function saveSettings() {
  error.value = ''; notice.value = ''
  const clean = (o: Record<string, unknown>, label: string) => {
    const out: Record<string, number> = {}
    for (const [k, v] of Object.entries(o)) {
      const n = Number(String(v).trim())
      if (!Number.isFinite(n) || n < 0 || n > 100) throw new Error(`${label}: every rate must be a number from 0 to 100.`)
      out[k] = n
    }
    return out
  }
  try {
    if (!/^\d{4}-\d{2}-\d{2}$/.test(settings.anchor_date)) throw new Error('Choose the first day of a pay period.')
    const value = { frequency: settings.frequency, anchor_date: settings.anchor_date, payday_lag_days: Math.max(0, Math.round(Number(settings.payday_lag_days) || 0)), mileage_taxable: !!settings.mileage_taxable, contractor: clean(settings.contractor, 'Contractor rates'), employee: clean(settings.employee, 'Employee rates'), pay: { pay_gaps: !!settings.pay.pay_gaps, unpaid_break_minutes: Math.max(0, Math.round(Number(settings.pay.unpaid_break_minutes) || 0)), min_wage_cents: Math.round((Number(settings.pay.min_wage) || 0) * 100), overtime_after_hours: Math.max(1, Number(settings.pay.overtime_after_hours) || 40) } }
    saving.value = true
    const { error: err } = await supabase.from('payroll_settings').upsert({ id: true, settings: value })
    if (err) throw err
    notice.value = 'Saved. New estimates use these rates; payments already recorded don’t change.'
    await loadAll()
  } catch (e: any) { error.value = e?.message ?? 'Could not save' } finally { saving.value = false }
}

onMounted(loadAll)
</script>
