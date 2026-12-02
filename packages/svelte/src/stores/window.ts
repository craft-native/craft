import { writable, get } from 'svelte/store'
import type { Writable } from 'svelte/store'
import { windowManager } from 'craft-native/window-api'
import { craft } from './craft.js'

function createWindowEventStore(
  initial: boolean,
  events: Array<{ name: string; value: boolean }>,
): Writable<boolean> {
  return writable<boolean>(initial, (set) => {
    if (typeof window === 'undefined') return () => {}

    const listeners = events.map(({ name, value }) => {
      const handler: EventListener = () => set(value)
      window.addEventListener(name, handler)
      return { name, handler }
    })

    return () => {
      for (const { name, handler } of listeners) {
        window.removeEventListener(name, handler)
      }
    }
  })
}

export interface WindowStores {
  isFullscreen: Writable<boolean>
  isMaximized: Writable<boolean>
  isMinimized: Writable<boolean>
}

/**
 * Create isolated per-request / per-component window state stores (SSR-safe).
 */
export function createWindowStores(): WindowStores {
  return {
    isFullscreen: createWindowEventStore(false, [
      { name: 'craft:window:enter-fullscreen', value: true },
      { name: 'craft:window:leave-fullscreen', value: false },
    ]),
    isMaximized: createWindowEventStore(false, [
      { name: 'craft:window:maximize', value: true },
      { name: 'craft:window:unmaximize', value: false },
      { name: 'craft:window:restore', value: false },
    ]),
    isMinimized: createWindowEventStore(false, [
      { name: 'craft:window:minimize', value: true },
      { name: 'craft:window:restore', value: false },
      { name: 'craft:window:maximize', value: false },
    ]),
  }
}

export const isFullscreen: Writable<boolean> = /*#__PURE__*/ createWindowEventStore(false, [
  { name: 'craft:window:enter-fullscreen', value: true },
  { name: 'craft:window:leave-fullscreen', value: false },
])

export const isMaximized: Writable<boolean> = /*#__PURE__*/ createWindowEventStore(false, [
  { name: 'craft:window:maximize', value: true },
  { name: 'craft:window:unmaximize', value: false },
  { name: 'craft:window:restore', value: false },
])

export const isMinimized: Writable<boolean> = /*#__PURE__*/ createWindowEventStore(false, [
  { name: 'craft:window:minimize', value: true },
  { name: 'craft:window:restore', value: false },
  { name: 'craft:window:maximize', value: false },
])

/**
 * Create window actions bound to a specific set of {@link WindowStores}
 * (SSR/factory-scoped alternative to the module-level {@link windowActions}).
 */
export function createWindowActions(stores: WindowStores) {
  return {
    async setTitle(title: string) {
      if (typeof window === 'undefined' || !get(craft)) return
      await windowManager.setTitle(title)
    },

    async setSize(width: number, height: number) {
      if (typeof window === 'undefined' || !get(craft)) return
      await windowManager.setSize(width, height)
    },

    async setPosition(x: number, y: number) {
      if (typeof window === 'undefined' || !get(craft)) return
      await windowManager.setPosition(x, y)
    },

    async maximize() {
      if (typeof window === 'undefined' || !get(craft)) return
      await windowManager.maximize()
      stores.isMaximized.set(true)
      stores.isMinimized.set(false)
    },

    async minimize() {
      if (typeof window === 'undefined' || !get(craft)) return
      await windowManager.minimize()
      stores.isMinimized.set(true)
    },

    async restore() {
      if (typeof window === 'undefined' || !get(craft)) return
      await windowManager.current.restore()
      stores.isMaximized.set(false)
      stores.isMinimized.set(false)
    },

    async toggleFullscreen() {
      if (typeof window === 'undefined' || !get(craft)) return
      await windowManager.toggleFullscreen()
      stores.isFullscreen.update(v => !v)
    },

    async center() {
      if (typeof window === 'undefined' || !get(craft)) return
      await windowManager.center()
    },

    async setAlwaysOnTop(alwaysOnTop: boolean) {
      if (typeof window === 'undefined' || !get(craft)) return
      await windowManager.setAlwaysOnTop(alwaysOnTop)
    },

    async close() {
      if (typeof window === 'undefined' || !get(craft)) return
      await windowManager.close()
    },
  }
}

export const windowActions = /*#__PURE__*/ createWindowActions({
  isFullscreen,
  isMaximized,
  isMinimized,
})
