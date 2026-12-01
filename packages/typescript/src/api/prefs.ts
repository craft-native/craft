/**
 * Craft Native Preferences & Settings API
 *
 * Typed scalar preferences backed by native OS preferences (`CFPreferences` on
 * macOS) with JSON helpers and automatic `localStorage` fallback in standard
 * web browsers, plus the `Cmd+,` native settings trigger (`settings.onOpen`).
 *
 * @module craft-native/api/prefs
 */

import { getBridge } from '../bridge/core.js'

/**
 * Scalar value types supported natively by Craft preferences.
 */
export type PrefsValue = string | number | boolean

/**
 * Metadata about the backing native preferences domain.
 */
export interface PrefsInfo {
  domain?: string
  command?: string
  [key: string]: unknown
}

/**
 * Event payload delivered when the user opens Settings (e.g. `Cmd+,`).
 */
export interface SettingsOpenEvent {
  source?: string
}

interface NativePrefsBridge {
  get?: (key: string, fallback?: PrefsValue) => Promise<PrefsValue | undefined>
  set?: (key: string, value: PrefsValue) => Promise<void>
  delete?: (key: string) => Promise<boolean>
  clear?: () => Promise<number>
  keys?: () => Promise<string[]>
  info?: () => Promise<PrefsInfo>
}

interface NativeSettingsBridge {
  onOpen?: (cb: (event: SettingsOpenEvent) => void) => () => void
  open?: (source?: string) => Promise<void>
}

const WEB_PREFIX = 'craft:prefs:'

function getNativePrefs(): NativePrefsBridge | null {
  if (typeof window !== 'undefined' && (window as any).craft?.prefs) {
    return (window as any).craft.prefs as NativePrefsBridge
  }
  return null
}

function getNativeSettings(): NativeSettingsBridge | null {
  if (typeof window !== 'undefined' && (window as any).craft?.settings) {
    return (window as any).craft.settings as NativeSettingsBridge
  }
  return null
}

function hasCraft(): boolean {
  return typeof window !== 'undefined' && Boolean((window as any).craft)
}

function getLocalStorage(): Storage | null {
  try {
    if (typeof globalThis !== 'undefined' && 'localStorage' in globalThis && globalThis.localStorage) {
      return globalThis.localStorage
    }
  }
  catch {
    // Ignore storage access errors in restricted contexts.
  }
  return null
}

/**
 * Read a scalar preference by key, returning `fallback` when missing or when
 * the stored type does not match `fallback`.
 */
export async function getPref(key: string, fallback: string): Promise<string>
export async function getPref(key: string, fallback: number): Promise<number>
export async function getPref(key: string, fallback: boolean): Promise<boolean>
export async function getPref<T extends PrefsValue = PrefsValue>(key: string): Promise<T | undefined>
export async function getPref<T extends PrefsValue = PrefsValue>(key: string, fallback?: T): Promise<T | undefined>
export async function getPref<T extends PrefsValue = PrefsValue>(key: string, fallback?: T): Promise<T | undefined> {
  const native = getNativePrefs()
  if (native?.get) {
    const value = await native.get(key, fallback)
    return (value === undefined ? fallback : value) as T | undefined
  }

  if (hasCraft()) {
    const res = await getBridge().request<{ k: string }, { t?: string; s?: string; i?: number; n?: number; b?: boolean }>('prefs.prefs:get', { k: key })
    if (!res || res.t === 'none') return fallback
    let value: PrefsValue | undefined
    if (res.t === 's') value = res.s
    else if (res.t === 'i') value = res.i
    else if (res.t === 'd') value = res.n
    else if (res.t === 'b') value = Boolean(res.b)
    if (value === undefined) return fallback
    if (fallback !== undefined && typeof value !== typeof fallback) return fallback
    return value as T
  }

  const storage = getLocalStorage()
  if (storage) {
    const raw = storage.getItem(`${WEB_PREFIX}${key}`)
    if (raw === null) return fallback
    try {
      const parsed = JSON.parse(raw) as unknown
      if (typeof parsed === 'string' || typeof parsed === 'number' || typeof parsed === 'boolean') {
        if (fallback !== undefined && typeof parsed !== typeof fallback) return fallback
        return parsed as T
      }
    }
    catch {
      // Fall through to fallback
    }
  }

  return fallback
}

/**
 * Persist a scalar preference (`string`, `number`, or `boolean`).
 */
export async function setPref(key: string, value: PrefsValue): Promise<void> {
  const native = getNativePrefs()
  if (native?.set) {
    await native.set(key, value)
    return
  }

  if (hasCraft()) {
    await getBridge().request('prefs.prefs:set', { k: key, v: value })
    return
  }

  const storage = getLocalStorage()
  if (storage) {
    storage.setItem(`${WEB_PREFIX}${key}`, JSON.stringify(value))
  }
}

/**
 * Delete a preference by key. Returns `true` if the key previously existed.
 */
