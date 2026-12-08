// =============================================================================
// SPRINT 1: Shared TypeScript Types
// =============================================================================

export type UserRole = 'client' | 'instructor' | 'owner';
export type BookingStatus = 'pending' | 'confirmed' | 'completed' | 'cancelled' | 'weather_hold' | 'no_show';
export type LessonPackage = 'starter_4' | 'standard_8' | 'premium_12' | 'custom';
export type ZoneId = 'pembroke_pines' | 'miramar' | 'pompano_beach' | 'boca_raton' | 'fort_lauderdale' | 'hollywood' | 'davie' | 'weston';
export type SkillLevel = 'water_acclimation' | 'beginner' | 'intermediate' | 'advanced' | 'stroke_refinement';
export type CredentialType = 'cpr' | 'first_aid' | 'aed' | 'wsi' | 'lifeguard';

export interface Profile {
  id: string;
  role: UserRole;
  full_name: string | null;
  phone: string | null;
  email: string | null;
  avatar_url: string | null;
  timezone: string;
  created_at: string;
  updated_at: string;
}

export interface SiteConfig {
  theme: ThemeConfig;
  packages: PackageConfig[];
  policies: PolicyConfig;
  branding: BrandingConfig;
  layout: LayoutConfig;
}

export interface ThemeConfig {
  primary: string;
  accent: string;
  surface: string;
  text: string;
  font_heading: string;
  font_body: string;
}

export interface PackageConfig {
  id: LessonPackage;
  name: string;
  lessons: number;
  price_cents: number;
  description: string;
  features: string[];
}

export interface PolicyConfig {
  reschedule_cutoff_hours: number;
  weather_override: boolean;
  late_cancel_fee_cents: number;
  weather_policy: string;
}

export interface BrandingConfig {
  brand_name: string;
  tagline: string;
  hero_copy: string;
  contact_email: string;
  contact_phone: string;
  service_area: string;
}

export interface LayoutConfig {
  sections: string[];
  visibility: Record<string, boolean>;
}

export interface SiteMedia {
  id: string;
  slot: string;
  storage_path: string;
  alt_text: string | null;
  display_order: number;
  is_active: boolean;
  uploaded_by: string | null;
  created_at: string;
  updated_at: string;
}

export interface Zone {
  id: ZoneId;
  name: string;
  display_name: string;
  city: string;
  state: string;
  zip_codes: string[];
  lat: number | null;
  lng: number | null;
  is_active: boolean;
  drive_time_minutes_to: Record<ZoneId, number>;
  created_at: string;
  updated_at: string;
}

export interface Package {
  id: LessonPackage;
  name: string;
  lesson_count: number;
  price_cents: number;
  stripe_price_id: string | null;
  description: string | null;
  features: string[];
  is_active: boolean;
  display_order: number;
  created_at: string;
  updated_at: string;
}

export interface ClientCredit {
  id: string;
  client_id: string;
  package_id: LessonPackage;
  total_lessons: number;
  remaining_lessons: number;
  stripe_checkout_session_id: string | null;
  stripe_payment_intent_id: string | null;
  purchased_at: string;
  expires_at: string | null;
  is_active: boolean;
  metadata: Record<string, unknown>;
}

export interface InstructorProfile {
  id: string;
  bio: string | null;
  specialties: string[];
  service_zones: ZoneId[];
  max_daily_lessons: number;
  buffer_minutes: number;
  hourly_rate_cents: number;
  mileage_rate_cents_per_mile: number;
  is_active: boolean;
  hire_date: string;
  created_at: string;
  updated_at: string;
}

export interface InstructorCredential {
  id: string;
  instructor_id: string;
  type: CredentialType;
  issuer: string;
  certificate_number: string | null;
  issue_date: string;
  expiry_date: string;
  document_storage_path: string | null;
  verified_by: string | null;
  verified_at: string | null;
  created_at: string;
  updated_at: string;
}

export interface Swimmer {
  id: string;
  client_id: string;
  nickname: string;
  age_group: string;
  date_of_birth: string | null;
  skill_level: SkillLevel;
  comfort_notes: string | null;
  medical_notes: string | null;
  is_active: boolean;
  created_at: string;
  updated_at: string;
}

