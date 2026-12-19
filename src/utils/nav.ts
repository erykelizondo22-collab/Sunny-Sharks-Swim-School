// Navigation for the three portals. `primary` items become the bottom tabs on a phone; everything is in the side menu on a computer.
export interface NavItem { to: string; label: string; icon: string }
export interface NavSet { primary: NavItem[]; more: NavItem[] }

const I = {
  home: 'M3 12l2-2m0 0l7-7 7 7M5 10v10a1 1 0 001 1h3m10-11l2 2m-2-2v10a1 1 0 01-1 1h-3m-6 0a1 1 0 001-1v-4a1 1 0 011-1h2a1 1 0 011 1v4a1 1 0 001 1m-6 0h6',
  calendar: 'M8 7V3m8 4V3m-9 8h10M5 21h14a2 2 0 002-2V7a2 2 0 00-2-2H5a2 2 0 00-2 2v12a2 2 0 002 2z',
  plus: 'M12 4v16m8-8H4',
  users: 'M17 20h5v-2a3 3 0 00-5.356-1.857M17 20H7m10 0v-2c0-.656-.126-1.283-.356-1.857M7 20H2v-2a3 3 0 015.356-1.857M7 20v-2c0-.656.126-1.283.356-1.857m0 0a5.002 5.002 0 019.288 0M15 7a3 3 0 11-6 0 3 3 0 016 0zm6 3a2 2 0 11-4 0 2 2 0 014 0zM7 10a2 2 0 11-4 0 2 2 0 014 0z',
  shield: 'M9 12l2 2 4-4m5.618-4.016A11.955 11.955 0 0112 2.944a11.955 11.955 0 01-8.618 3.04A12.02 12.02 0 003 9c0 5.591 3.824 10.29 9 11.622 5.176-1.332 9-6.03 9-11.622 0-1.042-.133-2.052-.382-3.016z',
  user: 'M16 7a4 4 0 11-8 0 4 4 0 018 0zM12 14a7 7 0 00-7 7h14a7 7 0 00-7-7z',
  clock: 'M12 8v4l3 3m6-3a9 9 0 11-18 0 9 9 0 0118 0z',
  map: 'M9 20l-5.447-2.724A1 1 0 013 16.382V5.618a1 1 0 011.447-.894L9 7m0 13l6-3m-6 3V7m6 10l4.553 2.276A1 1 0 0021 18.382V7.618a1 1 0 00-.553-.894L15 4m0 13V4m0 0L9 7',
  cash: 'M12 8c-1.657 0-3 .895-3 2s1.343 2 3 2 3 .895 3 2-1.343 2-3 2m0-8c1.11 0 2.08.402 2.599 1M12 8V7m0 1v8m0 0v1m0-1c-1.11 0-2.08-.402-2.599-1M21 12a9 9 0 11-18 0 9 9 0 0118 0z',
  chart: 'M9 19v-6a2 2 0 00-2-2H5a2 2 0 00-2 2v6a2 2 0 002 2h2a2 2 0 002-2zm0 0V9a2 2 0 012-2h2a2 2 0 012 2v10m-6 0a2 2 0 002 2h2a2 2 0 002-2m0 0V5a2 2 0 012-2h2a2 2 0 012 2v14a2 2 0 01-2 2h-2a2 2 0 01-2-2z',
  clipboard: 'M9 5H7a2 2 0 00-2 2v12a2 2 0 002 2h10a2 2 0 002-2V7a2 2 0 00-2-2h-2M9 5a2 2 0 002 2h2a2 2 0 002-2M9 5a2 2 0 012-2h2a2 2 0 012 2',
  cog: 'M10.325 4.317c.426-1.756 2.924-1.756 3.35 0a1.724 1.724 0 002.573 1.066c1.543-.94 3.31.826 2.37 2.37a1.724 1.724 0 001.065 2.572c1.756.426 1.756 2.924 0 3.35a1.724 1.724 0 00-1.066 2.573c.94 1.543-.826 3.31-2.37 2.37a1.724 1.724 0 00-2.572 1.065c-.426 1.756-2.924 1.756-3.35 0a1.724 1.724 0 00-2.573-1.066c-1.543.94-3.31-.826-2.37-2.37a1.724 1.724 0 00-1.065-2.572c-1.756-.426-1.756-2.924 0-3.35a1.724 1.724 0 001.066-2.573c-.94-1.543.826-3.31 2.37-2.37.996.608 2.296.07 2.572-1.065zM15 12a3 3 0 11-6 0 3 3 0 016 0z',
  dots: 'M5 12h.01M12 12h.01M19 12h.01',
}
export const NAV_ICONS = I

