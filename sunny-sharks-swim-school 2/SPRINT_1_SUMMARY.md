# Sprint 1 Deliverable — Sunny Sharks Swim School

## Overview
Complete PostgreSQL schema, RLS policies, and Edge Functions for a three-portal swim school application.

## Files Created

### Database Migrations (`supabase/migrations/`)
| File | Purpose |
|------|---------|
| `001_initial_schema.sql` | Complete schema: 12 tables, enums, indexes, triggers |
| `002_rls_policies.sql` | Row-Level Security for 3 roles (client, instructor, owner) |
| `003_rpc_functions.sql` | Helper RPCs: credit decrement, availability, dashboards |
| `004_seed_data.sql` | Default zones, packages, site_config (theme, policies, branding) |

### Edge Functions (`supabase/functions/`)
| Function | Access | Purpose |
|----------|--------|---------|
| `get-site-config` | Public | Fetch theme, packages, policies, branding, layout |
| `get-packages` | Public | Active lesson packages (no Stripe IDs) |
| `get-zones` | Public | Active service zones |
| `create-checkout` | Client | Stripe Checkout Session + pending credit record |
| `get-client-dashboard` | Client | Credits, upcoming bookings, swimmers, recent logs |
| `get-instructor-schedule` | Instructor | Daily schedule with swimmer/address details, credential alerts |
| `complete-lesson` | Instructor | Mark complete/weather_hold/no_show, decrement credit, calc pay |
| `reschedule-booking` | Client | Reschedule within cutoff, check instructor availability |
| `upload-media` | Owner | Upload to private `site-media` bucket, upsert `site_media` |
| `get-media-url` | Public | Short-lived signed URL for private media |
| `owner-dispatch` | Owner | Assign/unassign/auto-optimize bookings to instructors |
| `owner-payouts` | Owner | Aggregated instructor pay, mileage, gross/net margin |

### Shared Utilities (`supabase/functions/_shared/`)
- `cors.ts` — CORS headers + preflight handler
- `supabase.ts` — Anon & Service Role client factories
- `auth.ts` — `getAuthContext()`, `requireRole()`
- `response.ts` — Standardized success/error responses

### Frontend Types (`src/types/index.ts`)
Complete TypeScript interfaces for all entities + API response types + theme CSS variable binding utility.

### Frontend Supabase Client (`src/utils/supabase.ts`)
Typed wrapper around Edge Functions with auth header injection.

## Security Model

### Data Isolation by Role
| Table | Client | Instructor | Owner |
|-------|--------|------------|-------|
| profiles | Own only | Own only | All |
| client_credits | Own active | Assigned bookings only | All |
| bookings | Own CRUD* | Assigned read + status update | All |
| lesson_logs | Own swimmers | Own create + read | All |
| instructor_profiles | Assigned only | Own | All |
| instructor_credentials | — | Own CRUD | All (verify) |
| swimmers | Own CRUD | Assigned bookings | All |
| client_addresses | Own CRUD | Assigned bookings | All |
| site_config | Read active | Read active | CRUD |
| site_media | Read active | Read active | CRUD |
| zones | Read active | Own service zones | CRUD |
| packages | Read active | Read active | CRUD |

*Client booking CRUD restricted by status + 24hr cutoff (configurable via `site_config.policies`)

### Storage
- Bucket: `site-media` (private)
- Media served via `get-media-url` Edge Function → signed URLs (1hr TTL)
- No direct public access to bucket objects

### PII Minimization
- Swimmers: nickname only (no last name), age_group, skill_level
- DOB optional, medical_notes encrypted at rest if needed
- Addresses never exposed to other clients/instructors outside assigned bookings

## Theme System (No-Code Customizer)
1. Owner edits `site_config` via `owner-dispatch` or direct SQL
2. `get-site-config` returns `theme` JSONB
3. Frontend calls `applyThemeToDOM(theme)` → sets CSS custom properties
4. Tailwind/ CSS uses `var(--color-primary)` etc.
5. Changes instant — no deploy needed

## Deployment Checklist
1. Run migrations in order (1→4) in Supabase SQL Editor
2. Create Storage bucket `site-media` (private)
3. Deploy all Edge Functions (`supabase functions deploy`)
4. Set secrets in Supabase Dashboard:
   - `STRIPE_SECRET_KEY`
   - `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY`
5. Configure Stripe Price IDs in `packages` table
6. Set frontend env vars: `VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY`

## Next Steps (Sprint 2)
- Frontend: Public storefront (theme-driven, dynamic packages)
- Frontend: Client portal (dashboard, booking flow, Stripe Checkout)
- Frontend: Instructor portal (mobile-first schedule, complete lesson)
- Frontend: Owner portal (theme/media editor, dispatch board, payouts)
- Stripe webhook for `checkout.session.completed` → activate credits
- Email/SMS notifications (Supabase Edge Functions + Resend/Twilio)
