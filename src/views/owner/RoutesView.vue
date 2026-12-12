<template>
  <div>
    <div class="flex flex-wrap items-start justify-between gap-4 mb-6">
      <div>
        <h1 class="text-3xl font-bold">Routes &amp; scheduling</h1>
        <p class="text-gray-600 max-w-2xl">Assign lessons so instructors drive less and you keep more of each lesson, see every instructor’s day as a route, and find open gaps worth filling.</p>
      </div>
      <div class="flex flex-wrap items-end gap-3">
        <div><label class="label" for="r-from">From</label><input id="r-from" v-model="from" type="date" class="input" @change="load()" /></div>
        <div><label class="label" for="r-to">To</label><input id="r-to" v-model="to" type="date" class="input" @change="load()" /></div>
      </div>
    </div>

    <p v-if="error" class="text-red-600 mb-4" role="alert">{{ error }}</p>
    <p v-if="notice" class="text-green-700 mb-4" role="status">{{ notice }}</p>
    <p v-if="loading" class="text-gray-500">Loading…</p>

    <template v-else-if="data">
      <!-- Summary -->
      <div class="grid sm:grid-cols-2 lg:grid-cols-4 gap-4 mb-3">
        <div class="card p-5"><p class="text-sm text-gray-500">Lessons ({{ data.jobs.length }} total)</p><p class="text-3xl font-bold mt-1">{{ current.lessons - current.unassigned }} <span class="text-base font-normal text-gray-500">assigned</span></p>
          <p class="text-sm mt-1" :class="current.unassigned ? 'text-yellow-700' : 'text-gray-500'">{{ current.unassigned }} need an instructor</p></div>
        <div class="card p-5"><p class="text-sm text-gray-500">Est. margin (assigned lessons)</p><p class="text-3xl font-bold mt-1" :class="current.marginCents < 0 ? 'text-red-600' : 'text-green-700'">{{ money(current.marginCents) }}</p>
          <p class="text-sm text-gray-500 mt-1">{{ money(current.revenueCents) }} revenue − {{ money(current.wageCents + current.mileageCents) }} pay &amp; mileage</p></div>
        <div class="card p-5"><p class="text-sm text-gray-500">Instructor driving</p><p class="text-3xl font-bold mt-1">{{ hours(current.driveMinutes) }}</p>
          <p class="text-sm text-gray-500 mt-1">{{ current.miles.toFixed(0) }} miles between lessons</p></div>
        <div class="card p-5"><p class="text-sm text-gray-500">Time spent teaching</p><p class="text-3xl font-bold mt-1">{{ Math.round(current.utilization * 100) }}%</p>
          <p class="text-sm mt-1" :class="current.conflicts ? 'text-red-600' : 'text-gray-500'">{{ current.conflicts ? `${current.conflicts} tight/impossible connection${current.conflicts === 1 ? '' : 's'}` : 'No impossible connections' }}</p></div>
      </div>
      <div class="flex flex-wrap items-center gap-3 mb-2 text-sm">
        <span :class="mapsOk ? 'badge-success' : 'badge-warning'">{{ mapsOk ? 'Google Maps' : 'Estimated' }}</span>
        <span class="text-gray-600">{{ mapsStatus }}</span>
        <label class="flex items-center gap-2 ml-auto"><input v-model="useGoogle" type="checkbox" class="w-4 h-4" @change="applyGoogle()" /> Use Google Maps drive times</label>
      </div>
      <p class="text-xs text-gray-500 mb-6">Estimates: revenue per lesson is the package price minus Stripe’s card fee (2.9% + 30¢), ÷ lessons in it; mileage is estimated from drive times (instructors are paid on the miles they log). When Google Maps is connected, drive times between lessons on the same day are real road times; otherwise they are zone-to-zone estimates.</p>

      <!-- Tabs -->
      <div class="flex gap-2 mb-6 border-b border-gray-200" role="tablist">
        <button v-for="t in TABS" :key="t.id" type="button" role="tab" :aria-selected="tab === t.id" class="px-4 py-2 text-sm font-medium border-b-2 -mb-px" :class="tab === t.id ? 'border-primary text-primary' : 'border-transparent text-gray-600 hover:text-text'" @click="tab = t.id">{{ t.label }}</button>
      </div>

      <!-- Settings -->
      <BufferSetting @saved="onBuffer" />

      <details class="card mb-6">
        <summary class="cursor-pointer px-5 py-3 font-medium">Planner settings</summary>
        <div class="p-5 grid sm:grid-cols-2 lg:grid-cols-3 gap-5 border-t border-gray-100">
          <div class="lg:col-span-3">
            <label class="label" for="s-pri">What matters most when choosing instructors</label>
            <input id="s-pri" v-model.number="priority" type="range" min="0" max="100" step="5" class="w-full" />
            <div class="flex justify-between text-xs text-gray-500"><span>Least driving for instructors</span><span>{{ priority }}</span><span>Lowest cost to me</span></div>
            <p class="text-xs text-gray-500 mt-1">At “lowest cost”, a cheaper instructor is preferred even if they drive more. At “least driving”, lessons go to whoever is already nearby. Unpaid driving time is valued at the instructor’s hourly rate.</p>
          </div>
          <div class="lg:col-span-3">
            <label class="label" for="s-cont">Keep each child with one instructor for their whole package</label>
            <select id="s-cont" v-model="continuity" class="input max-w-md">
              <option value="prefer">Strongly prefer (switch only when needed)</option>
              <option value="strict">Always (leave the lesson unassigned instead of switching)</option>
              <option value="off">Don’t consider it</option>
            </select>
            <p class="text-xs text-gray-500 mt-1">A package remembers the instructor who gave its first lesson. “Strongly prefer” treats a switch as costing about $50, so it only happens when that instructor truly can’t do the lesson.</p>
          </div>
          <div class="lg:col-span-3">
            <label class="label" for="s-area">Keep each instructor in the same area</label>
            <select id="s-area" v-model.number="areaPenalty" class="input max-w-md">
              <option :value="4000">Strongly (only cross zones when it really saves money)</option>
              <option :value="1500">Some (default)</option>
              <option :value="0">Don’t consider it</option>
            </select>
            <p class="text-xs text-gray-500 mt-1">Sending an instructor to a zone they aren’t already working in costs extra (about $15 for “some”, less if the zone is next door). Lessons go to whoever is already nearby, and each instructor settles into a few neighbouring zones.</p>
          </div>
          <div><label class="label" for="s-mph">Average driving speed (mph)</label><input id="s-mph" v-model.number="cfg.avgMph" type="number" min="10" max="70" class="input" /></div>
          <div><label class="label" for="s-intra">Drive within a zone (minutes)</label><input id="s-intra" v-model.number="cfg.intraZoneMinutes" type="number" min="1" max="60" class="input" /></div>
        </div>
      </details>

      <!-- DRAFT ROUTES -->
      <section v-show="tab === 'draft'">
        <p class="text-gray-600 max-w-3xl mb-4">Build one schedule per instructor for the whole month: Schedule 1 is the same instructor every day they work, kept in the same area and around the same hours. Pick an instructor once and the whole month is assigned. Parents keep seeing “This lesson has not been assigned an instructor yet” until you assign a schedule.</p>
        <div class="flex flex-wrap items-end gap-4 mb-4">
          <div><label class="label" for="dr-style">How to build schedules</label>
            <select id="dr-style" v-model="draftStyle" class="input min-w-[18rem]"><option value="stack">Full schedules: A-B-C-D-E-F from opening time (lesson times change)</option><option value="keep">Keep the times parents picked (only small moves)</option></select></div>
          <label class="flex items-center gap-2 pb-3"><input v-model="sameArea" type="checkbox" class="w-4 h-4" /> Never leave one area (only if there are enough lessons in it)</label>
          <div><label class="label" for="dr-gap">Longest wait between lessons</label>
            <select id="dr-gap" v-model.number="draftGap" class="input"><option :value="15">15 minutes</option><option :value="20">20 minutes</option><option :value="30">30 minutes</option><option :value="45">45 minutes</option></select></div>
          <div><label class="label" for="dr-min">Shortest workday for an instructor</label>
            <select id="dr-min" v-model.number="minDayMinutes" class="input"><option :value="0">No minimum</option><option :value="60">1 hour</option><option :value="90">1.5 hours</option><option :value="120">2 hours</option><option :value="180">3 hours</option></select></div>
          <div v-if="draftStyle === 'keep'"><label class="label" for="dr-shift">Move lesson times by up to</label>
            <select id="dr-shift" v-model.number="draftShift" class="input"><option :value="0">Don’t move times</option><option :value="15">15 minutes</option><option :value="30">30 minutes</option><option :value="45">45 minutes</option><option :value="60">60 minutes</option></select></div>
        </div>
        <p v-if="draftStyle === 'stack'" class="text-xs text-gray-600 mb-3 max-w-3xl"><strong>Full schedules</strong> rebuild each day into the fewest routes: every route starts when the school opens and runs lesson after lesson, nearby areas together, with only the drive and buffer between lessons. That changes lesson times, so parents see the new time after you save (their lesson is still “requested” until an instructor is assigned). Areas too far apart for a short drive become separate routes.</p>
        <p v-else class="text-xs text-gray-500 mb-3 max-w-3xl">Routes are built for the lowest cost: waiting between lessons is paid time (a gap of 30 minutes or more counts as an unpaid break), and every extra route means another instructor, so lessons are chained to cut both. A lesson only follows another if the wait is within the limit (drive time and buffer are always included). Allowing times to move lets routes stack tighter; moved lessons are marked, and nothing changes for parents until you press Save.</p>
        <div class="flex flex-wrap items-center gap-3 mb-4">
          <button type="button" class="btn-accent px-5 py-3" :disabled="!draftSource.length" @click="buildDraft">Build schedules from {{ draftSource.length }} lesson{{ draftSource.length === 1 ? '' : 's' }}</button>
          <button type="button" class="btn-primary px-5 py-3" :disabled="!draftDirty || savingDraft" @click="saveDraft">{{ savingDraft ? 'Saving…' : movedCount ? `Save schedules (moves ${movedCount} lesson time${movedCount === 1 ? '' : 's'})` : 'Save schedules' }}</button>
          <button type="button" class="btn-outline px-5 py-3" :disabled="!draftSchedules.length || draftDirty" :title="draftDirty ? 'Save the schedules first' : ''" @click="autoPick">Pick best instructors</button>
          <button type="button" class="btn-primary px-5 py-3" :disabled="draftDirty || busy === 'sch-all' || !pickedCount" @click="assignAllPicked">{{ busy === 'sch-all' ? 'Assigning…' : `Assign all picked schedules (${pickedCount})` }}</button>
          <span v-if="draftDirty" class="badge-warning">Not saved yet</span>
          <span v-else-if="draftPlans.length" class="badge-success">Saved</span>
          <span v-if="draftPlans.length" class="text-sm text-gray-600">{{ draftSchedules.length }} instructor schedule{{ draftSchedules.length === 1 ? '' : 's' }} for the month ({{ draftRouteCount }} needed on the busiest day) · longest wait {{ longestWait }} min</span>
          <span v-if="draftPlans.length" class="text-sm text-gray-600">Paid waiting {{ draftTotals.wait }} min (~{{ money(draftTotals.waitCents) }}) · est. margin {{ money(draftTotals.margin) }} (after {{ employerTaxPct }}% employer payroll taxes)</span>
        </div>
        <p v-if="!draftSource.length && !draftPlans.length" class="text-gray-600">No lessons without an instructor between {{ from }} and {{ to }}. Change the dates at the top to the month you want to plan.</p>
        <div v-if="draftLeft.length" class="card p-4 mb-4 border-yellow-300">
          <h3 class="font-medium text-yellow-800 mb-1">Couldn’t fit {{ draftLeft.length }} lesson{{ draftLeft.length === 1 ? '' : 's' }} into a schedule</h3>
          <p class="text-xs text-gray-600 mb-1">These stay unassigned. Lessons on a day that can’t fill the minimum workday are listed here so you can move them to another day.</p>
          <ul class="text-sm space-y-1"><li v-for="u in draftLeft" :key="u.job.id">{{ when(u.job) }} · {{ (u.job as PlanJob).swimmer }}: {{ u.reasons.join('; ') }}</li></ul>
        </div>
        <p v-if="sameArea && thinSchedules" class="text-sm text-yellow-800 mb-3 max-w-3xl">{{ thinSchedules }} schedule{{ thinSchedules === 1 ? '' : 's' }} get about one lesson a day because “Never leave one area” is on. Untick it and nearby areas (within the longest wait) are stacked into the same schedule, so each instructor’s day fills up.</p>
        <div class="space-y-6">
          <div v-for="sc in draftSchedules" :key="sc.no" class="card p-4">
            <div class="flex flex-wrap items-baseline gap-x-4 gap-y-1 mb-2">
              <h3 class="font-semibold text-lg">Schedule {{ sc.no }}</h3>
              <span class="font-semibold text-lg" :class="sc.margin >= 0 ? 'text-green-700' : 'text-red-600'">{{ money(sc.margin) }} margin<span class="text-sm font-normal text-gray-500"> ({{ sc.marginPct }}%)</span></span>
              <span class="text-sm text-gray-600">{{ sc.days }} day{{ sc.days === 1 ? '' : 's' }} · {{ sc.lessons }} lesson{{ sc.lessons === 1 ? '' : 's' }} · about {{ sc.avgStartText }} · {{ sc.areas }}</span>
              <span v-if="sc.wait" class="text-xs text-gray-500">{{ sc.wait }} min paid waiting in total</span>
            </div>
            <div class="flex flex-wrap items-center gap-2 mb-2">
              <label class="text-sm text-gray-600" :for="`sc-${sc.no}`">Instructor for the whole schedule</label>
              <select :id="`sc-${sc.no}`" v-model="routeChoice[`sch-${sc.no}`]" class="input min-w-[16rem]">
                <option value="" disabled>Choose instructor…</option>
                <option v-for="o in scheduleOptions(sc)" :key="o.id" :value="o.id" :disabled="o.fits === 0">{{ o.name }} — {{ o.fits === sc.days ? `fits all ${sc.days} days` : o.fits === 0 ? 'can’t take any day' : `fits ${o.fits} of ${sc.days} days` }}</option>
              </select>
              <button type="button" class="btn-primary px-4 py-3" :disabled="!routeChoice[`sch-${sc.no}`] || draftDirty || busy === `sch-${sc.no}`" :title="draftDirty ? 'Save the schedules first' : ''" @click="assignSchedule(sc)">{{ busy === `sch-${sc.no}` ? 'Assigning…' : 'Assign whole month' }}</button>
              <span v-if="draftDirty" class="text-xs text-yellow-700">Save schedules first</span>
            </div>
            <p v-if="routeChoice[`sch-${sc.no}`] && scheduleProblems(sc, routeChoice[`sch-${sc.no}`]).length" class="text-xs text-yellow-800 mb-2">Days that won’t fit this instructor (they stay unassigned): {{ scheduleProblems(sc, routeChoice[`sch-${sc.no}`]).join('; ') }}</p>
            <div class="overflow-x-auto">
              <div class="min-w-[44rem]">
                <div class="grid grid-cols-7 gap-1 text-xs font-medium text-gray-500 mb-1"><div v-for="d in ['Mon','Tue','Wed','Thu','Fri','Sat','Sun']" :key="d" class="px-1">{{ d }}</div></div>
                <div v-for="(wk, wi) in calendarWeeks(sc)" :key="wi" class="grid grid-cols-7 gap-1 mb-1">
                  <button v-for="c in wk" :key="c.date" type="button" :disabled="!c.plan"
                    class="text-left rounded border p-1.5 min-h-[4.5rem] text-xs leading-tight"
                    :class="[c.plan ? 'bg-white hover:border-primary cursor-pointer' : 'bg-gray-50 text-gray-400 cursor-default', pickedDay[sc.no] === c.date ? 'border-primary ring-2 ring-primary/30' : 'border-gray-200', !c.inRange ? 'opacity-40' : '']"
                    :aria-label="c.plan ? `${dayText(c.date)}: ${c.plan.jobs.length} lessons` : `${dayText(c.date)}: no lessons`" @click="pickedDay[sc.no] = pickedDay[sc.no] === c.date ? '' : c.date">
                    <div class="font-medium" :class="c.plan ? 'text-gray-800' : ''">{{ c.label }}</div>
                    <template v-if="c.plan">
                      <div class="text-primary font-medium">{{ c.plan.jobs.length }} lesson{{ c.plan.jobs.length === 1 ? '' : 's' }}</div>
                      <div class="text-gray-600">{{ c.span }}</div>
                    </template>
                  </button>
                </div>
              </div>
            </div>
            <p v-if="!pickedDay[sc.no]" class="text-xs text-gray-500 mt-1">Click a day to see its lessons in order and move them.</p>
            <div v-for="p in sc.plans.filter((x) => x.date === pickedDay[sc.no])" :key="p.workerId + p.date" class="mt-3">
              <DayRoute :plan="p" :show-money="true" :show-date="true" :zone-name="(id: string) => zoneLabel(data!, id)" />
              <details class="mt-2 text-sm">
                <summary class="cursor-pointer text-primary">Move lessons between schedules</summary>
                <ul class="mt-2 space-y-1">
                  <li v-for="j in p.jobs" :key="j.id" class="flex flex-wrap items-center gap-2">
                    <span class="flex-1 min-w-[14rem]">{{ fmtTime(iso(j.start)) }} · {{ j.swimmer }} <span class="text-gray-500">({{ zoneLabel(data!, j.zoneId) }})</span><span v-if="draftTimes[j.id]" class="badge-warning ml-2">moved from {{ fmtTime(iso(origStart(j.id))) }}</span></span>
                    <select :aria-label="`Schedule for ${j.swimmer}`" class="input !py-1 w-40" :value="draftMap[j.id]" @change="moveToRoute(j.id, Number(($event.target as HTMLSelectElement).value))">
                      <option v-for="n in routeNumbers" :key="n" :value="n">Schedule {{ n }}</option>
                      <option :value="routeNumbers.length + 1">New schedule</option>
                    </select>
                  </li>
                </ul>
              </details>
            </div>
          </div>
        </div>
      </section>

      <!-- ASSIGN -->
      <section v-show="tab === 'assign'">
        <div class="flex flex-wrap items-center gap-3 mb-4">
          <button type="button" class="btn-accent px-5 py-3" :disabled="!data.jobs.length" @click="suggest">Suggest the best assignments</button>
          <label class="flex items-center gap-2 text-sm"><input v-model="rebalance" type="checkbox" class="w-4 h-4" /> Also consider moving lessons that already have an instructor</label>
        </div>
        <p v-if="rebalance" class="text-sm text-yellow-700 mb-4">Moving an already-assigned lesson changes who the customer sees. You approve each move below before anything changes.</p>

        <!-- Suggestions -->
        <div v-if="suggested" class="card p-5 mb-8 border-accent/40">
          <div class="flex flex-wrap items-start justify-between gap-3 mb-3">
            <h2 class="font-semibold text-lg">Suggested changes</h2>
            <div class="flex gap-2">
              <button type="button" class="btn-ghost px-3 py-1.5 text-sm" @click="selectAll(true)">Select all</button>
              <button type="button" class="btn-ghost px-3 py-1.5 text-sm" @click="selectAll(false)">Clear</button>
              <button type="button" class="btn-primary px-4 py-2" :disabled="applying || !selectedCount" @click="applySelected">{{ applying ? 'Applying…' : `Apply ${selectedCount} selected` }}</button>
            </div>
          </div>
          <p v-if="!proposals.length" class="text-gray-600">Nothing to change: every lesson that can be assigned already is, in the best way I can find.</p>
          <template v-else>
            <p class="text-sm text-gray-700 mb-3">
              If you apply the selected changes: driving
              <strong :class="deltaClass(afterSel.driveMinutes - current.driveMinutes, true)">{{ signed(Math.round(afterSel.driveMinutes - current.driveMinutes)) }} min</strong>,
              est. margin <strong :class="deltaClass(afterSel.marginCents - current.marginCents, false)">{{ signedMoney(afterSel.marginCents - current.marginCents) }}</strong>,
              {{ current.unassigned - afterSel.unassigned }} more lesson(s) covered.
            </p>
            <ul class="divide-y divide-gray-100">
              <li v-for="p in proposals" :key="p.job.id" class="py-3 flex flex-wrap items-center gap-3">
                <input :id="`pp-${p.job.id}`" v-model="picked[p.job.id]" type="checkbox" class="w-4 h-4" />
                <label :for="`pp-${p.job.id}`" class="flex-1 min-w-[16rem] cursor-pointer">
                  <span class="font-medium">{{ fmtDateTime(iso(p.start)) }}<template v-if="isOpen(p.job)"> – {{ fmtTime(iso(p.end)) }}</template> · {{ p.job.swimmer }}</span>
                  <span v-if="isOpen(p.job)" class="block text-xs text-primary">Client is free {{ fmtTime(iso(p.job.windowStart!)) }} – {{ fmtTime(iso(p.job.windowEnd!)) }}; exact time picked to fit the route</span>
                  <span class="block text-sm text-gray-600">{{ zoneLabel(data, p.job.zoneId) }} · {{ p.job.addressText }}</span>
                </label>
                <span class="text-sm">
                  <span v-if="p.job.instructorId" class="text-gray-500">{{ nameOf(p.job.instructorId) }} → </span>
                  <strong>{{ nameOf(p.workerId) }}</strong>
                  <span v-if="switchedIds.has(p.job.id)" class="badge-warning ml-2" :title="`This package is with ${nameOf(p.job.stickyWorkerId ?? null)}`">switches instructor</span>
                </span>
              </li>
            </ul>
          </template>
          <div v-if="leftOver.length" class="mt-4 pt-4 border-t border-gray-100">
            <h3 class="font-medium text-yellow-800 mb-2">Couldn’t place {{ leftOver.length }} lesson{{ leftOver.length === 1 ? '' : 's' }}</h3>
            <ul class="text-sm space-y-1">
              <li v-for="u in leftOver" :key="u.job.id"><strong>{{ when(u.job) }} · {{ u.job.swimmer }} ({{ zoneLabel(data, u.job.zoneId) }})</strong> — {{ u.reasons.join('; ') || 'no instructor is available' }}</li>
            </ul>
          </div>
        </div>

        <!-- Needs an instructor -->
        <h2 class="text-xl font-semibold mb-3">Needs an instructor <span class="badge-warning ml-2">{{ unassigned.length }}</span></h2>
        <p v-if="!unassigned.length" class="text-gray-600 mb-6">Everything in this range is assigned.</p>
        <ul class="space-y-3 mb-10">
          <li v-for="j in unassigned" :key="j.id" class="card p-5 flex flex-wrap items-center justify-between gap-4">
            <div>
              <p class="font-medium">{{ when(j) }}</p>
              <p class="text-sm text-gray-600">{{ j.swimmer }} · {{ j.client }} · {{ j.addressText }} ({{ zoneLabel(data, j.zoneId) }})</p>
              <p v-if="j.stickyWorkerId" class="text-xs text-primary mt-0.5">Package instructor: {{ nameOf(j.stickyWorkerId) }}</p>
            </div>
            <div class="flex items-center gap-2">
              <select v-model="choice[j.id]" class="input min-w-[14rem]" :aria-label="`Instructor for ${j.swimmer}`">
                <option value="" disabled>Choose instructor…</option>
                <option v-for="o in options(j)" :key="o.id" :value="o.id">{{ o.name }}{{ o.extra }}</option>
              </select>
              <button type="button" class="btn-primary px-4 py-3" :disabled="!choice[j.id] || busy === j.id" @click="assignOne(j, choice[j.id])">Assign</button>
            </div>
            <p v-if="!options(j).length" class="w-full text-sm text-yellow-700">No instructor can take this one: {{ whyNot(j) }}</p>
          </li>
        </ul>

        <h2 class="text-xl font-semibold mb-3">Assigned <span class="badge-primary ml-2">{{ assigned.length }}</span></h2>
        <p v-if="!assigned.length" class="text-gray-600">Nothing assigned in this range.</p>
        <div v-for="g in assignedByWorker" :key="g.id" class="mb-6">
          <h3 class="font-medium mb-2">{{ g.name }} <span class="text-sm text-gray-500">· {{ g.items.length }} lesson{{ g.items.length === 1 ? '' : 's' }}</span></h3>
          <ul class="space-y-2">
            <li v-for="j in g.items" :key="j.id" class="card p-4 flex flex-wrap items-center justify-between gap-3">
              <div>
                <p class="font-medium">{{ fmtDateTime(iso(j.start)) }} – {{ fmtTime(iso(j.end)) }}</p>
                <p class="text-sm text-gray-600">{{ j.swimmer }} · {{ j.addressText }} ({{ zoneLabel(data, j.zoneId) }})</p>
              </div>
              <div class="flex items-center gap-3">
                <span :class="statusBadge(j.status)">{{ label(j.status) }}</span>
                <button type="button" class="btn-ghost px-3 py-2 text-sm" :disabled="busy === j.id" @click="unassignOne(j)">Unassign</button>
              </div>
            </li>
          </ul>
        </div>
      </section>

      <!-- DAY ROUTES -->
      <section v-show="tab === 'days'">
        <div class="flex flex-wrap items-center gap-4 mb-4">
          <div>
            <label class="label" for="d-day">Day</label>
            <select id="d-day" v-model="dayFilter" class="input"><option value="">All days in range</option><option v-for="d in planDates" :key="d" :value="d">{{ dayText(d) }}</option></select>
          </div>
          <label v-if="proposals.length" class="flex items-center gap-2 text-sm mt-5"><input v-model="viewProposed" type="checkbox" class="w-4 h-4" /> Show routes as they would be with my selected suggestions</label>
        </div>
        <p v-if="!shownPlans.length" class="text-gray-600">No assigned lessons for that selection.</p>
        <div class="space-y-5">
          <DayRoute v-for="p in shownPlans" :key="p.workerId + p.date" :plan="p" :show-money="true" :show-date="true" :zone-name="(id: string) => zoneLabel(data!, id)" />
        </div>

        <h2 class="text-xl font-semibold mt-10 mb-3">Instructor comparison</h2>
        <div class="card overflow-x-auto">
          <table class="w-full text-sm">
            <thead class="bg-gray-50 text-left text-gray-600"><tr><th class="p-3">Instructor</th><th class="p-3 text-right">Lessons</th><th class="p-3 text-right">Teaching</th><th class="p-3 text-right">Driving</th><th class="p-3 text-right">Teaching share</th><th class="p-3 text-right">Pay + mileage</th><th class="p-3 text-right">Est. margin</th></tr></thead>
            <tbody>
              <tr v-for="r in perInstructor" :key="r.id" class="border-t border-gray-100">
                <td class="p-3 font-medium">{{ r.name }}</td><td class="p-3 text-right">{{ r.s.lessons }}</td><td class="p-3 text-right">{{ hours(r.s.teachMinutes) }}</td>
                <td class="p-3 text-right">{{ Math.round(r.s.driveMinutes) }} min</td><td class="p-3 text-right">{{ Math.round(r.s.utilization * 100) }}%</td>
                <td class="p-3 text-right">{{ money(r.s.wageCents + r.s.mileageCents) }}</td><td class="p-3 text-right font-semibold">{{ money(r.s.marginCents) }}</td>
              </tr>
              <tr v-if="!perInstructor.length"><td colspan="7" class="p-4 text-gray-500">No assigned lessons yet.</td></tr>
            </tbody>
          </table>
        </div>
      </section>

      <!-- OPEN SLOTS -->
      <section v-show="tab === 'slots'">
        <p class="text-gray-600 max-w-2xl mb-4">Gaps in instructors’ days where another lesson fits with little extra driving, because they’re already nearby. Fill these first: it’s extra income for almost no extra drive.</p>
        <div class="flex flex-wrap items-end gap-4 mb-5">
          <div><label class="label" for="o-len">Lesson length (min)</label><input id="o-len" v-model.number="slotCfg.lessonMinutes" type="number" min="15" max="120" step="5" class="input w-28" /></div>
          <div><label class="label" for="o-extra">Max extra driving (min)</label><input id="o-extra" v-model.number="slotCfg.maxExtraDrive" type="number" min="0" max="60" class="input w-28" /></div>
          <div><label class="label" for="o-open">Working day starts</label><input id="o-open" v-model="slotCfg.open" type="time" class="input" /></div>
          <div><label class="label" for="o-close">…and ends</label><input id="o-close" v-model="slotCfg.close" type="time" class="input" /></div>
        </div>
        <p v-if="!slotGroups.length" class="text-gray-600">No gaps that fit. Try a shorter lesson length or allow more extra driving.</p>
        <ul class="space-y-3">
          <li v-for="g in slotGroups" :key="g.key" class="card p-4">
            <p class="font-medium">{{ dayText(g.date) }} · {{ g.workerName }}: open {{ fmtTime(iso(g.start)) }} – {{ fmtTime(iso(g.end)) }}</p>
            <p class="text-sm text-gray-600 mt-1">
              Best areas to offer:
              <span v-for="(z, n) in g.zones" :key="z.zoneId"><template v-if="n">, </template><strong>{{ zoneLabel(data, z.zoneId) }}</strong> ({{ z.extra === 0 ? 'no extra driving' : `+${z.extra} min` }})</span>
              <span class="text-gray-400"> · {{ g.free >= 60 ? `${Math.floor(g.free / 60)}h ${g.free % 60}m` : `${g.free} min` }} of slack beyond one lesson</span>
            </p>
          </li>
        </ul>
        <p v-if="slotGroups.length >= SLOT_LIMIT" class="text-xs text-gray-500 mt-3">Showing the first {{ SLOT_LIMIT }}.</p>
      </section>
    </template>
  </div>
