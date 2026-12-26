import { createRouter, createWebHistory } from 'vue-router'
import { useAuthStore } from '@/stores/auth'
import { defaultRouteName } from '@/utils/routes'
import { resetPageMeta } from '@/utils/pageMeta'

// Public routes
const Home = () => import('@/views/public/HomeView.vue')
const Packages = () => import('@/views/public/PackagesView.vue')
const About = () => import('@/views/public/AboutView.vue')
const Contact = () => import('@/views/public/ContactView.vue')
const CustomPage = () => import('@/views/public/PageView.vue')
const Legal = () => import('@/views/public/LegalView.vue')
const CheckoutSuccess = () => import('@/views/public/CheckoutSuccessView.vue')
const CheckoutCancel = () => import('@/views/public/CheckoutCancelView.vue')

// Auth routes
const Login = () => import('@/views/auth/LoginView.vue')
const Register = () => import('@/views/auth/RegisterView.vue')
const Join = () => import('@/views/auth/JoinView.vue')
const ForgotPassword = () => import('@/views/auth/ForgotPasswordView.vue')
const ResetPassword = () => import('@/views/auth/ResetPasswordView.vue')

// Layouts
const PublicLayout = () => import('@/layouts/PublicLayout.vue')
const AuthLayout = () => import('@/layouts/AuthLayout.vue')
const ClientLayout = () => import('@/layouts/ClientLayout.vue')
const InstructorLayout = () => import('@/layouts/InstructorLayout.vue')
const OwnerLayout = () => import('@/layouts/OwnerLayout.vue')

// Client views
const ClientDashboard = () => import('@/views/client/DashboardView.vue')
const ClientBookings = () => import('@/views/client/BookingsView.vue')
const BookLesson = () => import('@/views/client/BookLessonView.vue')
const ClientSwimmers = () => import('@/views/client/SwimmersView.vue')
const ClientGroups = () => import('@/views/client/GroupsView.vue')
const OwnerGroups = () => import('@/views/owner/GroupsView.vue')
const ClientCredits = () => import('@/views/client/CreditsView.vue')
const ClientRefer = () => import('@/views/client/ReferView.vue')
const ClientProfile = () => import('@/views/client/ProfileView.vue')
const ClientReviews = () => import('@/views/client/ReviewsView.vue')
const OwnerReviews = () => import('@/views/owner/ReviewsView.vue')

// Instructor views
const InstructorDashboard = () => import('@/views/instructor/DashboardView.vue')
const InstructorSchedule = () => import('@/views/instructor/ScheduleView.vue')
const InstructorLessons = () => import('@/views/instructor/LessonsView.vue')
const InstructorAvailability = () => import('@/views/instructor/AvailabilityView.vue')
const InstructorProfile = () => import('@/views/instructor/ProfileView.vue')
const InstructorCredentials = () => import('@/views/instructor/CredentialsView.vue')
const InstructorRoute = () => import('@/views/instructor/RouteView.vue')
const InstructorEarnings = () => import('@/views/instructor/EarningsView.vue')

// Owner views
const OwnerDashboard = () => import('@/views/owner/DashboardView.vue')
const OwnerThemeEditor = () => import('@/views/owner/ThemeEditorView.vue')
const OwnerContentEditor = () => import('@/views/owner/ContentEditorView.vue')
const OwnerMediaManager = () => import('@/views/owner/MediaManagerView.vue')
const OwnerLessons = () => import('@/views/owner/LessonsView.vue')
const OwnerAvailability = () => import('@/views/owner/AvailabilityView.vue')
const OwnerCapacity = () => import('@/views/owner/CapacityView.vue')
const OwnerPools = () => import('@/views/owner/PoolsView.vue')
const OwnerOurInstructors = () => import('@/views/owner/OurInstructorsView.vue')
const OwnerRoutes = () => import('@/views/owner/RoutesView.vue')
const OwnerPayroll = () => import('@/views/owner/PayrollView.vue')
const OwnerPayouts = () => import('@/views/owner/PayoutsView.vue')
const OwnerClients = () => import('@/views/owner/ClientsView.vue')
const OwnerWaivers = () => import('@/views/owner/WaiversView.vue')
const OwnerCrm = () => import('@/views/owner/CrmView.vue')
const OwnerReferrals = () => import('@/views/owner/ReferralsView.vue')
const ClientWaiver = () => import('@/views/client/WaiverView.vue')
const OwnerInstructors = () => import('@/views/owner/InstructorsView.vue')
const OwnerPackages = () => import('@/views/owner/PackagesView.vue')
const OwnerZones = () => import('@/views/owner/ZonesView.vue')
const OwnerSeats = () => import('@/views/owner/SeatsView.vue')
const OwnerSettings = () => import('@/views/owner/SettingsView.vue')

