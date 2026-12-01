/**
 * Craft Global Shortcuts API
 *
 * Register OS-level keyboard shortcuts that fire even when your Craft window
 * is not focused, inspect active registrations, and handle conflicts cleanly.
 *
 * @module craft-native/api/shortcuts
 */

import { getBridge } from '../bridge/core.js'

/**
 * Extra options when registering a global shortcut.
 */
export interface ShortcutOptions {
  /** Whether the shortcut starts enabled (default true) */
  enabled?: boolean
  /** Optional human-readable description */
  description?: string
}

/**
 * Registered shortcut descriptor returned by {@link listShortcuts}.
 */
export interface ShortcutInfo {
  id: string
  accelerator: string
  enabled?: boolean
}

/**
 * Event payload dispatched when a global shortcut is triggered.
 */
export interface ShortcutEvent {
  id?: string
  accelerator?: string
}

/**
 * Event payload dispatched when a shortcut registration fails (e.g. taken by OS).
 */
export interface ShortcutErrorEvent {
  id?: string
  accelerator?: string
  code?: string
  message?: string
}

interface NativeShortcutsBridge {
  register?: (id: string, accelerator: string, opts?: ShortcutOptions) => Promise<void>
  unregister?: (id: string) => Promise<void>
  unregisterAll?: () => Promise<void>
  enable?: (id: string) => Promise<void>
  disable?: (id: string) => Promise<void>
  isRegistered?: (id: string) => Promise<boolean>
  list?: () => Promise<ShortcutInfo[]>
  on?: (cb: (event: ShortcutEvent) => void) => () => void
  onError?: (cb: (event: ShortcutErrorEvent) => void) => () => void
}

function getNativeShortcuts(): NativeShortcutsBridge | null {
  if (typeof window !== 'undefined' && (window as any).craft?.shortcuts) {
    return (window as any).craft.shortcuts as NativeShortcutsBridge
  }
  return null
}

/**
 * Register a global shortcut under a stable `id` and key `accelerator`
 * (e.g. `'CmdOrCtrl+Shift+Space'`).
 */
export async function register(id: string, accelerator: string, options?: ShortcutOptions): Promise<void> {
  const native = getNativeShortcuts()
  if (native?.register) {
    await native.register(id, accelerator, options)
    return
  }
  await getBridge().request('shortcuts.register', { id, accelerator, ...(options ?? {}) })
}

/**
 * Unregister a previously registered global shortcut by `id`.
 */
export async function unregister(id: string): Promise<void> {
  const native = getNativeShortcuts()
  if (native?.unregister) {
    await native.unregister(id)
    return
  }
  await getBridge().request('shortcuts.unregister', { id })
}

/**
 * Unregister every global shortcut owned by this app.
 */
export async function unregisterAll(): Promise<void> {
  const native = getNativeShortcuts()
  if (native?.unregisterAll) {
    await native.unregisterAll()
    return
  }
  await getBridge().request('shortcuts.unregisterAll')
}

/**
 * Re-enable a disabled shortcut by `id`.
 */
export async function enable(id: string): Promise<void> {
  const native = getNativeShortcuts()
  if (native?.enable) {
    await native.enable(id)
    return
  }
  await getBridge().request('shortcuts.enable', { id })
}

/**
 * Temporarily disable a registered shortcut without unregistering it.
 */
export async function disable(id: string): Promise<void> {
  const native = getNativeShortcuts()
  if (native?.disable) {
    await native.disable(id)
    return
  }
  await getBridge().request('shortcuts.disable', { id })
}

/**
 * Check whether a shortcut `id` is currently registered.
 */
export async function isRegistered(id: string): Promise<boolean> {
  const native = getNativeShortcuts()
  if (native?.isRegistered) {
    return Boolean(await native.isRegistered(id))
  }
  const res = await getBridge().request<{ id: string }, { value?: boolean } | boolean>('shortcuts.isRegistered', { id })
  return typeof res === 'boolean' ? res : Boolean(res?.value)
}

/**
 * List all shortcuts currently registered with the native host.
 */
export async function list(): Promise<ShortcutInfo[]> {
  const native = getNativeShortcuts()
  if (native?.list) {
    const items = await native.list()
    return Array.isArray(items) ? items : []
  }
  const res = await getBridge().request<undefined, { shortcuts?: ShortcutInfo[] } | ShortcutInfo[]>('shortcuts.list')
  return Array.isArray(res) ? res : (Array.isArray(res?.shortcuts) ? res.shortcuts : [])
}

/**
 * Subscribe to all global shortcut trigger events.
 * Returns an unsubscribe function.
 */
export function on(callback: (event: ShortcutEvent) => void): () => void {
  const native = getNativeShortcuts()
  if (native?.on) {
    return native.on(callback)
  }
  if (typeof window === 'undefined') {
    return () => {}
  }
  const handler = (event: Event): void => {
    callback((event as CustomEvent<ShortcutEvent>).detail ?? {})
  }
  window.addEventListener('craft:shortcut', handler)
  return () => window.removeEventListener('craft:shortcut', handler)
}

/**
 * Subscribe to shortcut registration errors (for example, when another app
 * or the OS already holds the requested key combination).
 */
export function onError(callback: (event: ShortcutErrorEvent) => void): () => void {
  const native = getNativeShortcuts()
  if (native?.onError) {
    return native.onError(callback)
  }
  if (typeof window === 'undefined') {
    return () => {}
  }
  const handler = (event: Event): void => {
    callback((event as CustomEvent<ShortcutErrorEvent>).detail ?? {})
  }
  window.addEventListener('craft:shortcut:error', handler)
  return () => window.removeEventListener('craft:shortcut:error', handler)
}

/**
 * High-level ergonomic helper: register a shortcut and attach a scoped handler
 * in one call. Returns an async disposer that unsubscribes and unregisters.
 */
export async function bind(
  id: string,
  accelerator: string,
  handler: (event: ShortcutEvent) => void,
  options?: ShortcutOptions,
): Promise<() => Promise<void>> {
  const off = on((event) => {
    if (event.id === id || (!event.id && event.accelerator === accelerator)) {
      handler(event)
    }
  })
  try {
    await register(id, accelerator, options)
  }
  catch (err) {
    off()
    throw err
  }
  let released = false
  return async () => {
    if (released) return
    released = true
    off()
    await unregister(id)
  }
}

export interface ShortcutsAPI {
  register: typeof register
  unregister: typeof unregister
  unregisterAll: typeof unregisterAll
  enable: typeof enable
  disable: typeof disable
  isRegistered: typeof isRegistered
  list: typeof list
  on: typeof on
  onError: typeof onError
  bind: typeof bind
}

export const shortcuts: ShortcutsAPI = {
  register,
  unregister,
  unregisterAll,
  enable,
  disable,
  isRegistered,
  list,
  on,
  onError,
  bind,
}

export default shortcuts