export const CLIENT_NAV: NavSet = {
  primary: [
    { to: '/client/dashboard', label: 'Home', icon: I.home },
    { to: '/client/bookings', label: 'Bookings', icon: I.calendar },
    { to: '/client/book', label: 'Book', icon: I.plus },
    { to: '/client/swimmers', label: 'Swimmers', icon: I.users },
  ],
  more: [
    { to: '/client/groups', label: 'Group Lessons', icon: I.users },
    { to: '/client/credits', label: 'Lesson Credits', icon: I.shield },
    { to: '/client/refer', label: 'Refer a Friend', icon: I.users },
    { to: '/client/photos', label: 'Share a Photo', icon: I.plus },
    { to: '/client/profile', label: 'Profile', icon: I.user },
  ],
}

export const INSTRUCTOR_NAV: NavSet = {
  primary: [
    { to: '/instructor/dashboard', label: 'Home', icon: I.home },
    { to: '/instructor/schedule', label: 'Schedule', icon: I.calendar },
    { to: '/instructor/route', label: 'Route', icon: I.map },
    { to: '/instructor/earnings', label: 'Earnings', icon: I.cash },
  ],
  more: [
    { to: '/instructor/lessons', label: 'Lessons', icon: I.clipboard },
    { to: '/instructor/availability', label: 'My Availability', icon: I.clock },
    { to: '/instructor/profile', label: 'Profile', icon: I.user },
    { to: '/instructor/credentials', label: 'Credentials', icon: I.shield },
  ],
}

export const OWNER_NAV: NavSet = {
  primary: [
    { to: '/owner/dashboard', label: 'Home', icon: I.home },
    { to: '/owner/lessons', label: 'Lessons', icon: I.calendar },
    { to: '/owner/seats', label: 'Seats', icon: I.calendar },
    { to: '/owner/routes', label: 'Routes', icon: I.map },
    { to: '/owner/clients', label: 'Clients', icon: I.users },
  ],
  more: [
    { to: '/owner/availability', label: 'Instructor Availability', icon: I.clock },
    { to: '/owner/instructors', label: 'Instructors', icon: I.user },
    { to: '/owner/our-instructors', label: 'About page instructors', icon: I.users },
    { to: '/owner/waivers', label: 'Waivers & Fees', icon: I.shield },
    { to: '/owner/crm', label: 'CRM', icon: I.users },
    { to: '/owner/referrals', label: 'Referrals', icon: I.users },
    { to: '/owner/reviews', label: 'Photo Reviews', icon: I.clipboard },
    { to: '/owner/pools', label: 'Pools & Hiring', icon: I.users },
    { to: '/owner/capacity', label: 'Hiring & Capacity', icon: I.chart },
    { to: '/owner/payroll', label: 'Payroll', icon: I.cash },
    { to: '/owner/payouts', label: 'Revenue & Margin', icon: I.chart },
    { to: '/owner/groups', label: 'Groups', icon: I.users },
    { to: '/owner/packages', label: 'Packages', icon: I.clipboard },
    { to: '/owner/zones', label: 'Zones', icon: I.map },
    { to: '/owner/theme', label: 'Theme Editor', icon: I.cog },
    { to: '/owner/content', label: 'Site Content', icon: I.clipboard },
    { to: '/owner/media', label: 'Media Manager', icon: I.clipboard },
    { to: '/owner/settings', label: 'Settings', icon: I.cog },
  ],
}
