// Owner-editable site content. Everything here is stored in site_config (key = 'content'),
// edited from the owner portal, and read by every public page. Missing fields fall back to
// DEFAULT_CONTENT, so the site always renders even before the owner has changed anything.

export interface Banner { enabled: boolean; text: string; link_text: string; link_url: string; tone: 'info' | 'promo' | 'warning' }
export interface Promo { id: string; title: string; body: string; badge: string; cta_text: string; cta_url: string; active: boolean; starts_on: string; ends_on: string }
export interface Testimonial { id: string; quote: string; name: string; detail: string }
export interface Faq { id: string; question: string; answer: string }
export interface ValueItem { title: string; body: string }
export interface NavLink { label: string; url: string }

export type BlockType = 'text' | 'image_text' | 'cards' | 'cta' | 'gallery'
/** One flexible content block (used for extra home sections and for custom pages). */
export interface Block {
  id: string; type: BlockType
  heading: string; body: string; align: 'left' | 'center'
  image: string; alt: string; side: 'left' | 'right'
  button_text: string; button_url: string
  items: { title: string; body: string }[]
  images: { path: string; alt: string }[]
  tone: 'primary' | 'light'
}
export interface CustomPage { id: string; slug: string; title: string; description: string; published: boolean; blocks: Block[] }

export interface ContentConfig {
  banner: Banner
  home: {
    hero_title: string; hero_highlight: string; hero_subtitle: string
    cta_primary_text: string; cta_secondary_text: string
    packages_heading: string; packages_subtext: string
    about_heading: string; about_teaser: string
    zones_heading: string; zones_subtext: string
    zip_heading: string; zip_button: string; zip_served: string; zip_not_served: string
    instructors_heading: string; instructors_subtext: string
    testimonials_heading: string; faq_heading: string
    cta_heading: string; cta_body: string; cta_button_text: string
  }
  packages_page: { heading: string; subheading: string }
  about: { heading: string; story_heading: string; story_body: string; values_heading: string; values: ValueItem[]; cta_heading: string }
  promos: Promo[]
  testimonials: Testimonial[]
  faq: Faq[]
  footer: { blurb: string; copyright: string; links: NavLink[]; show_portal_links: boolean }
  site: { title: string; description: string }
  nav: { links: NavLink[]; cta_text: string; login_text: string; logo_height: number; show_name_with_logo: boolean }
  contact: { heading: string; intro: string; email_label: string; phone_label: string; area_label: string; extra_body: string }
  home_blocks: Block[]
  pages: CustomPage[]
}

export const DEFAULT_CONTENT: ContentConfig = {
  banner: { enabled: false, text: '', link_text: '', link_url: '', tone: 'promo' },
  home: {
    hero_title: 'Private Swim Lessons',
    hero_highlight: 'In Your Own Pool',
    hero_subtitle: 'Certified instructors come to you. Flexible scheduling. Proven curriculum.',
    cta_primary_text: 'View Packages',
    cta_secondary_text: 'Contact Us',
    packages_heading: 'Lesson Packages',
    packages_subtext: 'Simple pricing, no contracts. Credits never need a pool membership.',
    about_heading: 'Why families choose us',
    about_teaser: 'One-on-one lessons in a pool your child already knows, taught by certified instructors.',
    zones_heading: 'We Service Your Area',
    zones_subtext: 'Currently serving Central and South Florida with more zones coming soon.',
    zip_heading: 'Do we serve your neighborhood?',
    zip_button: 'Check',
    zip_served: 'Good news — we teach in {area}!',
    zip_not_served: 'We don’t serve that ZIP code yet, but we’re growing. Contact us and we’ll let you know when we reach you.',
    instructors_heading: 'Meet Your Instructors',
    instructors_subtext: 'Certified, background-checked and great with kids.',
    testimonials_heading: 'What Parents Say',
    faq_heading: 'Frequently Asked Questions',
    cta_heading: 'Ready to Make a Splash?',
    cta_body: 'Join hundreds of families who trust us for safe, convenient, and effective swim instruction.',
    cta_button_text: 'Get Started Today',
  },
  packages_page: {
    heading: 'Lesson Packages',
    subheading: 'Choose the package that fits your goals. All packages include flexible scheduling, certified instructors, and progress tracking.',
  },
  about: {
    heading: 'About Us',
    story_heading: 'Lessons that come to you',
    story_body: 'Every swimmer gets one-on-one attention in a pool they already know, which helps nervous beginners relax and lets confident swimmers focus on technique.\n\nAfter each lesson your instructor logs the skills covered and what to work on next, so you can follow progress from your parent portal.',
    values_heading: 'What you can count on',
    values: [
      { title: 'Safety first', body: 'Instructors hold current CPR, First Aid and AED certification, and we track credential expiry so nothing lapses.' },
      { title: 'Progress you can see', body: 'Lesson notes, skills covered and next-step goals are posted after every lesson.' },
      { title: 'Built around your family', body: 'Choose your pool, your times and your swimmers. Reschedule easily when plans change.' },
    ],
    cta_heading: 'Ready to get started?',
  },
  promos: [],
  testimonials: [
    { id: 't1', quote: 'Having lessons in our own pool was a game-changer. No more chaotic public pool sessions. Our instructor was professional, punctual, and amazing with both my kids.', name: 'David R.', detail: 'Miramar • James (6) & Lily (8)' },
    { id: 't2', quote: "The progress tracking in the parent portal is fantastic. I love seeing exactly what skills were covered and what's next. Worth every penny.", name: 'Maria L.', detail: 'Pompano Beach • Carlos, age 10' },
  ],
  faq: [
    { id: 'f1', question: 'Do I need to own a pool?', answer: 'No. We can teach at any residential or community pool you have access to, as long as the owner or HOA allows it.' },
    { id: 'f2', question: 'What happens if it rains?', answer: 'Lessons are paused for lightning or heavy rain and are credited back or rescheduled at no charge.' },
  ],
  footer: {
    blurb: '', copyright: '', show_portal_links: true,
    links: [{ label: 'Packages', url: '/packages' }, { label: 'About Us', url: '/about' }, { label: 'Contact', url: '/contact' }],
  },
  site: { title: '', description: '' },
  nav: { links: [{ label: 'Packages', url: '/packages' }, { label: 'About', url: '/about' }, { label: 'Contact', url: '/contact' }], cta_text: 'Get Started', login_text: 'Log in', logo_height: 44, show_name_with_logo: true },
  contact: {
    heading: 'Contact us',
    intro: 'Questions, custom packages, or want to check that we serve your neighborhood? Reach out.',
    email_label: 'Email', phone_label: 'Phone', area_label: 'Service area', extra_body: '',
  },
  home_blocks: [],
  pages: [],
}

