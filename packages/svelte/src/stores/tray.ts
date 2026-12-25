import { writable, get } from 'svelte/store'
import type { Writable } from 'svelte/store'
import { tray, type MenuItem } from 'craft-native/tray'
import { craft } from './craft.js'

/**
 * Create an isolated tray visibility store (SSR-safe).
 */
export function createTrayStore(): Writable<boolean> {
  return writable(false)
}

export const trayVisible: Writable<boolean> = /*#__PURE__*/ createTrayStore()

export interface TrayActions {
  create(icon?: string, tooltip?: string): Promise<void>
  destroy(): Promise<void>
  setIcon(icon: string): Promise<void>
  setTooltip(tooltip: string): Promise<void>
  setMenu(items: MenuItem[]): Promise<void>
  setTitle(title: string): Promise<void>
}

export const trayActions: TrayActions = {
  async create(icon?: string, tooltip?: string): Promise<void> {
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

  async destroy(): Promise<void> {
    if (typeof window === 'undefined' || !get(craft)) return
    await tray.destroy('main')
    trayVisible.set(false)
  },

  async setIcon(icon: string): Promise<void> {
    if (typeof window === 'undefined' || !get(craft)) return
    await tray.setIcon(icon)
  },

  async setTooltip(tooltip: string): Promise<void> {
    if (typeof window === 'undefined' || !get(craft)) return
    await tray.setTooltip(tooltip)
  },

  async setMenu(items: MenuItem[]): Promise<void> {
    if (typeof window === 'undefined' || !get(craft)) return
    await tray.setMenu(items)
  },

  async setTitle(title: string): Promise<void> {
    if (typeof window === 'undefined' || !get(craft)) return
    await tray.setTitle(title)
  },
}
