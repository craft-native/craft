import type { CraftBindingsAPI as CraftAPI } from 'craft-native'
import { app } from 'craft-native/client'
import { device, haptics, permissions } from 'craft-native/mobile'
import { notifications } from 'craft-native/notifications'
import { runtime, type CapabilitiesManifest } from 'craft-native/runtime'

export interface PlatformInfo {
  platform: string
  version: string
}

export interface DeviceInfoResult {
  platform: string
  model: string
  os_version: string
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
 * Zero polling timers, zero listeners when subscriber count is 0, SSR-safe.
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

export function getCachedPlatform(craft: CraftAPI | null): PlatformInfo | null {
  if (!craft || typeof craft !== 'object') return null
  return platformValueCache.get(craft) ?? null
}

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

const deviceValueCache = new WeakMap<object, DeviceInfoResult>()
const devicePromiseCache = new WeakMap<object, Promise<DeviceInfoResult>>()

export function getCachedDeviceInfo(craft: CraftAPI | null): DeviceInfoResult | null {
  if (!craft || typeof craft !== 'object') return null
  return deviceValueCache.get(craft) ?? null
}

export function fetchDeviceInfo(craft: CraftAPI): Promise<DeviceInfoResult> {
  const cached = deviceValueCache.get(craft)
  if (cached) return Promise.resolve(cached)

  const inFlight = devicePromiseCache.get(craft)
  if (inFlight) return inFlight

  const promise = (async (): Promise<DeviceInfoResult> => {
    const raw = craft as unknown as Record<string, unknown>
    if (typeof raw.getDeviceInfo === 'function') {
      const res = await (raw.getDeviceInfo as () => Promise<DeviceInfoResult>)()
      deviceValueCache.set(craft, res)
      return res
    }

    const info = await device.getInfo()
    const normalized: DeviceInfoResult = {
      platform: info.platform,
      model: info.model,
      os_version: info.osVersion,
    }
    deviceValueCache.set(craft, normalized)
    return normalized
  })()

  devicePromiseCache.set(craft, promise)
  promise.catch(() => {
    devicePromiseCache.delete(craft)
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
    // Feedback: an app built with haptics off plays nothing, the same as
    // Craft not being ready. Any other failure still reaches the caller.
    if ((error as { code?: string } | null)?.code !== 'CAPABILITY_DISABLED') throw error
  }
}

export async function requestCraftPermission(
  craft: CraftAPI | null,
  permission: string,
): Promise<{ granted: boolean; message: string }> {
  const raw = craft as unknown as Record<string, unknown> | null
  if (raw && typeof raw.requestPermission === 'function') {
    const result = await (raw.requestPermission as (perm: string) => Promise<{ granted: boolean; message?: string }>)(permission)
    return {
      granted: Boolean(result?.granted),
      message: result?.message ?? (result?.granted ? 'granted' : 'denied'),
    }
  }

  const status = permission === 'notifications'
    ? await notifications.requestPermission()
    : await permissions.request(permission as Parameters<typeof permissions.request>[0])

  return {
    granted: status === 'granted',
    message: status,
  }
}

export function subscribeCraftEvent(
  craft: CraftAPI | null,
  event: string,
  callback: (...args: any[]) => void,
): () => void {
  const raw = craft as unknown as Record<string, unknown> | null
  if (raw && typeof raw.on === 'function' && typeof raw.off === 'function') {
    ;(raw.on as (ev: string, cb: (...args: any[]) => void) => void)(event, callback)
    return () => {
      ;(raw.off as (ev: string, cb: (...args: any[]) => void) => void)(event, callback)
    }
  }

  if (typeof window === 'undefined') {
    return () => {}
  }

  const domHandler: EventListener = (ev: Event) => {
    const detail = (ev as CustomEvent).detail
    callback(detail !== undefined ? detail : ev)
  }
  window.addEventListener(event, domHandler)
  return () => {
    window.removeEventListener(event, domHandler)
  }
}

export function evaluateCapabilitySupport(
  manifest: CapabilitiesManifest | null,
  path: string,
): boolean {
  if (manifest?.namespaces) {
    const [ns, action] = path.split('.')
    const nsInfo = ns ? manifest.namespaces[ns] : undefined
    if (nsInfo) {
      if (action && nsInfo.actions && action in nsInfo.actions) {
        const status = nsInfo.actions[action].status
        return status === 'available' || status === 'declared'
      }
      if (nsInfo.status === 'unavailable' || nsInfo.status === 'unrouted') {
        return false
      }
      if (nsInfo.status === 'available' || nsInfo.status === 'declared') {
        return true
      }
    }
  }
  return runtime.supports(path)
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
