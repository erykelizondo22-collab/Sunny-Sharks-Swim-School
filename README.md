# Sunny Sharks Swim School

Vue 3 + Vite + Pinia + Tailwind frontend, Supabase (Postgres, Auth, Edge Functions), Stripe payments.

## 1. Database
Run the files in `supabase/migrations/` in order, either with `supabase db push`
or by pasting each file into the Supabase SQL Editor:
1. `20260101000000_initial_schema.sql` (tables, RLS, RPCs, seed data, storage bucket)
2. `20260101000001_complete_lesson.sql` (atomic lesson completion)

Then, once, make yourself the owner (after signing up on the site):
```sql
UPDATE public.profiles SET role = 'owner' WHERE email = 'you@example.com';
```

## 2. Stripe
1. Create a Product + one-time Price for each package in Stripe.
2. Save each Price ID:
   ```sql
   -- Stripe price IDs are already filled in by migration 000007 (single_1, pack_4, pack_6, pack_8, group_8).
   -- repeat for standard_8 and premium_12
   ```
3. Add a webhook endpoint pointing to
   `https://<project-ref>.supabase.co/functions/v1/stripe-webhook`
   with events `checkout.session.completed` and `checkout.session.async_payment_succeeded`.
   Copy its signing secret.

## 3. Edge Functions
```bash
cp supabase/.env.example supabase/.env   # fill in Stripe keys + SITE_URL
supabase secrets set --env-file supabase/.env
supabase functions deploy                 # deploys all functions; config.toml sets verify_jwt
```

## 4. Auth settings (Supabase Dashboard → Authentication → URL Configuration)
- Site URL: your deployed URL
- Redirect URLs: add `https://<your-site>/reset-password` (and `http://localhost:3000/reset-password` for dev)

## 5. Frontend
```bash
cp .env.example .env   # fill in VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY
npm install
npm run dev
```
On Vercel, add the same two `VITE_` variables, then redeploy.

## Status
Working: public site, packages + Stripe checkout, sign up/in/reset, client dashboard,
instructor schedule (mark complete / weather hold / no-show).
Still placeholder pages: bookings, book lesson, swimmers, credits, profile (client);
lessons, profile, credentials (instructor); all owner pages except the layout.

## Owner-editable site content

Owners can change the public site without a deploy (Owner portal → **Site Content**, **Theme**, **Media**, **Settings**, **Instructors**):

| Edit | Where it shows | Stored in |
|------|----------------|-----------|
| Announcement banner | Top of every public page | `site_config.content.banner` |
| Home / Packages / About headings & copy | Public pages | `site_config.content` |
| Promos (with start/end dates) | Strip on the home page | `site_config.content.promos` |
| Testimonials, FAQ, footer note | Home page, footer | `site_config.content` |
| Colors & fonts | Everywhere | `site_config.theme` |
| Photos | Hero, About | `site_media` + `site-media` bucket |
| Instructor bios/photos (opt-in) | Home & About | `instructor_profiles` → `public_instructors` view |
| Section order/visibility, business details, policies | Home, footer, About | `site_config.layout / branding / policies` |

Also editable: header menu, footer links/copyright, logo and browser-tab icon (Media), Contact page text, site title/description, button/card corner style (Theme), extra home sections and entirely new pages at `/p/<name>` (Site content → Extra home sections / Custom pages).

Deploy steps: run `supabase/migrations/20260101000002_site_content.sql` and `20260101000003_storage_bucket.sql` in the Supabase SQL editor, then redeploy the `get-site-config` function (it now also returns `content`). Photo uploads go straight to Storage; the `upload-media` function is no longer needed.

### If a photo upload fails
The error message on the Media page says why. The usual causes: the `site-media` bucket doesn't exist (run migration 3 or create a public bucket with that name), the signed-in account isn't `role = 'owner'`, or the photo is iPhone HEIC (export as JPG).

### ZIP code checker
Home page and Contact page include a live ZIP checker. It reads the active zones (and their ZIP lists) from the `zones` table, so edits in Owner → Zones apply immediately. A ZIP listed in several zones shows all matching areas. The client address form uses the same data to pick the zone automatically and refuses ZIPs we don't serve. Wording is editable under Site content → Home & headings → “ZIP code checker”.