export async function deletePref(key: string): Promise<boolean> {
  const native = getNativePrefs()
  if (native?.delete) {
    return Boolean(await native.delete(key))
  }

  if (hasCraft()) {
    const res = await getBridge().request<{ k: string }, { existed?: boolean }>('prefs.prefs:delete', { k: key })
    return Boolean(res?.existed)
  }

  const storage = getLocalStorage()
  if (storage) {
    const full = `${WEB_PREFIX}${key}`
    const existed = storage.getItem(full) !== null
    storage.removeItem(full)
    return existed
  }

  return false
}

/**
 * Return `true` when a preference key currently exists.
 */
export async function hasPref(key: string): Promise<boolean> {
  const value = await getPref(key)
  return value !== undefined
}

/**
 * List all preference keys stored for this app.
 */
export async function listPrefKeys(): Promise<string[]> {
  const native = getNativePrefs()
  if (native?.keys) {
    const list = await native.keys()
    return Array.isArray(list) ? list : []
  }

  if (hasCraft()) {
    const res = await getBridge().request<undefined, { keys?: string[] }>('prefs.prefs:keys')
    return Array.isArray(res?.keys) ? res.keys : []
  }

  const storage = getLocalStorage()
  if (storage) {
    const result: string[] = []
    for (let i = 0; i < storage.length; i++) {
      const key = storage.key(i)
      if (key && key.startsWith(WEB_PREFIX)) {
        result.push(key.slice(WEB_PREFIX.length))
      }
    }
    return result
  }

  return []
}

/**
 * Clear all preferences stored for this app. Returns the count removed.
 */
export async function clearPrefs(): Promise<number> {
  const native = getNativePrefs()
  if (native?.clear) {
    return Number(await native.clear()) || 0
  }

  if (hasCraft()) {
    const res = await getBridge().request<undefined, { removed?: number }>('prefs.prefs:clear')
    return Number(res?.removed) || 0
  }

  const storage = getLocalStorage()
  if (storage) {
    const keys = await listPrefKeys()
    for (const k of keys) storage.removeItem(`${WEB_PREFIX}${k}`)
    return keys.length
  }

  return 0
}

/**
 * Return metadata describing the backing native preferences domain.
 */
export async function getPrefsInfo(): Promise<PrefsInfo> {
  const native = getNativePrefs()
  if (native?.info) {
    return (await native.info()) ?? {}
  }

  if (hasCraft()) {
    return (await getBridge().request<undefined, PrefsInfo>('prefs.prefs:info')) ?? {}
  }

  return { domain: 'localStorage' }
}

/**
 * Convenience helper to read a JSON-serialized preference safely.
 */
export async function getPrefJson<T>(key: string, fallback: T): Promise<T> {
  const raw = await getPref<string>(key)
  if (typeof raw !== 'string') return fallback
  try {
    return JSON.parse(raw) as T
  }
  catch {
    return fallback
  }
}

/**
 * Convenience helper to serialize a structured value as JSON into preferences.
 */
export async function setPrefJson(key: string, value: unknown): Promise<void> {
  await setPref(key, JSON.stringify(value))
}

/**
 * Subscribe to native Settings open events (such as `Cmd+,` on macOS).
 * Returns an unsubscribe function.
 */
export function onSettingsOpen(callback: (event: SettingsOpenEvent) => void): () => void {
  const native = getNativeSettings()
  if (native?.onOpen) {
    return native.onOpen(callback)
  }
  if (typeof window === 'undefined') {
    return () => {}
  }
  const handler = (event: Event): void => {
    callback((event as CustomEvent<SettingsOpenEvent>).detail ?? {})
  }
  window.addEventListener('craft:settings:open', handler)
  return () => window.removeEventListener('craft:settings:open', handler)
}

/**
 * Programmatically trigger the app's settings listener (e.g. from a toolbar button).
 */
export async function openSettings(source: string = 'app'): Promise<void> {
  const native = getNativeSettings()
  if (native?.open) {
    await native.open(source)
    return
  }
  if (typeof window !== 'undefined' && typeof CustomEvent === 'function') {
    window.dispatchEvent(new CustomEvent('craft:settings:open', { detail: { source } }))
  }
}

export interface PrefsAPI {
  get: typeof getPref
  set: typeof setPref
  delete: typeof deletePref
  has: typeof hasPref
  keys: typeof listPrefKeys
  clear: typeof clearPrefs
  info: typeof getPrefsInfo
  getJson: typeof getPrefJson
  setJson: typeof setPrefJson
}

export const prefs: PrefsAPI = {
  get: getPref,
  set: setPref,
  delete: deletePref,
  has: hasPref,
  keys: listPrefKeys,
  clear: clearPrefs,
  info: getPrefsInfo,
  getJson: getPrefJson,
  setJson: setPrefJson,
}

export interface SettingsAPI {
  onOpen: typeof onSettingsOpen
  open: typeof openSettings
}

export const settings: SettingsAPI = {
  onOpen: onSettingsOpen,
  open: openSettings,
}

export default prefs