const routes = [
  // Public site (PublicLayout is the parent route; it renders <router-view />)
  {
    path: '/',
    component: PublicLayout,
    children: [
      { path: '', component: Home, name: 'home' },
      { path: 'packages', component: Packages, name: 'packages' },
      { path: 'about', component: About, name: 'about' },
      { path: 'instructors', redirect: '/about' },
      { path: 'contact', component: Contact, name: 'contact' },
      { path: 'save-my-spot', component: () => import('@/views/public/SaveSpotView.vue'), name: 'save-my-spot' },
      { path: 'privacy', component: Legal, name: 'privacy' },
      { path: 'terms', component: Legal, name: 'terms' },
      { path: 'swim-lessons/:zone', component: () => import('@/views/public/ZoneView.vue'), name: 'zone' },
      { path: 'p/:slug', component: CustomPage, name: 'custom-page' },
      { path: 'checkout/success', component: CheckoutSuccess, name: 'checkout-success' },
      { path: 'checkout/cancel', component: CheckoutCancel, name: 'checkout-cancel' },
    ],
  },

  // Auth pages
  {
    path: '/',
    component: AuthLayout,
    children: [
      { path: 'login', component: Login, name: 'login', meta: { guest: true } },
      { path: 'register', component: Register, name: 'register', meta: { guest: true } },
      // Instructor invite link texted by the owner. Not a guest route so it also works while someone is signed in.
      { path: 'join/:token', component: Join, name: 'join' },
      { path: 'forgot-password', component: ForgotPassword, name: 'forgot-password', meta: { guest: true } },
      // Not a guest route: the recovery link signs the user in temporarily
      { path: 'reset-password', component: ResetPassword, name: 'reset-password' },
    ],
  },

  // Client Portal
  {
    path: '/client',
    component: ClientLayout,
    meta: { requiresAuth: true, role: 'client' },
    children: [
      { path: '', redirect: '/client/dashboard' },
      { path: 'dashboard', component: ClientDashboard, name: 'client-dashboard' },
      { path: 'bookings', component: ClientBookings, name: 'client-bookings' },
      { path: 'book', component: BookLesson, name: 'client-book-lesson' },
      { path: 'swimmers', component: ClientSwimmers, name: 'client-swimmers' },
      { path: 'waiver', component: ClientWaiver, name: 'client-waiver' },
      { path: 'credits', component: ClientCredits, name: 'client-credits' },
      { path: 'refer', component: ClientRefer, name: 'client-refer' },
      { path: 'photos', component: ClientReviews, name: 'client-photos' },
      { path: 'groups', component: ClientGroups, name: 'client-groups' },
      { path: 'profile', component: ClientProfile, name: 'client-profile' },
    ],
  },

  // Instructor Portal
  {
    path: '/instructor',
    component: InstructorLayout,
    meta: { requiresAuth: true, role: 'instructor' },
    children: [
      { path: '', redirect: '/instructor/dashboard' },
      { path: 'dashboard', component: InstructorDashboard, name: 'instructor-dashboard' },
      { path: 'schedule', component: InstructorSchedule, name: 'instructor-schedule' },
      { path: 'lessons', component: InstructorLessons, name: 'instructor-lessons' },
      { path: 'availability', component: InstructorAvailability, name: 'instructor-availability' },
      { path: 'profile', component: InstructorProfile, name: 'instructor-profile' },
      { path: 'credentials', component: InstructorCredentials, name: 'instructor-credentials' },
      { path: 'route', component: InstructorRoute, name: 'instructor-route' },
      { path: 'earnings', component: InstructorEarnings, name: 'instructor-earnings' },
    ],
  },

  // Owner Portal
  {
    path: '/owner',
    component: OwnerLayout,
    meta: { requiresAuth: true, role: 'owner' },
    children: [
      { path: '', redirect: '/owner/dashboard' },
      { path: 'dashboard', component: OwnerDashboard, name: 'owner-dashboard' },
      { path: 'theme', component: OwnerThemeEditor, name: 'owner-theme' },
      { path: 'content', component: OwnerContentEditor, name: 'owner-content' },
      { path: 'media', component: OwnerMediaManager, name: 'owner-media' },
      { path: 'lessons', component: OwnerLessons, name: 'owner-lessons' },
      { path: 'routes', component: OwnerRoutes, name: 'owner-routes' },
      { path: 'availability', component: OwnerAvailability, name: 'owner-availability' },
      { path: 'capacity', component: OwnerCapacity, name: 'owner-capacity' },
      { path: 'pools', component: OwnerPools, name: 'owner-pools' },
      { path: 'reviews', component: OwnerReviews, name: 'owner-reviews' },
      { path: 'our-instructors', component: OwnerOurInstructors, name: 'owner-our-instructors' },
      { path: 'dispatch', redirect: '/owner/routes' },
      { path: 'groups', component: OwnerGroups, name: 'owner-groups' },
      { path: 'crm', component: OwnerCrm, name: 'owner-crm' },
      { path: 'payroll', component: OwnerPayroll, name: 'owner-payroll' },
      { path: 'payouts', component: OwnerPayouts, name: 'owner-payouts' },
      { path: 'clients', component: OwnerClients, name: 'owner-clients' },
      { path: 'waivers', component: OwnerWaivers, name: 'owner-waivers' },
      { path: 'referrals', component: OwnerReferrals, name: 'owner-referrals' },
      { path: 'instructors', component: OwnerInstructors, name: 'owner-instructors' },
      { path: 'packages', component: OwnerPackages, name: 'owner-packages' },
      { path: 'zones', component: OwnerZones, name: 'owner-zones' },
      { path: 'seats', component: OwnerSeats, name: 'owner-seats' },
      { path: 'settings', component: OwnerSettings, name: 'owner-settings' },
    ],
  },

  { path: '/:pathMatch(.*)*', redirect: '/' },
]

