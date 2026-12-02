import { derived, readable } from 'svelte/store'
import type { Readable } from 'svelte/store'
import type { CraftBindingsAPI as CraftAPI } from 'craft-native'
import { getCraftGlobal, subscribeCraftReady } from '../craft-bridge.js'

/**
 * Create a lazy, SSR-safe readable Craft store.
 * Attaches a shared `craft:ready` listener only while subscribed, with zero
 * polling intervals and zero work at module import time.
 */
export function createCraftStore(): Readable<CraftAPI | null> {
  return readable<CraftAPI | null>(null, (set) => {
    if (typeof window === 'undefined') {
      return () => {}
    }

    const current = getCraftGlobal()
    if (current) {
      set(current)
      return () => {}
    }

    let unsubscribe: (() => void) | null = null
    unsubscribe = subscribeCraftReady(() => {
      const api = getCraftGlobal()
      if (api) {
        set(api)
        unsubscribe?.()
        unsubscribe = null
      }
    })

    return () => {
      unsubscribe?.()
      unsubscribe = null
    }
  })
}

export const craft: Readable<CraftAPI | null> = /*#__PURE__*/ createCraftStore()
export const isReady: Readable<boolean> = /*#__PURE__*/ derived(craft, _$craft => _$craft !== null)