### Photo upload fails with “new row violates row-level security policy”
Two possible causes (the **Check upload setup** button on Owner → Media tells you which):
1. Your login isn't an owner. New signups are `client`; promote yours once with the first statement in `supabase/fix_photo_uploads.sql`.
2. The storage security rule is missing. Run the rest of `supabase/fix_photo_uploads.sql`, or create the policy in Dashboard → Storage → Policies. Alternatively deploy the `upload-media` function: the site automatically falls back to it (it verifies you're the owner, then saves with admin rights).


## Deploy checklist (added)
1. Create a NEW Supabase project for this app. The one on the account holds the swim-team app; do not deploy here.
2. Run migrations 000001 through 000007 in order, then `supabase/fix_photo_uploads.sql` with the owner's email.
3. Deploy edge functions: `owner-manage-user`, `upload-media`, `create-checkout`, `stripe-webhook` (+ `get-packages`, `get-site-config`).
4. Set function secrets `STRIPE_SECRET_KEY` and `STRIPE_WEBHOOK_SECRET`.
5. Payroll tax numbers are estimates, not tax advice. Zone drive times are zone-to-zone estimates.
6. Group split-pay: each of the 4 families buys `group_8` ($280) separately.


## Group split-pay
Migration `20260101000010_group_split_pay.sql` adds `lesson_groups` / `lesson_group_members`. A client creates a group (up to 4 families) and shares the 6-character code; each family pays its own `group_8` share ($280 / 8 lessons) via Stripe and receives its own credit. The webhook marks the member paid. Owners see all groups under Owner > Groups; schedule each family's sessions from Lessons / Routes.


## Card fees in the numbers
The business absorbs Stripe's fee (default 2.9% + 30c per payment; override with function secrets `STRIPE_FEE_PCT` and `STRIPE_FEE_FIXED_CENTS`). `owner-payouts` subtracts it from the margin for credits paid through Stripe (manually added credits carry no fee), spread across the lessons in the package. The Routes planner uses the same estimate.

## Google Maps drive times (optional)
The Routes page uses real driving times from Google when the Supabase secret `GOOGLE_MAPS_API_KEY` is set (Google Cloud: enable **Routes API**, create an API key restricted to the Routes API). The key is used only by the `owner-route-matrix` edge function, never in the browser. Without it, the planner falls back to zone-to-zone estimates.

## Instructor hours, monthly availability, and hiring

- **Every instructor teaches in every zone.** Zones still set where lessons happen and the drive times, but they no longer decide who can be assigned.
- **Weekly hours** (Owner → Instructors): the default schedule. An instructor with no hours can't be assigned anything.
- **Monthly availability** (Instructor → My Availability, Owner → Instructor Availability): instructors send their dates and hours for the next months, due 30 days before the month starts (the instructor page shows a reminder banner as the due date approaches). When the owner **approves** a month, those dates are the schedule for that month (a date with no hours is a day off). A month that isn't approved uses the weekly hours. Reopening a month hands it back to the instructor.
- **Hiring & capacity** (Owner → Hiring & Capacity): scheduled instructors vs. lessons needed by weekday and hour, how full each instructor is, and which zones the unmet lessons are in.
- **One instructor per package**: a package remembers the instructor who gave its first lesson. The planner (Routes → Planner settings) can strongly prefer that instructor, always keep it, or ignore it. The owner can move a package with the `set_credit_instructor` function.
- Migrations 12, 13 and 14 add this. Migration 13 also adds `client_credits.updated_at`, which older databases were missing.
- **Gap between lessons**: drive time plus a 5 minute buffer (a "Buffer between lessons" box on the Instructors, Routes and Hiring & Capacity pages; saved in `app_settings`, default 5). Lessons at the same address, like siblings, need no gap and run back to back. The old per-instructor buffer setting is gone (migrations 15 and 16).

### Client windows, start-time grid, and same-area scheduling (migration 17)

- **Clients give a window, not a time.** The booking form asks for a 2-hour window ("I'm free 9:00–11:00 AM"). The booking is saved with `window_start`/`window_end` and `time_pending = true`; `scheduled_start` holds a placeholder (window start) until it is placed.
- **The planner picks the exact time.** On *Routes & scheduling*, "Suggest the best assignments" chooses both the instructor and the start time inside each window: right after a nearby lesson (drive time plus the buffer, none at the same address), rounded **up** to the next 5-minute mark (or 10, see below). Applying a suggestion calls the owner-only `place_booking` function, which re-checks the instructor's hours, conflicts and daily limit and that the time is inside the window, then confirms the lesson.
- **Start-time grid and buffer** are both saved settings (card on Instructors, Routes and Capacity). The grid is 5 or 10 minutes.
- **Same area.** The planner charges extra for sending an instructor to a zone that is new to them that day or across the range (less if the zone is next door). Set it under *Planner settings* (strongly / some / off).
- Lessons with an exact time (owner-entered, or already placed) are never moved in time.

### Pools, seasonal hours, month-ahead booking, and breaks (migration 18)

- **Pools = zones.** A family's address puts them in its zone's pool. On *Book a lesson* they pick a date (at least `min_booking_lead_days` ahead, default 30; up to `max_booking_days`, default 90) and a time from the slots generated for that day. Times that fill a quieter slot are marked "Helps fill our schedule". The page shows a "requested, not guaranteed" notice; a booking is only guaranteed once you assign an instructor.
- **Seasonal hours** live in `operating_hours` (edit on *Pools & Hiring*): a season has dates, weekdays and open/close times. Seeded: Mon-Fri 2:00-6:30 PM for Aug 1 2026 - Jun 1 2027. Slots are packed back to back from opening time: lesson + (drive within a zone + buffer, rounded up to the start-time grid), 45 minutes by default.
- **Pools & Hiring** (`/owner/pools`): per zone and month, lessons requested at each time, instructors needed (the busiest time), how full instructor time is, and the instructor time that would sit empty. "Build schedule" opens the Routes planner for that month.
- **Break rule and legal limits** (`src/utils/rules.ts`): each instructor has an age group. Under 16: 3 teaching hours a day, nothing ending after 7 PM, 30-minute break after 4 hours. 16-17: 8 hours a day. 18+: none. Your own optional break rule (after N minutes, M minutes) applies to everyone and is built into the generated slots. Based on Fla. Stat. 450.081 and federal DOL rules (a break under 30 minutes is paid; 30+ can be unpaid if fully off duty). Not legal advice: confirm with your state labor office or a payroll adviser. If instructors are employees, travel between jobs and waiting time may be paid work time; payroll currently pays teaching minutes only.
- The planner enforces age limits and the break rule when assigning. Manual edits on the Lessons page do not check them.

## Employee pay levels and paid working time (migration 19)

- Everyone is paid as an employee (W-2). Pay levels live in Payroll → Settings; choose one per instructor on the Instructors page and their hourly rate follows it. Rates can't go below the minimum wage setting (default $15).
- Pay = hourly rate × (lesson minutes + paid gap before the lesson). A gap between two lessons the same day is paid unless it is at least "Unpaid break at" minutes (default 30). Mileage is off by default (rate 0).
- Pay is fixed when a lesson is logged, so changing a rate never rewrites past pay.
- Payroll flags weeks over the overtime threshold (default 40 hours) and weeks averaging under minimum wage. Overtime is flagged, not calculated; adjust by hand.
- The planner counts paid driving/waiting as wage cost. Not legal advice; confirm with a payroll advisor.

### Driving and waiting rate (migration 20)

Each pay level has its own "Driving & waiting" hourly rate (default = minimum wage, $15) next to its teaching rate, so both rise as people move up levels. Pay = teaching rate × lesson minutes + driving rate × paid gap minutes. Rates can't go below the minimum wage setting. A lower rate for non-teaching time generally needs to be agreed in writing in advance, and overtime then uses the blended (weighted average) rate; confirm with a payroll advisor.

## Installable app (PWA), phone and computer layouts

- The site installs as an app on phones and computers (`public/manifest.webmanifest`, `public/sw.js`, icons in `public/icons/`). Android/Chrome shows an "Install the app" button; on iPhone use Safari > Share > Add to Home Screen.
- Phones (under 768px wide, and the installed app) get bottom tabs (`src/components/MobileTabBar.vue`); computers get a left side menu (`src/components/SideNav.vue`). Menu items for all three portals live in `src/utils/nav.ts`.
- The sign-in page has "Stay signed in on this device" (off = signed out when the browser or app closes) and "Remember my email". Passwords are never stored by the site; the phone/browser password manager offers to save them.
- App Store / Google Play versions would wrap this same site with Capacitor (needs an Apple Developer account, $99/yr, and a Google Play account, $25 once). Not set up yet.
