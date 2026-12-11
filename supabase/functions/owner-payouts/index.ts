import { handleCors } from '../_shared/cors.ts';
import { getSupabaseClient } from '../_shared/supabase.ts';
import { getAuthContext, requireRole } from '../_shared/auth.ts';
import { successResponse, errorFrom } from '../_shared/response.ts';

interface Summary {
  instructorId: string;
  instructorName: string;
  lessonsCompleted: number;
  weatherHolds: number;
  noShows: number;
  totalInstructorPay: number;
  totalMileagePay: number;
  totalMileageMiles: number;
  grossRevenue: number;
  cardFees: number;
}

// Stripe's standard card fee, paid by the business (override with function secrets)
const FEE_PCT = Number(Deno.env.get('STRIPE_FEE_PCT') ?? '2.9');
const FEE_FIXED = Number(Deno.env.get('STRIPE_FEE_FIXED_CENTS') ?? '30');

Deno.serve(async (req) => {
  const cors = handleCors(req);
  if (cors) return cors;

  try {
    requireRole(await getAuthContext(req), ['owner']);
    const supabase = getSupabaseClient(req);

    const url = new URL(req.url);
    const fmt = (d: Date) => d.toLocaleDateString('en-CA', { timeZone: 'America/New_York' });
    const startDate = url.searchParams.get('start') ?? fmt(new Date(Date.now() - 30 * 24 * 3600 * 1000));
    const endDate = url.searchParams.get('end') ?? fmt(new Date());

    // Period bounds: start of the first day (EST) to end of the last day (EDT) so no lesson is missed.
    const { data: logs, error } = await supabase
      .from('lesson_logs')
      .select(`
        id, instructor_id, status, started_at,
        instructor_pay_cents, mileage_miles, mileage_pay_cents,
        bookings:booking_id (
          client_credits:credit_id ( stripe_payment_intent_id, packages:package_id ( price_cents, lesson_count ) )
        )
      `)
      .in('status', ['completed', 'weather_hold', 'no_show'])
      .gte('started_at', `${startDate}T00:00:00-05:00`)
      .lte('started_at', `${endDate}T23:59:59-04:00`)
      .order('started_at');
    if (error) throw error;

    // Instructor names live on profiles (not instructor_profiles)
    const ids = [...new Set((logs ?? []).map((l) => l.instructor_id))];
    const names = new Map<string, string>();
    if (ids.length) {
      const { data: people, error: pErr } = await supabase.from('profiles').select('id, full_name').in('id', ids);
      if (pErr) throw pErr;
      for (const p of people ?? []) names.set(p.id, p.full_name ?? 'Unnamed instructor');
    }

    const byInstructor = new Map<string, Summary>();
    for (const log of logs ?? []) {
      const summary = byInstructor.get(log.instructor_id) ?? {
        instructorId: log.instructor_id,
        instructorName: names.get(log.instructor_id) ?? 'Unknown',
        lessonsCompleted: 0, weatherHolds: 0, noShows: 0,
        totalInstructorPay: 0, totalMileagePay: 0, totalMileageMiles: 0, grossRevenue: 0, cardFees: 0,
      };

      if (log.status === 'completed') {
        summary.lessonsCompleted++;
        summary.totalInstructorPay += log.instructor_pay_cents ?? 0;
        summary.totalMileagePay += log.mileage_pay_cents ?? 0;
        summary.totalMileageMiles += Number(log.mileage_miles ?? 0);

        // Revenue per lesson = package price / lessons in the package (not the whole package price)
        // deno-lint-ignore no-explicit-any
        const pkg = (log as any).bookings?.client_credits?.packages;
        if (pkg?.lesson_count > 0) {
          summary.grossRevenue += Math.round(pkg.price_cents / pkg.lesson_count);
          // Stripe fee only applies to credits paid by card; spread over the lessons in the package
          // deno-lint-ignore no-explicit-any
          if ((log as any).bookings?.client_credits?.stripe_payment_intent_id) {
            const fee = pkg.price_cents * FEE_PCT / 100 + FEE_FIXED;
            summary.cardFees += Math.round(fee / pkg.lesson_count);
          }
        }
      } else if (log.status === 'weather_hold') {
        summary.weatherHolds++;
      } else if (log.status === 'no_show') {
        summary.noShows++;
      }
      byInstructor.set(log.instructor_id, summary);
    }

    const instructors = [...byInstructor.values()];
    const totals = instructors.reduce(
      (acc, s) => ({
        totalLessons: acc.totalLessons + s.lessonsCompleted,
        totalWeatherHolds: acc.totalWeatherHolds + s.weatherHolds,
        totalNoShows: acc.totalNoShows + s.noShows,
        totalInstructorPay: acc.totalInstructorPay + s.totalInstructorPay,
        totalMileagePay: acc.totalMileagePay + s.totalMileagePay,
        totalMileageMiles: acc.totalMileageMiles + s.totalMileageMiles,
        grossRevenue: acc.grossRevenue + s.grossRevenue,
        cardFees: acc.cardFees + s.cardFees,
        netMargin: 0,
      }),
      {
        totalLessons: 0, totalWeatherHolds: 0, totalNoShows: 0, totalInstructorPay: 0,
        totalMileagePay: 0, totalMileageMiles: 0, grossRevenue: 0, cardFees: 0, netMargin: 0,
      }
    );
    totals.netMargin = totals.grossRevenue - totals.cardFees - totals.totalInstructorPay - totals.totalMileagePay;

    return successResponse({ period: { start: startDate, end: endDate }, instructors, totals });
  } catch (err) {
    return errorFrom(err);
  }
});