</template>

<script setup lang="ts">
import BufferSetting from '@/components/BufferSetting.vue'
import { computed, onMounted, reactive, ref, watch } from 'vue'
import { useRoute } from 'vue-router'
import { supabase } from '@/utils/supabase'
import DayRoute from '@/components/DayRoute.vue'
import { workRules } from '@/utils/rules'
import { windowsOn, type HoursRow } from '@/utils/slots'
import { loadGoogleLegs } from '@/utils/googleLegs'
import { buildDayPlans, loadPlanData, summarizePlan, zoneLabel, type DayPlan, type PlanData, type PlanJob } from '@/utils/planData'
import { DEFAULT_ROUTING, bestPlacement, canAdd, dayCost, draftRoutes, enforceMinimumDay, etDayMinutes, findOpenSlots, linkSchedules, optimizeAssignments, stackDays, whyNoPlacement, type Job, type Worker } from '@/utils/routing'
import { addDays, dateET, etToIso, fmtDateTime, fmtTime, label, money, statusBadge, todayET } from '@/utils/format'

const TABS = [{ id: 'draft', label: 'Draft routes' }, { id: 'assign', label: 'Assign lessons' }, { id: 'days', label: 'Day routes' }, { id: 'slots', label: 'Open slots to fill' }] as const
const SLOT_LIMIT = 60

