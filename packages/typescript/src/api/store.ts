/**
 * Reactive Persisted Native Store with Cross-Window Sync
 *
 * Lightweight, synchronous-read state container designed for multi-window
 * desktop apps (main window, settings window, menubar popover) and mobile/tablet
 * apps running in Craft webviews:
 *
 * - Synchronous `get()`, `set()`, `update()`, `patch()`, and `reset()`
 * - Selector subscriptions (`select`) that only fire when the selected slice changes
 * - Debounced persistence with schema `version` + `migrate` support
 * - Automatic flush on `pagehide`, `beforeunload`, and `visibilitychange` (hidden)
 *   so mobile backgrounding or desktop window close never drops state
 * - Live cross-window sync via the `storage` event without write loops
 * - Zero `node:*` imports; 100% browser- and SSR-safe
 *
 * @module @craft/api/store
 */

export interface NativeStoreStorage {
  getItem(key: string): string | null
  setItem(key: string, value: string): void
  removeItem?(key: string): void
}

export interface NativeStoreOptions<T> {
  /** Storage key used for persistence and cross-window sync */
  key: string
  /** Initial state value (or factory function returning a fresh initial value) */
  initial: T | (() => T)
  /** Custom storage backend (defaults to `localStorage` when available) */
  storage?: NativeStoreStorage | null
  /** Debounce window in ms for persistence writes (default: 50; 0 = immediate) */
  debounceMs?: number
  /** Sync mutations across Craft windows via `storage` events (default: true) */
  crossTab?: boolean
  /** Schema version for persisted payloads (default: 1) */
  version?: number
  /** Upgrade persisted payloads from older schema versions */
  migrate?: (persisted: unknown, fromVersion: number) => T
  /** Custom serializer (defaults to `JSON.stringify`) */
  serialize?: (value: unknown) => string
  /** Custom deserializer (defaults to `JSON.parse`) */
  deserialize?: (raw: string) => unknown
  /** Error handler for storage quota or serialization errors */
  onError?: (error: unknown) => void
}

export type StoreListener<T> = (state: T, prev: T) => void

export interface NativeStore<T> {
  /** Storage key */
  readonly key: string
  /** Read current state synchronously */
  get(): T
  /** Replace state if different by `Object.is` */
  set(next: T): void
  /** Derive next state from current state */
  update(updater: (current: T) => T): void
  /** Shallow-merge fields into an object state */
  patch(partial: Partial<T>): void
  /** Reset back to initial state */
  reset(): void
  /** Subscribe to any state change */
  subscribe(listener: StoreListener<T>): () => void
  /** Subscribe to a derived slice; fires only when `equals(nextSlice, prevSlice)` is false */
  select<S>(
    selector: (state: T) => S,
    listener: (selected: S, prev: S) => void,
    equals?: (a: S, b: S) => boolean,
  ): () => void
  /** Flush any pending debounced persistence write immediately */
  flush(): void
  /** Clear persisted key from storage (in-memory state stays intact until `reset()`) */
  clearPersisted(): void
  /** Flush pending writes, detach DOM listeners, and release subscribers */
  destroy(): void
}

interface PersistedEnvelope {
  __craftStore: true
  version: number
  data: unknown
}

function getDefaultStorage(): NativeStoreStorage | null {
  try {
    if (typeof globalThis !== 'undefined' && 'localStorage' in globalThis && globalThis.localStorage) {
      return globalThis.localStorage
    }
  }
  catch {
    // Private browsing or restricted sandbox
  }
  return null
}

function cloneInitial<T>(initial: T | (() => T)): T {
  if (typeof initial === 'function') {
    return (initial as () => T)()
  }
  if (initial !== null && typeof initial === 'object') {
    try {
      if (typeof structuredClone === 'function') {
        return structuredClone(initial)
      }
      return JSON.parse(JSON.stringify(initial)) as T
    }
    catch {
      return initial
    }
  }
  return initial
}

function isPlainObject(value: unknown): value is Record<string, unknown> {
  return value !== null && typeof value === 'object' && !Array.isArray(value)
}

function isPersistedEnvelope(value: unknown): value is PersistedEnvelope {
  return (
    isPlainObject(value)
    && value.__craftStore === true
    && typeof value.version === 'number'
    && 'data' in value
  )
}

/**
 * Create a reactive, persisted native state store with selector deduplication
 * and cross-window synchronization.
 */
