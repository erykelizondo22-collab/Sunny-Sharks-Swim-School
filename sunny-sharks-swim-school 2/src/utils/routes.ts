export function defaultRouteName(role: string): string {
  switch (role) {
    case 'instructor': return 'instructor-dashboard'
    case 'owner': return 'owner-dashboard'
    case 'client': return 'client-dashboard'
    default: return 'home'
  }
}

/** Only allow same-site relative redirects (prevents open redirects). */
export function safeRedirect(value: unknown): string | null {
  return typeof value === 'string' && value.startsWith('/') && !value.startsWith('//') ? value : null
}