const route = useRoute()
const qFrom = typeof route.query.from === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(route.query.from) ? route.query.from : ''
const qTo = typeof route.query.to === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(route.query.to) ? route.query.to : ''
const from = ref(qFrom || todayET())
const to = ref(qTo || addDays(from.value, 7))
const data = ref<PlanData | null>(null)
const loading = ref(true)
const error = ref('')
const notice = ref('')
const qTab = typeof route.query.tab === 'string' ? route.query.tab : ''
const tab = ref<(typeof TABS)[number]['id']>((TABS.find((t) => t.id === qTab)?.id ?? 'draft') as (typeof TABS)[number]['id'])
watch(() => route.query.tab, (v) => { const t = TABS.find((x) => x.id === v); if (t) tab.value = t.id })
const priority = ref(50)
const cfg = reactive({ ...DEFAULT_ROUTING })
function onBuffer(n: number, grid?: number) { cfg.changeoverMinutes = n; if (grid) cfg.startGridMinutes = grid; suggested.value = false; proposals.value = []; notice.value = `Settings saved. Run “Suggest the best assignments” again to use it.` }
const useGoogle = ref(true)
const mapsStatus = ref('')
const mapsOk = ref(false)
const rebalance = ref(false)
const continuity = ref<'off' | 'prefer' | 'strict'>('prefer')
const areaPenalty = ref(1500)
const switchedIds = ref<Set<string>>(new Set())
const suggested = ref(false)
const proposals = ref<{ job: PlanJob; workerId: string; start: number; end: number }[]>([])
const leftOver = ref<{ job: PlanJob; reasons: string[] }[]>([])
const picked = reactive<Record<string, boolean>>({})
const choice = reactive<Record<string, string>>({})
const busy = ref('')
const applying = ref(false)
const dayFilter = ref('')
const viewProposed = ref(false)
const slotCfg = reactive({ lessonMinutes: 30, maxExtraDrive: 15, open: '08:00', close: '19:00' })