const router = createRouter({
  history: createWebHistory(),
  routes,
  scrollBehavior(_to, _from, savedPosition) {
    if (savedPosition) return savedPosition
    return { top: 0 }
  },
})

// After a new release, an open tab can still point at page files that no longer exist, so the click does nothing.
// Reload once onto the page that was asked for; it then loads the new files.
router.onError((err, to) => {
  const msg = String((err as any)?.message ?? err)
  if (/dynamically imported module|Importing a module script failed|Loading chunk|error loading dynamically/i.test(msg)) {
    try {
      const k = 'ss_chunk_reload'
      const last = Number(sessionStorage.getItem(k) ?? 0)
      if (Date.now() - last > 15000) { sessionStorage.setItem(k, String(Date.now())); window.location.assign(to.fullPath); return }
    } catch { window.location.assign(to.fullPath) }
  }
})

router.beforeEach(async (to, _from, next) => {
  const authStore = useAuthStore()

  if (!authStore.initialized) {
    await authStore.initialize()
  }

  if (to.meta.guest && authStore.isAuthenticated) {
    return next({ name: defaultRouteName(authStore.userRole) })
  }

  if (to.meta.requiresAuth) {
    if (!authStore.isAuthenticated) {
      return next({ name: 'login', query: { redirect: to.fullPath } })
    }

    const requiredRole = to.meta.role as string
    if (requiredRole && authStore.userRole !== requiredRole && authStore.userRole !== 'owner') {
      return next({ name: defaultRouteName(authStore.userRole) })
    }
  }

  next()
})

// Each page sets its own title and description; reset them first so a page that sets none doesn't keep the last page's
router.afterEach((to) => { resetPageMeta(to.path) })

// A referral link (…/register?ref=CODE or any page with ?ref=) is remembered so the sign-up form can use it later.
router.afterEach((to) => {
  const ref = typeof to.query.ref === 'string' ? to.query.ref.replace(/[^A-Za-z0-9]/g, '').toUpperCase().slice(0, 12) : ''
  if (ref) { try { localStorage.setItem('ss_ref', ref) } catch { /* private mode: the link still fills the field on /register */ } }
})

export default router