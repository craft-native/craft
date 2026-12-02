import type { CraftBindingsAPI as CraftAPI } from 'craft-native'
import { app } from 'craft-native/client'
import { haptics } from 'craft-native/mobile'
import { notifications } from 'craft-native/notifications'
import { runtime } from 'craft-native/runtime'

export interface PlatformInfo {
  platform: string
  version: string
}

type ReadyListener = () => void

const readyListeners = new Set<ReadyListener>()
let readyDomAttached = false

function handleCraftReadyEvent(): void {
  for (const listener of [...readyListeners]) {
    listener()
  }
}

/**
 * Shared, lazy, subscriber-counted `craft:ready` listener.
 * Zero polling timers, zero listeners at module import time, SSR-safe.
 */
export function subscribeCraftReady(listener: ReadyListener): () => void {
  if (typeof window === 'undefined' || window.craft) {
    return () => {}
  }

  readyListeners.add(listener)
  if (!readyDomAttached) {
    readyDomAttached = true
    window.addEventListener('craft:ready', handleCraftReadyEvent)
  }

  return () => {
    readyListeners.delete(listener)
    if (readyListeners.size === 0 && readyDomAttached) {
      readyDomAttached = false
      window.removeEventListener('craft:ready', handleCraftReadyEvent)
    }
  }
}

export function getCraftGlobal(): CraftAPI | null {
  if (typeof window !== 'undefined' && window.craft) {
    return window.craft as unknown as CraftAPI
  }
  return null
}

const platformValueCache = new WeakMap<object, PlatformInfo>()
const platformPromiseCache = new WeakMap<object, Promise<PlatformInfo>>()

export function fetchPlatformInfo(craft: CraftAPI): Promise<PlatformInfo> {
  const cached = platformValueCache.get(craft)
  if (cached) return Promise.resolve(cached)

  const inFlight = platformPromiseCache.get(craft)
  if (inFlight) return inFlight

  const promise = (async (): Promise<PlatformInfo> => {
    const raw = craft as unknown as Record<string, unknown>
    if (typeof raw.getPlatform === 'function') {
      const res = await (raw.getPlatform as () => Promise<unknown> | unknown)()
      if (res && typeof res === 'object' && typeof (res as { platform?: unknown }).platform === 'string') {
        const info: PlatformInfo = {
          platform: (res as { platform: string }).platform,
          version: String((res as { version?: unknown }).version ?? ''),
        }
        platformValueCache.set(craft, info)
        return info
      }
      if (typeof res === 'string') {
        const info: PlatformInfo = { platform: res, version: '' }
        platformValueCache.set(craft, info)
        return info
      }
    }

    const hostPlatform = runtime.getHostPlatform()
    let version = ''
    try {
      const caps = runtime.getCapabilitiesSync() ?? await runtime.getCapabilities()
      if (caps?.version) version = caps.version
    }
    catch {
      // Ignore capability query failures
    }
    if (!version) {
      try {
        version = await app.getVersion()
      }
      catch {
        // Fallback when app.getVersion is unavailable
      }
    }

    const info: PlatformInfo = { platform: hostPlatform, version }
    platformValueCache.set(craft, info)
    return info
  })()

  platformPromiseCache.set(craft, promise)
  promise.catch(() => {
    platformPromiseCache.delete(craft)
  })
  return promise
}

export async function showCraftToast(
  craft: CraftAPI | null,
  message: string,
  duration: 'short' | 'long' = 'short',
): Promise<void> {
  const raw = craft as unknown as Record<string, unknown> | null
  if (raw && typeof raw.showToast === 'function') {
    await (raw.showToast as (msg: string, dur: 'short' | 'long') => Promise<void>)(message, duration)
    return
  }
  await notifications.show({ title: message })
}

export async function triggerCraftHaptic(
  craft: CraftAPI | null,
  type: string = 'selection',
): Promise<void> {
  try {
    const raw = craft as unknown as Record<string, unknown> | null
    if (raw && typeof raw.haptic === 'function') {
      await (raw.haptic as (style: string) => Promise<unknown>)(type)
      return
    }
    if (type === 'selection') {
      await haptics.selection()
    }
    else if (type === 'success' || type === 'warning' || type === 'error') {
      await haptics.notification(type)
    }
    else if (type === 'light' || type === 'medium' || type === 'heavy' || type === 'soft' || type === 'rigid') {
      await haptics.impact(type)
    }
    else {
      await haptics.impact('medium')
    }
  }
  catch (error) {
    // Feedback: an app built with haptics off plays nothing on click, rather
    // than an unhandled rejection. Any other failure still surfaces.
    if ((error as { code?: string } | null)?.code !== 'CAPABILITY_DISABLED') throw error
  }
}

export function stripFunctionProps(obj: Record<string, unknown>): Record<string, unknown> {
  const clean: Record<string, unknown> = {}
  for (const [key, value] of Object.entries(obj)) {
    if (typeof value !== 'function') {
      clean[key] = value
    }
  }
  return clean
}
