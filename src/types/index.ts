// =============================================================================
// SPRINT 1: Shared TypeScript Types
// =============================================================================

export type UserRole = 'client' | 'instructor' | 'owner';
export type BookingStatus = 'pending' | 'confirmed' | 'completed' | 'cancelled' | 'weather_hold' | 'no_show';
export type LessonPackage = string;
/** Zones are owner-managed, so an id is just a short slug such as 'weston' or 'coral_springs'. */
export type ZoneId = string;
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
  /** Owner-editable copy: banner, home/about text, promos, testimonials, FAQ, footer. Missing keys fall back to defaults. */
  content?: Partial<import('../utils/content').ContentConfig>;
}

export interface ThemeConfig {
  primary: string;
  accent: string;
  surface: string;
  text: string;
  font_heading: string;
  font_body: string;
  /** Corner roundness of buttons, inputs and cards */
  radius?: 'none' | 'sm' | 'md' | 'lg' | 'full';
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
  /** Optional extras shown on the Contact page and footer */
  contact_address?: string;
  contact_hours?: string;
  instagram_url?: string;
  facebook_url?: string;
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
  drive_time_minutes_to: Record<string, number>;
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
    swimmer: { nickname: string; skillLevel: SkillLevel };
    instructor: { fullName: string | null } | null;
    address: { label: string; city: string; gateCode: string | null };
  }>;
  swimmers: Array<{
    id: string;
    nickname: string;
    ageGroup: string;
    skillLevel: SkillLevel;
    comfortNotes: string | null;
  }>;
  recentLogs: Array<{
    id: string;
    status: BookingStatus;
    date: string | null;
    durationMinutes: number | null;
    skillsCovered: string[] | null;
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
  } | null;
  schedule: Array<{
    id: string;
    status: BookingStatus;
    startTime: string;
    endTime: string;
    notes: string | null;
    swimmer: { nickname: string; skillLevel: SkillLevel; ageGroup: string };
    address: {
      label: string;
      addressLine1: string;
      addressLine2: string | null;
      city: string;
      zipCode: string;
      gateCode: string | null;
      parkingNotes: string | null;
      poolType: string | null;
    };
    creditRemaining: number | null;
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
    cardFees: number;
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

// Tailwind default color scales (teal for primary, orange for accent)
const PRIMARY_SCALE = {
  50: '240 253 250', 100: '204 247 244', 200: '153 239 233', 300: '94 228 218',
  400: '45 207 194', 500: '20 184 166', 600: '13 148 136', 700: '15 118 110',
  800: '17 94 89', 900: '19 78 74', 950: '4 47 46',
};
const ACCENT_SCALE = {
  50: '255 247 237', 100: '255 237 213', 200: '254 215 170', 300: '253 186 116',
  400: '251 146 60', 500: '249 115 22', 600: '234 88 12', 700: '194 65 12',
  800: '159 52 16', 900: '133 43 15', 950: '70 21 7',
};

function hexToRgb(hex: string): { r: number; g: number; b: number } | null {
  const result = /^#?([a-f\d]{2})([a-f\d]{2})([a-f\d]{2})$/i.exec(hex);
  return result ? {
    r: parseInt(result[1], 16),
    g: parseInt(result[2], 16),
    b: parseInt(result[3], 16),
  } : null;
}

function generateColorScale(base: { r: number; g: number; b: number }, _fallback: Record<string, string>): Record<string, string> {
  // The owner's color is shade 600. Lighter shades mix toward white, darker toward black.
  const mix = (t: number, target: number) =>
    [base.r, base.g, base.b].map((c) => Math.round(c + (target - c) * t)).join(' ');
  return {
    50: mix(0.92, 255), 100: mix(0.84, 255), 200: mix(0.68, 255), 300: mix(0.5, 255),
    400: mix(0.28, 255), 500: mix(0.12, 255),
    600: `${base.r} ${base.g} ${base.b}`,
    700: mix(0.18, 0), 800: mix(0.34, 0), 900: mix(0.48, 0), 950: mix(0.7, 0),
  };
}

export function applyThemeToDOM(theme: ThemeConfig): void {
  const root = document.documentElement;

  // Parse primary and accent hex colors
  const primaryRgb = hexToRgb(theme.primary);
  const accentRgb = hexToRgb(theme.accent);

  // Apply primary color scale
  const primaryScale = primaryRgb ? generateColorScale(primaryRgb, PRIMARY_SCALE) : PRIMARY_SCALE;
  Object.entries(primaryScale).forEach(([shade, rgb]) => {
    root.style.setProperty(`--color-primary-${shade}`, rgb);
  });

  // Apply accent color scale
  const accentScale = accentRgb ? generateColorScale(accentRgb, ACCENT_SCALE) : ACCENT_SCALE;
  Object.entries(accentScale).forEach(([shade, rgb]) => {
    root.style.setProperty(`--color-accent-${shade}`, rgb);
  });

  // Surface and text as single RGB values
  const surfaceRgb = hexToRgb(theme.surface);
  const textRgb = hexToRgb(theme.text);
  if (surfaceRgb) root.style.setProperty('--color-surface', `${surfaceRgb.r} ${surfaceRgb.g} ${surfaceRgb.b}`);
  if (textRgb) root.style.setProperty('--color-text', `${textRgb.r} ${textRgb.g} ${textRgb.b}`);

  root.style.setProperty('--font-heading', theme.font_heading);
  root.style.setProperty('--font-body', theme.font_body);
  root.style.setProperty('--radius', RADIUS_VALUES[theme.radius ?? 'md'] ?? RADIUS_VALUES.md);
  ensureGoogleFont(theme.font_heading);
  ensureGoogleFont(theme.font_body);
}

export const RADIUS_VALUES: Record<string, string> = { none: '0px', sm: '0.25rem', md: '0.5rem', lg: '0.875rem', full: '9999px' };

/** Load a Google Font on demand (letters/spaces only, so an owner-entered value can't inject anything). */
export function ensureGoogleFont(name: string): void {
  if (typeof document === 'undefined' || !/^[A-Za-z ]{2,40}$/.test(name) || name === 'Inter') return;
  const id = `gf-${name.replace(/ /g, '-')}`;
  if (document.getElementById(id)) return;
  const link = document.createElement('link');
  link.id = id;
  link.rel = 'stylesheet';
  link.href = `https://fonts.googleapis.com/css2?family=${encodeURIComponent(name).replace(/%20/g, '+')}:wght@400;500;600;700&display=swap`;
  document.head.appendChild(link);
}