const iso = (ms: number) => new Date(ms).toISOString()
const hours = (m: number) => `${Math.floor(m / 60)}h ${String(Math.round(m % 60)).padStart(2, '0')}m`
const signed = (n: number) => (n > 0 ? `+${n}` : String(n))
const signedMoney = (c: number) => `${c >= 0 ? '+' : '−'}${money(Math.abs(c))}`
const dayText = (d: string) => new Date(`${d}T12:00:00`).toLocaleDateString('en-US', { weekday: 'short', month: 'short', day: 'numeric' })
/** Good = driving down / margin up */
const deltaClass = (delta: number, lowerIsBetter: boolean) => (delta === 0 ? '' : (delta < 0) === lowerIsBetter ? 'text-green-700' : 'text-red-600')
const nameOf = (id: string | null) => data.value?.workers.find((w) => w.id === id)?.name ?? 'Instructor'
const minutesToMs = (date: string, mins: number) => new Date(etToIso(date, `${String(Math.floor(mins / 60)).padStart(2, '0')}:${String(mins % 60).padStart(2, '0')}`)).getTime()

const unassigned = computed(() => (data.value?.jobs ?? []).filter((j) => !j.instructorId))
const assigned = computed(() => (data.value?.jobs ?? []).filter((j) => j.instructorId))
const assignedByWorker = computed(() => {
  const m = new Map<string, PlanJob[]>()
  for (const j of assigned.value) (m.get(j.instructorId!) ?? m.set(j.instructorId!, []).get(j.instructorId!)!).push(j)
  return [...m.entries()].map(([id, items]) => ({ id, name: nameOf(id), items }))
})

