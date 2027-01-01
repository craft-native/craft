/**
 * Craft Offline-First Persistent Sync Queue (Action Outbox)
 *
 * Queue mutations locally when a phone, tablet, or laptop loses connectivity,
 * persist them across app restarts, deduplicate by optional `idempotencyKey`,
 * and automatically flush FIFO with exponential backoff as soon as network
 * connectivity returns.
 *
 * @module craft-native/api/offline-queue
 */

import { network } from './mobile.js'

/**
 * Storage adapter used to persist queued entries across restarts.
 */
export interface OfflineQueueStorage {
  getItem(key: string): string | null | Promise<string | null>
  setItem(key: string, value: string): void | Promise<void>
  removeItem?(key: string): void | Promise<void>
}

/**
 * Single persisted action item inside the offline queue.
 */
export interface QueuedAction<TPayload = unknown> {
  id: string
  type: string
  payload: TPayload
  idempotencyKey?: string
  createdAt: number
  attempts: number
  lastError?: string
}

/**
 * Live queue snapshot emitted to status listeners.
 */
export interface OfflineQueueStatus {
  pendingCount: number
  flushing: boolean
  paused: boolean
  lastFlushedAt: number | null
  lastError: string | null
}

/**
 * Configuration for {@link createOfflineQueue}.
 */
export interface OfflineQueueOptions<TPayload = unknown> {
  /** Unique persistence key name for this queue (e.g. `'orders-outbox'`) */
  name: string
  /** Async handler invoked for each queued action during flush */
  executor: (action: QueuedAction<TPayload>) => Promise<void>
  /** Optional custom storage adapter; defaults to `localStorage` or in-memory */
  storage?: OfflineQueueStorage
  /** Max attempts per item before dropping to `onDeadLetter` (default 5) */
  maxRetries?: number
  /** Base retry delay in ms for exponential backoff (default 500) */
  baseDelayMs?: number
  /** Automatically flush when `network.onChange` reports online (default true) */
  autoFlush?: boolean
  /** Callback invoked when an item exhausts `maxRetries` */
  onDeadLetter?: (action: QueuedAction<TPayload>, error: unknown) => void
}

/**
 * Offline-first persistent outbox handle.
 */
export interface OfflineQueue<TPayload = unknown> {
  /** Hydrate any previously persisted items from storage. */
  hydrate(): Promise<QueuedAction<TPayload>[]>
  /** Enqueue a new action (deduplicating if `idempotencyKey` already exists). */
  enqueue(type: string, payload: TPayload, options?: { idempotencyKey?: string }): Promise<QueuedAction<TPayload>>
  /** Attempt to execute all queued actions in FIFO order. */
  flush(): Promise<{ succeeded: number; failed: number; remaining: number }>
  /** Return a shallow copy of pending queued actions. */
  getPending(): QueuedAction<TPayload>[]
  /** Return current queue status snapshot. */
  getStatus(): OfflineQueueStatus
  /** Pause automatic and manual flushing. */
  pause(): void
  /** Resume flushing (triggers flush if items are waiting). */
  resume(): void
  /** Clear all pending items from memory and storage. */
  clear(): Promise<void>
  /** Subscribe to live queue status changes. Returns an unsubscribe function. */
  onStatusChange(callback: (status: OfflineQueueStatus) => void): () => void
  /** Unsubscribe from network events and cancel pending retry timers. */
  destroy(): void
}

function defaultStorage(): OfflineQueueStorage {
  try {
    if (typeof globalThis !== 'undefined' && 'localStorage' in globalThis && globalThis.localStorage) {
      return globalThis.localStorage
    }
  }
  catch {
    // Fallback to in-memory map when storage is unavailable
  }
  const mem = new Map<string, string>()
  return {
    getItem: key => mem.get(key) ?? null,
    setItem: (key, value) => { mem.set(key, value) },
    removeItem: (key) => { mem.delete(key) },
  }
}

let queueSeq = 0
function nextActionId(): string {
  queueSeq++
  return `q_${Date.now().toString(36)}_${queueSeq.toString(36)}`
}

/**
 * Create a durable offline-first action queue with auto-reconnect flushing.
 */
