import { handleCors } from '../_shared/cors.ts';
import { getSupabaseClient } from '../_shared/supabase.ts';
import { getAuthContext, requireRole } from '../_shared/auth.ts';
import { successResponse, errorResponse } from '../_shared/response.ts';

Deno.serve(async (req) => {
  const cors = handleCors(req);
  if (cors) return cors;

  try {
    const auth = await getAuthContext(req);
    requireRole(auth, ['owner']);
    
    const supabase = getSupabaseClient(req);
    const url = new URL(req.url);
    const startDate = url.searchParams.get('start') ?? new Date(Date.now() - 30 * 24 * 60 * 60 * 1000).toISOString().split('T')[0];
    const endDate = url.searchParams.get('end') ?? new Date().toISOString().split('T')[0];
    
    // Get completed lessons with pay details
    const { data: logs, error } = await supabase
      .from('lesson_logs')
      .select(`
        id,
        status,
        started_at,
        instructor_pay_cents,
        mileage_miles,
        mileage_pay_cents,
        instructor_profiles:instructor_id (id, full_name, hourly_rate_cents, mileage_rate_cents_per_mile),
        bookings:booking_id (id, client_id, scheduled_start, package_id, client_credits:credit_id (packages:package_id (price_cents)))
      `)
      .in('status', ['completed', 'weather_hold', 'no_show'])
      .gte('started_at', `${startDate}T00:00:00`)
      .lte('started_at', `${endDate}T23:59:59`)
      .order('started_at');
    
    if (error) throw error;
    
    // Aggregate by instructor
    const instructorSummary = new Map<string, {
      instructorId: string;
      instructorName: string;
      lessonsCompleted: number;
      weatherHolds: number;
      noShows: number;
      totalInstructorPay: number;
      totalMileagePay: number;
      totalMileageMiles: number;
      grossRevenue: number;
    }>();
    
    for (const log of logs ?? []) {
      const inst = log.instructor_profiles;
      if (!inst) continue;
      
      const key = inst.id;
      const summary = instructorSummary.get(key) ?? {
        instructorId: inst.id,
        instructorName: inst.full_name,
        lessonsCompleted: 0,
        weatherHolds: 0,
        noShows: 0,
        totalInstructorPay: 0,
        totalMileagePay: 0,
        totalMileageMiles: 0,
        grossRevenue: 0,
      };
      
      if (log.status === 'completed') {
        summary.lessonsCompleted++;
        summary.totalInstructorPay += log.instructor_pay_cents ?? 0;
        summary.totalMileagePay += log.mileage_pay_cents ?? 0;
        summary.totalMileageMiles += Number(log.mileage_miles ?? 0);
        summary.grossRevenue += log.bookings?.client_credits?.packages?.price_cents ?? 0;
      } else if (log.status === 'weather_hold') {
        summary.weatherHolds++;
      } else if (log.status === 'no_show') {
        summary.noShows++;
      }
      
      instructorSummary.set(key, summary);
    }
    
    // Overall totals
    const totals = Array.from(instructorSummary.values()).reduce((acc, s) => ({
      totalLessons: acc.totalLessons + s.lessonsCompleted,
      totalWeatherHolds: acc.totalWeatherHolds + s.weatherHolds,
      totalNoShows: acc.totalNoShows + s.noShows,
      totalInstructorPay: acc.totalInstructorPay + s.totalInstructorPay,
      totalMileagePay: acc.totalMileagePay + s.totalMileagePay,
      totalMileageMiles: acc.totalMileageMiles + s.totalMileageMiles,
      grossRevenue: acc.grossRevenue + s.grossRevenue,
      netMargin: 0,
    }), {
      totalLessons: 0,
      totalWeatherHolds: 0,
      totalNoShows: 0,
      totalInstructorPay: 0,
      totalMileagePay: 0,
      totalMileageMiles: 0,
      grossRevenue: 0,
      netMargin: 0,
    });
    
    totals.netMargin = totals.grossRevenue - totals.totalInstructorPay - totals.totalMileagePay;
    
    return successResponse({
      period: { start: startDate, end: endDate },
      instructors: Array.from(instructorSummary.values()),
      totals,
    });
  } catch (err) {
    return errorResponse(err.message, 500);
  }
});