/** Lessons with the exact times the selected suggestions would give them */
const proposedJobs = computed(() => {
  const t = new Map(proposals.value.filter((p) => picked[p.job.id]).map((p) => [p.job.id, p]))
  return (data.value?.jobs ?? []).map((j) => { const p = t.get(j.id); return p ? { ...j, start: p.start, end: p.end } : j })
})
const summarize = (assignOf: (j: PlanJob) => string | null, jobs: PlanJob[] = data.value!.jobs) => summarizePlan(jobs, data.value!.workers, data.value!.zones, assignOf, cfg)
const current = computed(() => summarize((j) => j.instructorId))
const proposedMap = computed(() => {
  const m: Record<string, string> = {}
  for (const p of proposals.value) if (picked[p.job.id]) m[p.job.id] = p.workerId
  return m
})
const afterSel = computed(() => summarize((j) => proposedMap.value[j.id] ?? j.instructorId, proposedJobs.value))
const selectedCount = computed(() => Object.keys(proposedMap.value).length)

const planDates = computed(() => [...new Set((data.value?.jobs ?? []).map((j) => j.date))].sort())
const shownPlans = computed(() => {
  if (!data.value) return []
  const plans = buildDayPlans(viewProposed.value ? proposedJobs.value : data.value.jobs, data.value.workers, data.value.zones, (j) => (viewProposed.value ? proposedMap.value[j.id] ?? j.instructorId : j.instructorId), cfg)
  return dayFilter.value ? plans.filter((p) => p.date === dayFilter.value) : plans
})
const perInstructor = computed(() => {
  if (!data.value) return []
  const out: { id: string; name: string; s: ReturnType<typeof summarizePlan> }[] = []
  for (const w of data.value.workers) {
    const mine = data.value.jobs.filter((j) => j.instructorId === w.id)
    if (mine.length) out.push({ id: w.id, name: w.name, s: summarizePlan(mine, data.value.workers, data.value.zones, () => w.id, cfg) })
  }
  return out
})

/** Everyone's lessons for the day, as seen by the optimiser (fixed = not being moved). */
function byWorker(jobs: PlanJob[], skip: Set<string>): Record<string, Job[]> {
  const out: Record<string, Job[]> = {}
  for (const j of jobs) if (j.instructorId && !skip.has(j.id)) (out[j.instructorId] ??= []).push(j)
  return out
}

function options(j: PlanJob) {
  if (!data.value) return []
  const fixed = byWorker(data.value.jobs, new Set([j.id]))
  const res: { id: string; name: string; extra: string; cost: number }[] = []
  for (const w of data.value.workers) {
    const mine = (fixed[w.id] ?? []).filter((x) => x.date === j.date)
    const placed = bestPlacement(mine, j, w, data.value.zones, cfg)
    if (!placed) continue
    const extra = dayCost([...mine, placed], w, data.value.zones, cfg, priority.value / 100) - dayCost(mine, w, data.value.zones, cfg, priority.value / 100)
    res.push({ id: w.id, name: w.name, extra: '', cost: extra - (w.id === j.stickyWorkerId ? 1e6 : 0) })
  }
  res.sort((a, b) => a.cost - b.cost)
  return res.map((r, n) => ({ ...r, extra: r.id === j.stickyWorkerId ? '  (their package instructor)' : n === 0 && res.length > 1 ? '  (best fit)' : '' }))
}

function whyNot(j: PlanJob): string {
  if (!data.value) return ''
  const fixed = byWorker(data.value.jobs, new Set([j.id]))
  const reasons = data.value.workers.map((w) => {
    const r = whyNoPlacement((fixed[w.id] ?? []).filter((x) => x.date === j.date), j, w, data.value!.zones, cfg)
    return r ? `${w.name} ${r}` : ''
  }).filter(Boolean)
  return reasons.length ? reasons.join('; ') + '.' : 'there are no active instructors. Add one under Instructors.'
}

/** How a lesson's time reads: its exact time, or the client's window while the time is still open */
const isOpen = (j: Job) => j.windowStart != null && j.windowEnd != null
const when = (j: Job) => (isOpen(j) ? `${fmtDateTime(iso(j.windowStart!))} – ${fmtTime(iso(j.windowEnd!))} window` : `${fmtDateTime(iso(j.start))} – ${fmtTime(iso(j.end))}`)