export function createOfflineQueue<TPayload = unknown>(
  options: OfflineQueueOptions<TPayload>,
): OfflineQueue<TPayload> {
  const storageKey = `craft:offline-queue:${options.name}`
  const storage = options.storage ?? defaultStorage()
  const maxRetries = Math.max(1, Math.trunc(options.maxRetries ?? 5))
  const baseDelayMs = Math.max(0, options.baseDelayMs ?? 500)
  const autoFlush = options.autoFlush !== false

  let items: QueuedAction<TPayload>[] = []
  let hydrated = false
  let hydrationPromise: Promise<QueuedAction<TPayload>[]> | null = null
  let flushing = false
  let paused = false
  let destroyed = false
  let lastFlushedAt: number | null = null
  let lastError: string | null = null
  let retryTimer: ReturnType<typeof setTimeout> | null = null
  const listeners = new Set<(status: OfflineQueueStatus) => void>()

  const MAX_BACKOFF_DELAY_MS = 2_147_483_647

  function removeItemById(id: string): boolean {
    const idx = items.findIndex(item => item.id === id)
    if (idx === -1) return false
    items.splice(idx, 1)
    return true
  }

  function getStatus(): OfflineQueueStatus {
    return {
      pendingCount: items.length,
      flushing,
      paused,
      lastFlushedAt,
      lastError,
    }
  }

  function emitStatus(): void {
    const snap = getStatus()
    for (const cb of [...listeners]) {
      try {
        cb(snap)
      }
      catch {
        // Never allow subscriber errors to disrupt queue flushing
      }
    }
  }

  async function persist(): Promise<void> {
    try {
      await storage.setItem(storageKey, JSON.stringify(items))
    }
    catch {
      // Ignore storage quota/serialization errors in restricted environments
    }
  }

  async function hydrate(): Promise<QueuedAction<TPayload>[]> {
    if (hydrated) return [...items]
    if (!hydrationPromise) {
      hydrationPromise = (async () => {
        try {
          const raw = await storage.getItem(storageKey)
          if (raw) {
            const parsed = JSON.parse(raw)
            if (Array.isArray(parsed)) {
              // Merge persisted items ahead of any items enqueued before hydrate completed
              const existingIds = new Set(items.map(i => i.id))
              const restored = (parsed as QueuedAction<TPayload>[]).filter(
                i => i && typeof i.id === 'string' && typeof i.type === 'string' && !existingIds.has(i.id),
              )
              items = [...restored, ...items]
            }
          }
        }
        catch {
          // Ignore corrupt storage payload
        }
        hydrated = true
        emitStatus()
        return [...items]
      })()
    }
    return hydrationPromise
  }

  const itemRevisions = new Map<string, number>()

  async function flush(): Promise<{ succeeded: number; failed: number; remaining: number }> {
    if (destroyed || paused || flushing) {
      return { succeeded: 0, failed: 0, remaining: items.length }
    }

    flushing = true
    let succeeded = 0
    let failed = 0

    try {
      if (!hydrated) await hydrate()
      if (destroyed || paused || items.length === 0) {
        return { succeeded: 0, failed: 0, remaining: items.length }
      }

      if (retryTimer !== null) {
        clearTimeout(retryTimer)
        retryTimer = null
      }

      lastError = null
      emitStatus()

      while (!destroyed && !paused && items.length > 0) {
        const current = items[0]
        const startedRevision = itemRevisions.get(current.id) ?? 0
        try {
          await options.executor(current)
          const latestRevision = itemRevisions.get(current.id) ?? 0
          if (latestRevision === startedRevision) {
            removeItemById(current.id)
            itemRevisions.delete(current.id)
          }
          succeeded++
          lastFlushedAt = Date.now()
          await persist()
          emitStatus()
        }
        catch (err) {
          const message = err instanceof Error ? err.message : String(err)
          current.attempts++
          current.lastError = message
          lastError = message
          failed++

          if (current.attempts >= maxRetries) {
            removeItemById(current.id)
            itemRevisions.delete(current.id)
            await persist()
            options.onDeadLetter?.(current, err)
            emitStatus()
            continue
          }

          await persist()
          // Schedule exponential backoff retry (capped to 32-bit timer max) and yield FIFO head until retry succeeds
          if (!destroyed && !paused && baseDelayMs > 0) {
            const delay = Math.min(MAX_BACKOFF_DELAY_MS, baseDelayMs * (2 ** Math.min(30, current.attempts - 1)))
            retryTimer = setTimeout(() => {
              retryTimer = null
              void flush()
            }, delay)
          }
          break
        }
      }
    }
    finally {
      flushing = false
      emitStatus()
    }

    return { succeeded: succeeded, failed: failed, remaining: items.length }
  }

  const offNetwork = autoFlush
    ? network.onChange((status) => {
        if (status.isConnected && !paused && !destroyed && items.length > 0) {
          void flush()
        }
      })
    : () => {}

  return {
    hydrate,
    async enqueue(type: string, payload: TPayload, opts?: { idempotencyKey?: string }): Promise<QueuedAction<TPayload>> {
      if (!hydrated) await hydrate()
      if (opts?.idempotencyKey) {
        const existing = items.find(i => i.idempotencyKey === opts.idempotencyKey)
        if (existing) {
          existing.payload = payload
          itemRevisions.set(existing.id, (itemRevisions.get(existing.id) ?? 0) + 1)
          await persist()
          emitStatus()
          return existing
        }
      }
      const action: QueuedAction<TPayload> = {
        id: nextActionId(),
        type,
        payload,
        ...(opts?.idempotencyKey ? { idempotencyKey: opts.idempotencyKey } : {}),
        createdAt: Date.now(),
        attempts: 0,
      }
      itemRevisions.set(action.id, 0)
      items.push(action)
      await persist()
      emitStatus()
      return action
    },
    flush,
    getPending(): QueuedAction<TPayload>[] {
      return [...items]
    },
    getStatus,
    pause(): void {
      paused = true
      if (retryTimer !== null) {
        clearTimeout(retryTimer)
        retryTimer = null
      }
      emitStatus()
    },
    resume(): void {
      paused = false
      emitStatus()
      if (items.length > 0) {
        void flush()
      }
    },
    async clear(): Promise<void> {
      items = []
      lastError = null
      if (retryTimer !== null) {
        clearTimeout(retryTimer)
        retryTimer = null
      }
      if (typeof storage.removeItem === 'function') {
        await storage.removeItem(storageKey)
      }
      else {
        await persist()
      }
      emitStatus()
    },
    onStatusChange(callback: (status: OfflineQueueStatus) => void): () => void {
      listeners.add(callback)
      return () => {
        listeners.delete(callback)
      }
    },
    destroy(): void {
      destroyed = true
      offNetwork()
      if (retryTimer !== null) {
        clearTimeout(retryTimer)
        retryTimer = null
      }
      listeners.clear()
    },
  }
}

export default createOfflineQueue
