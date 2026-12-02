import { readable } from 'svelte/store'
import type { Readable } from 'svelte/store'
import { fetchPlatformInfo } from '../craft-bridge.js'
import { craft } from './craft.js'

/**
 * Create a lazy, SSR-safe readable platform store.
 * Only subscribes to `craft` while active subscribers exist and tears down cleanly.
 */
export function createPlatformStore(): Readable<{ platform: string; version: string } | null> {
  return readable<{ platform: string; version: string } | null>(null, (set) => {
    if (typeof window === 'undefined') {
      return () => {}
    }

    let active = true
    const unsubscribe = craft.subscribe((_$craft) => {
      if (!_$craft) return
      fetchPlatformInfo(_$craft)
        .then((info) => {
          if (active) set(info)
        })
        .catch(() => {})
    })

    return () => {
      active = false
      unsubscribe()
    }
  })
}

export const platform: Readable<{ platform: string; version: string } | null> = /*#__PURE__*/ createPlatformStore()