function suggest() {
  if (!data.value) return
  error.value = ''; notice.value = ''
  const movable = data.value.jobs.filter((j) => !j.instructorId || rebalance.value)
  const fixed = byWorker(data.value.jobs, new Set(movable.map((j) => j.id)))
  const res = optimizeAssignments({ jobs: movable, fixed, workers: data.value.workers, zones: data.value.zones, cfg, priority: priority.value / 100, continuity: continuity.value, areaPenaltyCents: areaPenalty.value })
  switchedIds.value = new Set(res.switched)
  const byId = new Map(data.value.jobs.map((j) => [j.id, j]))
  proposals.value = Object.entries(res.assignments)
    .filter(([jobId, wid]) => byId.get(jobId)!.instructorId !== wid)
    .map(([jobId, wid]) => { const t = res.times[jobId]; const j = byId.get(jobId)!; return { job: j, workerId: wid, start: t?.start ?? j.start, end: t?.end ?? j.end } })
    .sort((a, b) => a.start - b.start)
  leftOver.value = res.unassigned.filter((u) => !byId.get(u.job.id)!.instructorId).map((u) => ({ job: byId.get(u.job.id)!, reasons: u.reasons }))
  for (const k of Object.keys(picked)) delete picked[k]
  for (const p of proposals.value) picked[p.job.id] = true
  suggested.value = true
}
// ---- Draft routes (before any instructor is chosen) ----
const draftMap = ref<Record<string, number>>({})
const draftTimes = ref<Record<string, { start: number; end: number }>>({})
const draftStyle = ref<'stack' | 'keep'>('stack')
const sameArea = ref(false)
const draftGap = ref(20)
const employerTaxPct = ref(7.65)   // employer Social Security + Medicare + unemployment, from Payroll settings (W-2 employees)
const minDayMinutes = ref(120)
const hoursRows = ref<HoursRow[]>([])
function windowOf(date: string) {
  const w = windowsOn(hoursRows.value, date)
  return w.length ? { open: Math.min(...w.map((x) => x.open)), close: Math.max(...w.map((x) => x.close)) } : null
}
const draftShift = ref(30)
const origStart = (id: string) => data.value!.jobs.find((x) => x.id === id)!.start
const movedCount = computed(() => Object.keys(draftTimes.value).length)
const draftDirty = ref(false)
const draftLeft = ref<{ job: Job; reasons: string[] }[]>([])
const savingDraft = ref(false)
const routeChoice = reactive<Record<string, string>>({})
const draftSource = computed(() => (data.value?.jobs ?? []).filter((j) => !j.instructorId && !isOpen(j)))
const avgTravelRate = computed(() => {
  const r = (data.value?.workers ?? []).map((w) => w.travelRateCents ?? w.rateCents)
  return r.length ? Math.round(r.reduce((a, b) => a + b, 0) / r.length) : 1500
})
const draftTotals = computed(() => {
  let wait = 0, wage = 0, revenue = 0
  for (const p of draftPlans.value) { wait += p.stats.paidGapMinutes; wage += p.stats.wageCents; revenue += p.stats.revenueCents }
  return { wait, waitCents: Math.round((wait * avgTravelRate.value) / 60), margin: revenue - Math.round(wage * (1 + employerTaxPct.value / 100)) }
})
const draftWorkers = computed<Worker[]>(() => {
  const max = Math.max(0, ...Object.values(draftMap.value))
  const rates = (data.value?.workers ?? []).map((w) => w.rateCents)
  const rate = rates.length ? Math.round(rates.reduce((a, b) => a + b, 0) / rates.length) : 2000
  return Array.from({ length: max }, (_, i) => ({ id: `route-${i + 1}`, name: `Schedule ${i + 1}`, rateCents: rate, travelRateCents: avgTravelRate.value, mileCents: 0, maxDaily: 12 }))
})
const draftPlans = computed<DayPlan[]>(() => {
  if (!data.value) return []
  const jobs = draftSource.value.filter((j) => draftMap.value[j.id]).map((j) => (draftTimes.value[j.id] ? { ...j, ...draftTimes.value[j.id] } : j))
  return buildDayPlans(jobs, draftWorkers.value, data.value.zones, (j) => `route-${draftMap.value[j.id]}`, cfg)
})
const draftSchedules = computed(() => {
  const by = new Map<number, DayPlan[]>()
  for (const p of draftPlans.value) { const n = Number(p.workerId.slice(6)); (by.get(n) ?? by.set(n, []).get(n)!).push(p) }
  return [...by.entries()].sort((a, b) => a[0] - b[0]).map(([no, plans]) => {
    plans.sort((a, b) => a.date.localeCompare(b.date))
    const zc = new Map<string, number>()
    let lessons = 0, wait = 0, startSum = 0, revenue = 0, wage = 0
    for (const p of plans) { revenue += p.stats.revenueCents; wage += p.stats.wageCents; wait += p.stats.paidGapMinutes; lessons += p.jobs.length; startSum += etDayMinutes(p.jobs[0].start).minutes; for (const j of p.jobs) zc.set(j.zoneId, (zc.get(j.zoneId) ?? 0) + 1) }
    const zs = [...zc.entries()].sort((a, b) => b[1] - a[1]).map((e) => zoneLabel(data.value!, e[0]))
    const avg = Math.round(startSum / plans.length)
    const h = Math.floor(avg / 60), m = avg % 60
    return { no, plans, days: plans.length, lessons, wait, margin: revenue - Math.round(wage * (1 + employerTaxPct.value / 100)), marginPct: revenue ? Math.round(((revenue - Math.round(wage * (1 + employerTaxPct.value / 100))) / revenue) * 100) : 0, areas: zs.length > 3 ? `${zs.slice(0, 3).join(', ')} +${zs.length - 3} more` : zs.join(', '), avgStartText: `${((h + 11) % 12) + 1}:${String(m).padStart(2, '0')} ${h >= 12 ? 'PM' : 'AM'} start` }
  })
})
const thinSchedules = computed(() => draftSchedules.value.filter((x) => x.lessons / x.days < 2).length)
type DraftSchedule = (typeof draftSchedules.value)[number]
/** Every instructor gets a day off: at most this many different working days in a Monday-Sunday week (matches the database rule) */
const MAX_WORK_DAYS = 6
const weekStartOf = (d: string) => {
  const [y, m, dd] = d.split('-').map(Number)
  const t = Date.UTC(y, m - 1, dd)
  return new Date(t - ((new Date(t).getUTCDay() + 6) % 7) * 86400000).toISOString().slice(0, 10)
}
/** The other days that week this instructor already works (booked, planned in this run, or earlier days of the schedule being checked) */
function otherWorkDays(workerId: string, date: string, extraJobs: Job[], extraDates: string[]): number {
  const wk = weekStartOf(date)
  const days = new Set<string>()
  for (const j of [...(data.value?.jobs ?? []).filter((x) => x.instructorId === workerId), ...extraJobs]) if (j.date !== date && weekStartOf(j.date) === wk) days.add(j.date)
  for (const d of extraDates) if (d !== date && weekStartOf(d) === wk) days.add(d)
  return days.size
}
const DAY_OFF_TEXT = 'would be their 7th working day that week (everyone needs a day off)'
/** For one instructor: the days of this schedule they could not take on top of what they already have */
function scheduleProblemsFor(sc: DraftSchedule, workerId: string): string[] {
  const w = data.value?.workers.find((x) => x.id === workerId)
  if (!w || !data.value) return ['unknown instructor']
  const out: string[] = []
  const taken: string[] = []
  for (const p of sc.plans) {
    if (otherWorkDays(w.id, p.date, [], taken) >= MAX_WORK_DAYS) { out.push(`${dayText(p.date)}: ${DAY_OFF_TEXT}`); continue }
    const list: Job[] = data.value.jobs.filter((j) => j.instructorId === w.id && j.date === p.date)
    let ok = true
    for (const j of [...p.jobs].sort((a, b) => a.start - b.start)) {
      const c = canAdd(list, j, w, data.value.zones, cfg)
      if (!c.ok) { out.push(`${dayText(p.date)}: ${c.reason ?? 'does not fit'}`); ok = false; break }
      list.push(j)
    }
    if (ok) taken.push(p.date)
  }
  return out
}
function scheduleOptions(sc: DraftSchedule) {
  return (data.value?.workers ?? []).map((w) => ({ id: w.id, name: w.name, fits: sc.days - scheduleProblemsFor(sc, w.id).length }))
}
const scheduleProblems = (sc: DraftSchedule, who: string) => scheduleProblemsFor(sc, who)
async function runAssign(sc: DraftSchedule, who: string) {
  let done = 0, lessons = 0
  const failed: string[] = []
  for (const p of sc.plans) {
    const { data: n, error: err } = await supabase.rpc('assign_route_day', { p_date: p.date, p_route: sc.no, p_instructor: who })
    if (err) failed.push(`${dayText(p.date)}: ${err.message}`); else { done++; lessons += Number(n) || 0 }
  }
  return { done, lessons, failed }
}
async function assignSchedule(sc: DraftSchedule) {
  const key = `sch-${sc.no}`
  const who = routeChoice[key]
  if (!who) return
  error.value = ''; notice.value = ''; busy.value = key
  try {
    const { done, lessons, failed } = await runAssign(sc, who)
    notice.value = `Schedule ${sc.no}: ${done} of ${sc.days} days assigned to ${nameOf(who)} (${lessons} lesson${lessons === 1 ? '' : 's'}). Parents now see their instructor.`
    if (failed.length) error.value = `${failed.length} day${failed.length === 1 ? '' : 's'} could not be assigned and stay unassigned: ${failed.join('; ')}`
    delete routeChoice[key]
    await load(false)
  } catch (e: any) { error.value = e?.message ?? 'Could not assign this schedule' } finally { busy.value = '' }
}
/** For every schedule, choose the instructor who can take the most days (then the lowest pay), never double-booking one person on the same day. */
function autoPick() {
  if (!data.value) return
  error.value = ''; notice.value = ''
  const planned = new Map<string, Job[]>()
  let picked = 0
  const none: number[] = []
  for (const sc of [...draftSchedules.value].sort((a, b) => b.lessons - a.lessons || a.no - b.no)) {
    let best: { id: string; fits: number; rate: number; add: Job[] } | null = null
    for (const w of data.value.workers) {
      let fits = 0
      const add: Job[] = []
      const ownDates: string[] = []
      for (const p of sc.plans) {
        if (otherWorkDays(w.id, p.date, planned.get(w.id) ?? [], ownDates) >= MAX_WORK_DAYS) continue
        const list: Job[] = [...data.value.jobs.filter((j) => j.instructorId === w.id && j.date === p.date), ...(planned.get(w.id) ?? []).filter((j) => j.date === p.date)]
        const mine: Job[] = []
        let ok = true
        for (const j of [...p.jobs].sort((a, b) => a.start - b.start)) {
          if (!canAdd(list, j, w, data.value.zones, cfg).ok) { ok = false; break }
          list.push(j); mine.push(j)
        }
        if (ok) { fits++; add.push(...mine); ownDates.push(p.date) }
      }
      if (fits && (!best || fits > best.fits || (fits === best.fits && w.rateCents < best.rate))) best = { id: w.id, fits, rate: w.rateCents, add }
    }
    if (best) { routeChoice[`sch-${sc.no}`] = best.id; planned.set(best.id, [...(planned.get(best.id) ?? []), ...best.add]); picked++ } else none.push(sc.no)
  }
  notice.value = `Picked an instructor for ${picked} schedule${picked === 1 ? '' : 's'}. Check the choices, change any you like, then press “Assign all picked schedules”.${none.length ? ` No instructor can take Schedule ${none.join(', ')}: check their availability.` : ''}`
}
async function assignAllPicked() {
  const list = draftSchedules.value.filter((sc) => routeChoice[`sch-${sc.no}`])
  if (!list.length) return
  if (!window.confirm(`Assign ${list.length} schedule${list.length === 1 ? '' : 's'} to the chosen instructors? Parents will see their instructor.`)) return
  error.value = ''; notice.value = ''; busy.value = 'sch-all'
  let days = 0, lessons = 0
  const failed: string[] = []
  try {
    for (const sc of list) {
      const who = routeChoice[`sch-${sc.no}`]
      const r = await runAssign(sc, who)
      days += r.done; lessons += r.lessons
      failed.push(...r.failed.map((f) => `Schedule ${sc.no}, ${f}`))
      delete routeChoice[`sch-${sc.no}`]
    }
    notice.value = `Assigned ${lessons} lesson${lessons === 1 ? '' : 's'} across ${days} schedule-day${days === 1 ? '' : 's'}.`
    if (failed.length) error.value = `${failed.length} day${failed.length === 1 ? '' : 's'} could not be assigned and stay unassigned: ${failed.join('; ')}`
    await load(false)
  } catch (e: any) { error.value = e?.message ?? 'Could not assign the schedules' } finally { busy.value = '' }
}
const pickedCount = computed(() => draftSchedules.value.filter((sc) => routeChoice[`sch-${sc.no}`]).length)
const pickedDay = reactive<Record<number, string>>({})
/** Month grid (Mon-Sun weeks) covering the planned dates, with this schedule's day on each date it works */
function calendarWeeks(sc: DraftSchedule) {
  const toUtc = (d: string) => { const [y, m, dd] = d.split('-').map(Number); return Date.UTC(y, m - 1, dd) }
  const DAY = 86400000
  const first = toUtc(sc.plans[0].date), last = toUtc(sc.plans[sc.plans.length - 1].date)
  const lo = Math.min(first, toUtc(from.value)), hi = Math.max(last, toUtc(to.value))
  const monday = (t: number) => t - ((new Date(t).getUTCDay() + 6) % 7) * DAY
  const byDate = new Map(sc.plans.map((p) => [p.date, p]))
  const weeks: { date: string; label: string; inRange: boolean; plan?: DayPlan; span: string }[][] = []
  for (let w = monday(lo); w <= hi; w += 7 * DAY) {
    const row = []
    for (let i = 0; i < 7; i++) {
      const t = w + i * DAY, dt = new Date(t), date = dt.toISOString().slice(0, 10)
      const plan = byDate.get(date)
      const label = dt.getUTCDate() === 1 || (w === monday(lo) && i === 0) ? dt.toLocaleDateString('en-US', { month: 'short', day: 'numeric', timeZone: 'UTC' }) : String(dt.getUTCDate())
      const span = plan ? `${fmtTime(iso(plan.jobs[0].start)).replace(' ', '')}-${fmtTime(iso(plan.jobs[plan.jobs.length - 1].end)).replace(' ', '')}` : ''
      row.push({ date, label, inRange: t >= toUtc(from.value) && t <= toUtc(to.value), plan, span })
    }
    weeks.push(row)
  }
  return weeks
}
const longestWait = computed(() => Math.round(Math.max(0, ...draftPlans.value.flatMap((p) => p.legs.map((l) => l.gapMinutes)))))
const draftRouteCount = computed(() => {
  const per = new Map<string, number>()
  for (const p of draftPlans.value) per.set(p.date, (per.get(p.date) ?? 0) + 1)
  return Math.max(0, ...per.values())
})
const routeNumbers = computed(() => Array.from({ length: Math.max(1, ...Object.values(draftMap.value)) }, (_, i) => i + 1))
function moveToRoute(jobId: string, n: number) {
  if (!n || draftMap.value[jobId] === n) return
  draftMap.value = { ...draftMap.value, [jobId]: n }; draftDirty.value = true
  const t = { ...draftTimes.value }; delete t[jobId]; draftTimes.value = t
  for (const k of Object.keys(routeChoice)) delete routeChoice[k]
}
function loadSavedDraft() {
  const m: Record<string, number> = {}
  for (const j of data.value?.jobs ?? []) if (!j.instructorId && j.routeNo) m[j.id] = j.routeNo
  draftMap.value = m; draftTimes.value = {}; draftDirty.value = false; draftLeft.value = []
}
function buildDraft() {
  if (!data.value) return
  error.value = ''; notice.value = ''
  const rules = workRules('adult', data.value.breakRule)
  const res = draftStyle.value === 'stack'
    ? stackDays(draftSource.value, data.value.zones, cfg, { windowOf, rules, maxGapMinutes: draftGap.value, sameArea: sameArea.value })
    : draftRoutes(draftSource.value, data.value.zones, cfg, { rules, maxGapMinutes: draftGap.value, shiftMinutes: draftShift.value, travelRateCents: avgTravelRate.value, sameArea: sameArea.value })
  // Drop or merge days shorter than the minimum, then link each day's routes into month-long schedules
  const min = enforceMinimumDay(draftSource.value, res.routeOf, res.times, data.value.zones, cfg, { minMinutes: minDayMinutes.value, windowOf, rules, sameArea: sameArea.value })
  const timed = draftSource.value.map((j) => (min.times[j.id] ? { ...j, ...min.times[j.id] } : j))
  draftMap.value = linkSchedules(timed, min.routeOf).scheduleOf; draftTimes.value = min.times; draftLeft.value = [...res.leftOver, ...min.leftOver]; draftDirty.value = true
  for (const k of Object.keys(routeChoice)) delete routeChoice[k]
}
async function saveDraft() {
  if (movedCount.value && !window.confirm(`This changes the time of ${movedCount.value} lesson${movedCount.value === 1 ? '' : 's'} that parents requested. Parents will see the new time. Save these schedules?`)) return
  error.value = ''; notice.value = ''; savingDraft.value = true
  try {
    const routes = Object.entries(draftMap.value).map(([id, route_no]) => ({ id, route_no, ...(draftTimes.value[id] ? { start: iso(draftTimes.value[id].start) } : {}) }))
    const { error: err } = await supabase.rpc('save_draft_routes', { p_from: from.value, p_to: to.value, p_routes: routes })
    if (err) throw err
    draftDirty.value = false
    notice.value = `Saved ${routes.length} lesson${routes.length === 1 ? '' : 's'} into schedules. Now choose an instructor for each schedule.`
    await load(false)
  } catch (e: any) { error.value = e?.message ?? 'Could not save routes' } finally { savingDraft.value = false }
}
function selectAll(v: boolean) { for (const p of proposals.value) picked[p.job.id] = v }

