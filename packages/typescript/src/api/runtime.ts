/**
 * Craft Runtime & Capability Detection API
 *
 * Inspect whether your JS/TS code is running inside a Craft native host
 * (macOS, Linux, Windows, iOS, or Android), wait for the native bridge to be
 * ready, query the live capability manifest, and invoke bridge actions directly.
 *
 * @module craft-native/api/runtime
 */

import { getBridge } from '../bridge/core.js'

/**
 * Capability status for a single native action or namespace.
 */
export type CapabilityStatus = 'available' | 'declared' | 'unavailable' | 'unrouted' | 'undeclared'

/**
 * Action-level capability descriptor returned by `window.craft.capabilities()`.
 */
export interface CapabilityActionInfo {
  status: CapabilityStatus
  reason?: string
}

/**
 * Namespace-level capability descriptor returned by `window.craft.capabilities()`.
 */
export interface CapabilityNamespaceInfo {
  status: CapabilityStatus
  reason?: string
  actions?: Record<string, CapabilityActionInfo>
}

/**
 * Complete runtime capability manifest reported by the host binary.
 */
export interface CapabilitiesManifest {
  namespaces: Record<string, CapabilityNamespaceInfo>
  channels?: Record<string, 'live' | 'unknown'>
  platform?: string
  version?: string
}

/**
 * Detected host environment.
 */
export type CraftHostPlatform = 'macos' | 'windows' | 'linux' | 'ios' | 'android' | 'web'

function getCraftGlobal(): Record<string, any> | null {
  if (typeof window !== 'undefined' && (window as any).craft && typeof (window as any).craft === 'object') {
    return (window as any).craft as Record<string, any>
  }
  const g = globalThis as Record<string, any>
  if (g.craft && typeof g.craft === 'object') {
    return g.craft as Record<string, any>
  }
  return null
}

/**
 * Return true when running inside a Craft native host (desktop or mobile).
 */
export function isCraft(): boolean {
  return getCraftGlobal() !== null
}

/**
 * Detect the current Craft host platform, falling back to `'web'` in browsers.
 */
export function getHostPlatform(): CraftHostPlatform {
  const craft = getCraftGlobal()
  const raw = typeof craft?.getPlatform === 'function'
    ? String(craft.getPlatform() || '')
    : typeof craft?.platform === 'string'
      ? craft.platform
      : ''

  const normalized = raw.toLowerCase()
  if (normalized === 'darwin' || normalized === 'macos') return 'macos'
  if (normalized === 'win32' || normalized === 'windows') return 'windows'
  if (normalized === 'linux') return 'linux'
  if (normalized === 'ios') return 'ios'
  if (normalized === 'android') return 'android'

  if (!craft) return 'web'

  if (typeof navigator !== 'undefined') {
    const ua = navigator.userAgent.toLowerCase()
    if (ua.includes('iphone') || ua.includes('ipad')) return 'ios'
    if (ua.includes('android')) return 'android'
    if (ua.includes('mac')) return 'macos'
    if (ua.includes('win')) return 'windows'
    if (ua.includes('linux')) return 'linux'
  }
  return 'web'
}

/**
 * Fetch the host's live capability manifest.
 * Returns `null` when running outside Craft or on an older host without
 * capability introspection.
 */
export async function getCapabilities(): Promise<CapabilitiesManifest | null> {
  const craft = getCraftGlobal()
  if (!craft) return null
  if (typeof craft.capabilities === 'function') {
    try {
      return await craft.capabilities()
    }
    catch {
      return null
    }
  }
  return null
}

/**
 * Return the most recently fetched capability manifest synchronously, or `null`
 * if {@link getCapabilities} has not completed yet.
 */
export function getCapabilitiesSync(): CapabilitiesManifest | null {
  const craft = getCraftGlobal()
  if (typeof craft?.capabilitiesSync === 'function') {
    return craft.capabilitiesSync() ?? null
  }
  if (typeof window !== 'undefined' && (window as any).__craftCapabilities) {
    return (window as any).__craftCapabilities as CapabilitiesManifest
  }
  return null
}

/**
 * Check whether a capability path (e.g. `'fs'`, `'fs.watch'`, `'updater'`) is
 * supported by the current host.
 *
 * Follows the host bridge's fail-open semantics inside Craft (returns `true`
 * for undeclared namespaces and `false` for explicitly unavailable/unrouted
 * ones), and returns `false` outside Craft.
 */
export function supports(path: string): boolean {
  const craft = getCraftGlobal()
  if (!craft) return false
  if (typeof craft.supports === 'function') {
    return Boolean(craft.supports(path))
  }
  const [ns] = path.split('.')
  return Boolean(ns && ns in craft)
}

/**
 * Register a callback to run once the Craft bridge is ready.
 * Invokes immediately (on a microtask) when the bridge is already available.
 * Returns an unsubscribe function.
 */
export function onReady(callback: () => void): () => void {
  if (isCraft()) {
    queueMicrotask(callback)
    return () => {}
  }
  if (typeof window === 'undefined') {
    return () => {}
  }
  let called = false
  const handler = (): void => {
    if (called) return
    called = true
    window.removeEventListener('craft:ready', handler)
    callback()
  }
  window.addEventListener('craft:ready', handler)
  return () => {
    called = true
    window.removeEventListener('craft:ready', handler)
  }
}

/**
 * Wait until the Craft bridge is ready, resolving to `true` when ready or
 * `false` if `timeoutMs` elapses (e.g. when running in a standard browser).
 */
export function waitForReady(timeoutMs: number = 3000): Promise<boolean> {
  if (isCraft()) return Promise.resolve(true)
  if (typeof window === 'undefined') return Promise.resolve(false)

  return new Promise<boolean>((resolve) => {
    let settled = false
    const timer = setTimeout(() => {
      if (settled) return
      settled = true
      off()
      resolve(isCraft())
    }, Math.max(0, timeoutMs))

    const off = onReady(() => {
      if (settled) return
      settled = true
      clearTimeout(timer)
      resolve(true)
    })
  })
}

/**
 * Invoke any dotted native bridge method (e.g. `'fs.stat'`, `'screen.getDisplays'`).
 */
export async function invoke<T = unknown>(method: string, params?: unknown): Promise<T> {
  const craft = getCraftGlobal()
  if (typeof craft?.invoke === 'function') {
    return craft.invoke(method, params) as Promise<T>
  }
  return getBridge().request<unknown, T>(method, params)
}

export interface RuntimeAPI {
  isCraft: typeof isCraft
  getHostPlatform: typeof getHostPlatform
  getCapabilities: typeof getCapabilities
  getCapabilitiesSync: typeof getCapabilitiesSync
  supports: typeof supports
  onReady: typeof onReady
  waitForReady: typeof waitForReady
  invoke: typeof invoke
}

export const runtime: RuntimeAPI = {
  isCraft,
  getHostPlatform,
  getCapabilities,
  getCapabilitiesSync,
  supports,
  onReady,
  waitForReady,
  invoke,
}

export default runtime
