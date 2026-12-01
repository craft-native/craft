/**
 * Craft System Theme & Appearance API
 *
 * Read and react to system light/dark appearance across desktop (`craft.theme`),
 * mobile (`craft.appearance`), and standard browsers (`matchMedia`).
 *
 * @module craft-native/api/theme
 */

/**
 * Effective light or dark appearance.
 */
export type ThemeAppearance = 'light' | 'dark'

/**
 * Theme snapshot returned by {@link getTheme} and {@link onThemeChange}.
 */
export interface ThemeInfo {
  appearance: ThemeAppearance
  dark: boolean
}

function normalizeTheme(raw: unknown): ThemeInfo {
  if (typeof raw === 'string') {
    const dark = raw.toLowerCase() === 'dark'
    return { appearance: dark ? 'dark' : 'light', dark }
  }
  if (raw && typeof raw === 'object') {
    const rec = raw as Record<string, unknown>
    if (typeof rec.appearance === 'string') {
      const dark = rec.appearance.toLowerCase() === 'dark'
      return { appearance: dark ? 'dark' : 'light', dark }
    }
    if (typeof rec.dark === 'boolean') {
      return { appearance: rec.dark ? 'dark' : 'light', dark: rec.dark }
    }
  }
  return { appearance: 'light', dark: false }
}

function getMatchMediaDark(): boolean {
  if (typeof window !== 'undefined' && typeof window.matchMedia === 'function') {
    return window.matchMedia('(prefers-color-scheme: dark)').matches
  }
  return false
}

/**
 * Read the current effective appearance (`light` or `dark`).
 */
export async function getTheme(): Promise<ThemeInfo> {
  if (typeof window !== 'undefined') {
    const craft = (window as any).craft
    if (craft?.theme && typeof craft.theme.get === 'function') {
      const info = await craft.theme.get()
      return normalizeTheme(info)
    }
    if (craft?.appearance && typeof craft.appearance.get === 'function') {
      const mode = await craft.appearance.get()
      return normalizeTheme(mode)
    }
  }
  const dark = getMatchMediaDark()
  return { appearance: dark ? 'dark' : 'light', dark }
}

/**
 * Return `true` when the active system appearance is dark mode.
 */
export async function isDark(): Promise<boolean> {
  const info = await getTheme()
  return info.dark
}

/**
 * Subscribe to system appearance changes.
 * Works seamlessly across desktop (`craft.theme.onChange`), mobile, and browsers.
 * Returns an unsubscribe function.
 */
export function onThemeChange(callback: (info: ThemeInfo) => void): () => void {
  if (typeof window === 'undefined') {
    return () => {}
  }

  const craft = (window as any).craft
  if (craft?.theme && typeof craft.theme.onChange === 'function') {
    return craft.theme.onChange((detail: unknown) => {
      callback(normalizeTheme(detail))
    })
  }

  if (typeof window.matchMedia === 'function') {
    const mql = window.matchMedia('(prefers-color-scheme: dark)')
    const handler = (event: MediaQueryListEvent): void => {
      callback({ appearance: event.matches ? 'dark' : 'light', dark: event.matches })
    }
    mql.addEventListener('change', handler)
    return () => mql.removeEventListener('change', handler)
  }

  return () => {}
}

export interface ThemeAPI {
  get: typeof getTheme
  isDark: typeof isDark
  onChange: typeof onThemeChange
}

export const theme: ThemeAPI = {
  get: getTheme,
  isDark,
  onChange: onThemeChange,
}

export default theme