async function assignOne(j: PlanJob, workerId: string) {
  error.value = ''; notice.value = ''; busy.value = j.id
  try {
    const placed = bestPlacement(byWorker(data.value!.jobs, new Set([j.id]))[workerId]?.filter((x) => x.date === j.date) ?? [], j, data.value!.workers.find((w) => w.id === workerId)!, data.value!.zones, cfg)
    await setInstructor(j, workerId, placed?.start ?? j.start, placed?.end ?? j.end)
    notice.value = `Assigned to ${nameOf(workerId)}${isOpen(j) && placed ? ` at ${fmtTime(iso(placed.start))}` : ''}.`
    delete choice[j.id]
    await load(false)
  } catch (e: any) { error.value = e?.message ?? 'Could not assign' } finally { busy.value = '' }
}

async function unassignOne(j: PlanJob) {
  error.value = ''; notice.value = ''; busy.value = j.id
  const { error: err } = await supabase.from('bookings').update({ instructor_id: null, status: 'pending' }).eq('id', j.id)
  busy.value = ''
  if (err) { error.value = err.message; return }
  await load(false)
}

/** The database checks the availability rule and (for a client window) that the time is inside it, then assigns. */
async function setInstructor(j: PlanJob, workerId: string, start?: number, end?: number) {
  const args: Record<string, unknown> = { p_booking: j.id, p_instructor: workerId }
  if (isOpen(j)) { args.p_start = iso(start ?? j.start); args.p_end = iso(end ?? j.end) }
  const { error: err } = await supabase.rpc('place_booking', args)
  if (err) throw new Error(`${nameOf(workerId)}: ${err.message}`)
}