export function createNativeStore<T>(options: NativeStoreOptions<T>): NativeStore<T> {
  const {
    key,
    initial,
    debounceMs = 50,
    crossTab = true,
    version = 1,
    migrate,
    serialize = JSON.stringify,
    deserialize = JSON.parse,
    onError,
  } = options

  const storage: NativeStoreStorage | null = options.storage === undefined
    ? getDefaultStorage()
    : options.storage

  const reportError = (err: unknown): void => {
    try {
      onError?.(err)
    }
    catch {
      // Never throw out of error handler
    }
  }

  const decodePersisted = (raw: string): { ok: true, value: T } | { ok: false } => {
    try {
      const parsed = deserialize(raw)
      if (isPersistedEnvelope(parsed)) {
        if (parsed.version === version) {
          return { ok: true, value: parsed.data as T }
        }
        if (migrate) {
          return { ok: true, value: migrate(parsed.data, parsed.version) }
        }
        // Version mismatch without migrator: fall back to fresh initial state
        return { ok: false }
      }
      // Legacy / unversioned raw value
      if (migrate && version !== 1) {
        return { ok: true, value: migrate(parsed, 0) }
      }
      return { ok: true, value: parsed as T }
    }
    catch (err) {
      reportError(err)
      return { ok: false }
    }
  }

  let state: T = cloneInitial(initial)
  if (storage) {
    try {
      const raw = storage.getItem(key)
      if (raw !== null) {
        const decoded = decodePersisted(raw)
        if (decoded.ok) {
          state = decoded.value
        }
      }
    }
    catch (err) {
      reportError(err)
    }
  }

  const listeners = new Set<StoreListener<T>>()
  let dirty = false
  let persistTimer: ReturnType<typeof setTimeout> | null = null
  let destroyed = false

  const writeNow = (): void => {
    if (persistTimer !== null) {
      clearTimeout(persistTimer)
      persistTimer = null
    }
    if (!dirty || !storage) {
      dirty = false
      return
    }
    dirty = false
    try {
      const envelope: PersistedEnvelope = {
        __craftStore: true,
        version,
        data: state,
      }
      storage.setItem(key, serialize(envelope))
    }
    catch (err) {
      reportError(err)
    }
  }

  const schedulePersist = (): void => {
    if (!storage) return
    dirty = true
    if (debounceMs <= 0) {
      writeNow()
      return
    }
    if (persistTimer !== null) {
      clearTimeout(persistTimer)
    }
    persistTimer = setTimeout(writeNow, debounceMs)
  }

  const notify = (next: T, prev: T): void => {
    if (listeners.size === 0) return
    for (const listener of Array.from(listeners)) {
      try {
        listener(next, prev)
      }
      catch (err) {
        reportError(err)
      }
    }
  }

  const commit = (next: T, shouldPersist: boolean): void => {
    if (destroyed) return
    if (Object.is(next, state)) return
    const prev = state
    state = next
    if (shouldPersist) {
      schedulePersist()
    }
    notify(next, prev)
  }

  // Lifecycle flush + cross-window storage synchronization
  const cleanups: Array<() => void> = []

  if (typeof window !== 'undefined' && typeof window.addEventListener === 'function') {
    const onUnload = (): void => {
      writeNow()
    }
    window.addEventListener('pagehide', onUnload)
    window.addEventListener('beforeunload', onUnload)
    cleanups.push(() => {
      window.removeEventListener('pagehide', onUnload)
      window.removeEventListener('beforeunload', onUnload)
    })

    if (crossTab) {
      const onStorage = (event: Event): void => {
        if (destroyed) return
        const se = event as StorageEvent
        if (se.key !== key) return
        if (se.newValue === null) {
          commit(cloneInitial(initial), false)
          return
        }
        const decoded = decodePersisted(se.newValue)
        if (decoded.ok) {
          commit(decoded.value, false)
        }
      }
      window.addEventListener('storage', onStorage)
      cleanups.push(() => {
        window.removeEventListener('storage', onStorage)
      })
    }
  }

  if (typeof document !== 'undefined' && typeof document.addEventListener === 'function') {
    const onVisibility = (): void => {
      if (document.visibilityState === 'hidden') {
        writeNow()
      }
    }
    document.addEventListener('visibilitychange', onVisibility)
    cleanups.push(() => {
      document.removeEventListener('visibilitychange', onVisibility)
    })
  }

  return {
    key,
    get: (): T => state,
    set: (next: T): void => {
      commit(next, true)
    },
    update: (updater: (current: T) => T): void => {
      if (destroyed) return
      commit(updater(state), true)
    },
    patch: (partial: Partial<T>): void => {
      if (destroyed) return
      if (!isPlainObject(state) || !isPlainObject(partial)) {
        return
      }
      let changed = false
      const next: Record<string, unknown> = { ...state }
      for (const k of Object.keys(partial)) {
        const val = (partial as Record<string, unknown>)[k]
        if (!Object.is(next[k], val)) {
          next[k] = val
          changed = true
        }
      }
      if (changed) {
        commit(next as T, true)
      }
    },
    reset: (): void => {
      commit(cloneInitial(initial), true)
    },
    subscribe: (listener: StoreListener<T>): (() => void) => {
      if (destroyed) return () => {}
      listeners.add(listener)
      return () => {
        listeners.delete(listener)
      }
    },
    select: <S>(
      selector: (s: T) => S,
      listener: (selected: S, prev: S) => void,
      equals: (a: S, b: S) => boolean = Object.is,
    ): (() => void) => {
      if (destroyed) return () => {}
      let lastSelected = selector(state)
      const wrapped: StoreListener<T> = (nextState) => {
        const nextSelected = selector(nextState)
        if (!equals(nextSelected, lastSelected)) {
          const prevSelected = lastSelected
          lastSelected = nextSelected
          listener(nextSelected, prevSelected)
        }
      }
      listeners.add(wrapped)
      return () => {
        listeners.delete(wrapped)
      }
    },
    flush: (): void => {
      writeNow()
    },
    clearPersisted: (): void => {
      if (persistTimer !== null) {
        clearTimeout(persistTimer)
        persistTimer = null
      }
      dirty = false
      if (storage && typeof storage.removeItem === 'function') {
        try {
          storage.removeItem(key)
        }
        catch (err) {
          reportError(err)
        }
      }
    },
    destroy: (): void => {
      if (destroyed) return
      writeNow()
      destroyed = true
      listeners.clear()
      for (const fn of cleanups) {
        fn()
      }
      cleanups.length = 0
    },
  }
}
