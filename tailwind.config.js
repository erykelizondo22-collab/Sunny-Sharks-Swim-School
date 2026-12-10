/** @type {import('tailwindcss').Config} */

// Colors read CSS variables (set in main.css and overridden at runtime by
// applyThemeToDOM) so the owner's theme editor changes every Tailwind class.
const cssVar = (name) => `rgb(var(${name}) / <alpha-value>)`
const scale = (prefix) => ({
  DEFAULT: cssVar(`--color-${prefix}-600`),
  ...Object.fromEntries(
    [50, 100, 200, 300, 400, 500, 600, 700, 800, 900, 950].map((n) => [n, cssVar(`--color-${prefix}-${n}`)])
  ),
})

export default {
  content: ['./index.html', './src/**/*.{vue,js,ts,jsx,tsx}'],
  theme: {
    extend: {
      colors: {
        primary: scale('primary'),
        accent: scale('accent'),
        surface: cssVar('--color-surface'),
        text: cssVar('--color-text'),
      },
      fontFamily: {
        heading: ['var(--font-heading)', 'system-ui', 'sans-serif'],
        body: ['var(--font-body)', 'system-ui', 'sans-serif'],
      },
    },
  },
  plugins: [],
}