async function applySelected() {
  error.value = ''; notice.value = ''; applying.value = true
  let ok = 0
  const failed: string[] = []
  // Moves first would free time for later ones, so apply in time order and report any that the database refuses
  for (const p of proposals.value.filter((x) => picked[x.job.id])) {
    try { await setInstructor(p.job, p.workerId, p.start, p.end); ok++ } catch (e: any) { failed.push(`${p.job.swimmer} (${fmtDateTime(iso(p.start))}): ${e?.message ?? 'failed'}`) }
  }
  applying.value = false
  notice.value = ok ? `Assigned ${ok} lesson${ok === 1 ? '' : 's'}.` : ''
  if (failed.length) error.value = `${failed.length} could not be applied: ${failed.join(' · ')}`
  suggested.value = false; proposals.value = []
  await load(false)
}

const slotGroups = computed(() => {
  if (!data.value) return []
  const d = data.value
  const [oh, om] = slotCfg.open.split(':').map(Number)
  const [ch, cm] = slotCfg.close.split(':').map(Number)
  const groups = new Map<string, Job[]>()
  for (const j of d.jobs) if (j.instructorId) (groups.get(`${j.instructorId}|${j.date}`) ?? groups.set(`${j.instructorId}|${j.date}`, []).get(`${j.instructorId}|${j.date}`)!).push(j)
  const slots = findOpenSlots(groups, d.workers, [...d.zones.keys()].filter((id) => d.zoneActive[id] !== false), d.zones, cfg, {
    lessonMinutes: slotCfg.lessonMinutes, dayStartMin: oh * 60 + om, dayEndMin: ch * 60 + cm, maxExtraDrive: slotCfg.maxExtraDrive, toEpoch: (date, mins) => minutesToMs(date, mins),
  })
  const nowMs = Date.now()
  const merged = new Map<string, { key: string; date: string; workerName: string; start: number; end: number; free: number; zones: { zoneId: string; extra: number }[] }>()
  for (const s of slots) {
    if (s.windowEnd <= nowMs) continue
    const key = `${s.workerId}|${s.date}|${s.windowStart}|${s.windowEnd}`
    const g = merged.get(key) ?? merged.set(key, { key, date: s.date, workerName: s.workerName, start: Math.max(s.windowStart, nowMs), end: s.windowEnd, free: s.freeMinutes, zones: [] }).get(key)!
    g.zones.push({ zoneId: s.zoneId, extra: s.extraDriveMinutes })
  }
  return [...merged.values()].map((g) => ({ ...g, zones: g.zones.sort((a, b) => a.extra - b.extra).slice(0, 4) })).slice(0, SLOT_LIMIT)
})

async function applyGoogle() {
  cfg.legs = undefined; mapsOk.value = false
  if (!useGoogle.value || !data.value) { mapsStatus.value = useGoogle.value ? '' : 'Using estimated drive times.'; return }
  mapsStatus.value = 'Getting drive times from Google Maps…'
  const r = await loadGoogleLegs(data.value.jobs)
  if (r.error) { mapsStatus.value = /not set up/i.test(r.error) ? 'Using estimated drive times. Add your Google Maps key to use real ones (see the README).' : `Google Maps unavailable (${r.error}). Using estimated drive times.`; return }
  cfg.legs = r.legs; mapsOk.value = r.used > 0
  mapsStatus.value = r.used > 0
    ? `Using Google Maps driving times for ${r.used} address pairs.${r.skippedDays ? ` ${r.skippedDays} day(s) had too many stops and use estimates.` : ''}`
    : 'Using estimated drive times (no same-day address pairs to look up).'
}

let jumped = false
async function load(showSpinner = true) {
  if (from.value > to.value) { error.value = 'The start date must be before the end date.'; return }
  if (showSpinner) loading.value = true
  error.value = showSpinner ? '' : error.value
  try {
    data.value = await loadPlanData(from.value, to.value)
    const oh = await supabase.from('operating_hours').select('start_date, end_date, weekday, open_time, close_time')
    hoursRows.value = (oh.data ?? []) as HoursRow[]
    const ps = await supabase.from('payroll_settings').select('settings').eq('id', true).maybeSingle()
    const emp = (ps.data?.settings as any)?.employee
    if (emp) employerTaxPct.value = (Number(emp.employer_fica_pct ?? 7.65) || 0) + (Number(emp.employer_unemployment_pct ?? 0) || 0)
    cfg.changeoverMinutes = data.value.bufferMinutes
    cfg.startGridMinutes = data.value.startGridMinutes
    suggested.value = false; proposals.value = []
    loadSavedDraft()
    if (!jumped && !qFrom && !data.value.jobs.some((j) => !j.instructorId)) {
      jumped = true
      const { data: nx } = await supabase.from('bookings').select('scheduled_start').is('instructor_id', null).in('status', ['pending', 'confirmed']).gte('scheduled_start', new Date().toISOString()).order('scheduled_start').limit(1)
      if (nx?.length) { from.value = dateET(nx[0].scheduled_start); to.value = addDays(from.value, 27); return load(showSpinner) }
    }
    await applyGoogle()
  } catch (e: any) { error.value = e?.message ?? 'Could not load lessons' } finally { loading.value = false }
}

onMounted(() => { load() })
</script>