const isObj = (v: unknown): v is Record<string, unknown> => !!v && typeof v === 'object' && !Array.isArray(v)

/** Merge stored content over the defaults: objects merge field by field, arrays replace wholesale. */
export function withContentDefaults(raw?: Partial<ContentConfig> | null): ContentConfig {
  const out: any = JSON.parse(JSON.stringify(DEFAULT_CONTENT))
  if (!isObj(raw)) return out
  for (const key of Object.keys(out)) {
    const v = (raw as any)[key]
    if (v === undefined || v === null) continue
    if (Array.isArray(out[key])) { if (Array.isArray(v)) out[key] = v }
    else if (isObj(out[key]) && isObj(v)) out[key] = { ...out[key], ...v }
  }
  return out as ContentConfig
}

/** Only same-site paths, https links, mailto: and tel: are allowed as owner-entered links. */
export function safeLink(url: string | null | undefined): string {
  const u = (url ?? '').trim()
  if (!u) return ''
  if (u.startsWith('/') && !u.startsWith('//')) return u
  if (/^(https:\/\/|mailto:|tel:)/i.test(u)) return u
  return ''
}
export const isExternal = (url: string) => /^(https:\/\/|mailto:|tel:)/i.test(url)

/** A promo shows when it is switched on and today falls inside its optional date window. */
export function isPromoLive(p: Promo, today: string): boolean {
  if (!p.active) return false
  if (p.starts_on && today < p.starts_on) return false
  if (p.ends_on && today > p.ends_on) return false
  return true
}

export const newId = () => (globalThis.crypto?.randomUUID?.() ?? `id-${Date.now()}-${Math.random().toString(16).slice(2)}`)

/** Split owner-entered text into paragraphs on blank lines (rendered as plain text, never HTML). */
export const paragraphs = (text: string) => (text ?? '').split(/\n\s*\n/).map((p) => p.trim()).filter(Boolean)

export const BLOCK_LABELS: Record<BlockType, string> = {
  text: 'Heading & text', image_text: 'Image + text', cards: 'Cards', cta: 'Call to action', gallery: 'Photo gallery',
}
export function newBlock(type: BlockType): Block {
  return {
    id: newId(), type, heading: '', body: '', align: 'left', image: '', alt: '', side: 'right',
    button_text: '', button_url: '', items: type === 'cards' ? [{ title: '', body: '' }] : [], images: [], tone: 'primary',
  }
}
export const slugify = (t: string) => t.toLowerCase().trim().replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '').slice(0, 40)
export const SLUG_RE = /^[a-z0-9]+(-[a-z0-9]+)*$/
