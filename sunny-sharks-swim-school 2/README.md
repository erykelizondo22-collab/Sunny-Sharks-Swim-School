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
   UPDATE public.packages SET stripe_price_id = 'price_...' WHERE id = 'starter_4';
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

Deploy steps for this feature: run `supabase/migrations/20260101000002_site_content.sql`, then redeploy the `get-site-config` function (it now also returns `content`).