export interface ClientAddress {
  id: string;
  client_id: string;
  swimmer_id: string | null;
  label: string;
  address_line1: string;
  address_line2: string | null;
  city: string;
  state: string;
  zip_code: string;
  zone_id: ZoneId;
  lat: number | null;
  lng: number | null;
  gate_code: string | null;
  parking_notes: string | null;
  pool_type: string;
  is_primary: boolean;
  is_active: boolean;
  created_at: string;
  updated_at: string;
}

export interface Booking {
  id: string;
  client_id: string;
  swimmer_id: string;
  instructor_id: string | null;
  address_id: string;
  package_id: LessonPackage;
  credit_id: string;
  zone_id: ZoneId;
  status: BookingStatus;
  scheduled_start: string;
  scheduled_end: string;
  actual_start: string | null;
  actual_end: string | null;
  reschedule_count: number;
  last_rescheduled_at: string | null;
  cancellation_reason: string | null;
  cancelled_by: string | null;
  cancelled_at: string | null;
  weather_hold_reason: string | null;
  notes: string | null;
  created_at: string;
  updated_at: string;
}

export interface LessonLog {
  id: string;
  booking_id: string;
  instructor_id: string;
  client_id: string;
  swimmer_id: string;
  status: BookingStatus;
  started_at: string | null;
  ended_at: string | null;
  duration_minutes: number | null;
  skills_covered: string[];
  progress_notes: string | null;
  next_focus: string | null;
  instructor_pay_cents: number | null;
  mileage_miles: number | null;
  mileage_pay_cents: number | null;
  weather_flag: boolean;
  safety_incident: boolean;
  incident_notes: string | null;
  created_at: string;
  updated_at: string;
}

// API Response Types
export interface ClientDashboard {
  credits: Array<{
    id: string;
    packageName: string;
    totalLessons: number;
    remainingLessons: number;
    purchasedAt: string;
    expiresAt: string | null;
  }>;
  upcomingBookings: Array<{
    id: string;
    status: BookingStatus;
    scheduledStart: string;
    scheduledEnd: string;
    swimmer: Pick<Swimmer, 'id' | 'nickname' | 'skill_level'>;
    instructor: Pick<InstructorProfile, 'id' | 'full_name'> | null;
    address: Pick<ClientAddress, 'label' | 'city' | 'gate_code'>;
  }>;
  swimmers: Swimmer[];
  recentLogs: Array<{
    id: string;
    status: BookingStatus;
    date: string;
    durationMinutes: number | null;
    skillsCovered: string[];
    progressNotes: string | null;
    nextFocus: string | null;
  }>;
}

export interface InstructorSchedule {
  date: string;
  instructor: {
    serviceZones: ZoneId[];
    bufferMinutes: number;
    maxDailyLessons: number;
  };
  schedule: Array<{
    id: string;
    status: BookingStatus;
    startTime: string;
    endTime: string;
    notes: string | null;
    swimmer: Pick<Swimmer, 'id' | 'nickname' | 'skill_level' | 'age_group'>;
    address: ClientAddress;
    creditRemaining: number;
  }>;
  alerts: {
    expiringCredentials: Array<{ type: CredentialType; expiryDate: string }>;
    expiredCredentials: Array<{ type: CredentialType; expiryDate: string }>;
  };
}

export interface PayoutSummary {
  period: { start: string; end: string };
  instructors: Array<{
    instructorId: string;
    instructorName: string;
    lessonsCompleted: number;
    weatherHolds: number;
    noShows: number;
    totalInstructorPay: number;
    totalMileagePay: number;
    totalMileageMiles: number;
    grossRevenue: number;
  }>;
  totals: {
    totalLessons: number;
    totalWeatherHolds: number;
    totalNoShows: number;
    totalInstructorPay: number;
    totalMileagePay: number;
    totalMileageMiles: number;
    grossRevenue: number;
    netMargin: number;
  };
}

// CSS Custom Properties for Theme Binding
export const THEME_CSS_VARIABLES = {
  primary: '--color-primary',
  accent: '--color-accent',
  surface: '--color-surface',
  text: '--color-text',
  fontHeading: '--font-heading',
  fontBody: '--font-body',
} as const;

export function applyThemeToDOM(theme: ThemeConfig): void {
  const root = document.documentElement;
  root.style.setProperty('--color-primary', theme.primary);
  root.style.setProperty('--color-accent', theme.accent);
  root.style.setProperty('--color-surface', theme.surface);
  root.style.setProperty('--color-text', theme.text);
  root.style.setProperty('--font-heading', theme.font_heading);
  root.style.setProperty('--font-body', theme.font_body);
}
