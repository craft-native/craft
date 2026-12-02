import { writable, get } from 'svelte/store'
import type { Writable } from 'svelte/store'
import { windowManager } from 'craft-native/client'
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

/**
 * Create isolated per-request / per-component window state stores (SSR-safe).
 */
export function createWindowStores() {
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

export const isFullscreen: Writable<boolean> = createWindowEventStore(false, [
  { name: 'craft:window:enter-fullscreen', value: true },
  { name: 'craft:window:leave-fullscreen', value: false },
])

export const isMaximized: Writable<boolean> = createWindowEventStore(false, [
  { name: 'craft:window:maximize', value: true },
  { name: 'craft:window:unmaximize', value: false },
  { name: 'craft:window:restore', value: false },
])

export const isMinimized: Writable<boolean> = createWindowEventStore(false, [
  { name: 'craft:window:minimize', value: true },
  { name: 'craft:window:restore', value: false },
  { name: 'craft:window:maximize', value: false },
])

export const windowActions = {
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
    isMaximized.set(true)
    isMinimized.set(false)
  },

  async minimize() {
    if (typeof window === 'undefined' || !get(craft)) return
    await windowManager.minimize()
    isMinimized.set(true)
  },

  async restore() {
    if (typeof window === 'undefined' || !get(craft)) return
    await windowManager.current.restore()
    isMaximized.set(false)
    isMinimized.set(false)
  },

  async toggleFullscreen() {
    if (typeof window === 'undefined' || !get(craft)) return
    await windowManager.toggleFullscreen()
    isFullscreen.update(v => !v)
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
