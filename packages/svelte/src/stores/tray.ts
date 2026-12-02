import { writable, get } from 'svelte/store'
import type { Writable } from 'svelte/store'
import { tray, type MenuItem } from 'craft-native/client'
import { craft } from './craft.js'

/**
 * Create an isolated tray visibility store (SSR-safe).
 */
export function createTrayStore(): Writable<boolean> {
  return writable(false)
}

export const trayVisible: Writable<boolean> = /*#__PURE__*/ createTrayStore()

export const trayActions = {
  async create(icon?: string, tooltip?: string) {
    if (typeof window === 'undefined' || !get(craft)) return
    await tray.main.show()
    if (icon !== undefined) {
      await tray.setIcon(icon)
    }
    if (tooltip !== undefined) {
      await tray.setTooltip(tooltip)
    }
    trayVisible.set(true)
  },

  async destroy() {
    if (typeof window === 'undefined' || !get(craft)) return
    await tray.destroy('main')
    trayVisible.set(false)
  },

  async setIcon(icon: string) {
    if (typeof window === 'undefined' || !get(craft)) return
    await tray.setIcon(icon)
  },

  async setTooltip(tooltip: string) {
    if (typeof window === 'undefined' || !get(craft)) return
    await tray.setTooltip(tooltip)
  },

  async setMenu(items: MenuItem[]) {
    if (typeof window === 'undefined' || !get(craft)) return
    await tray.setMenu(items)
  },

  async setTitle(title: string) {
    if (typeof window === 'undefined' || !get(craft)) return
    await tray.setTitle(title)
  },
}
