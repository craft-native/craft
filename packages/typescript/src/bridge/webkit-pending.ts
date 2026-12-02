/**
 * Shared WKWebView pending-response helper.
 *
 * The legacy WKWebView path uses `webkit.messageHandlers.craft.postMessage`,
 * which is one-way — the native side calls back into the page via
 * `window.__craftBridgeResolve(action, payload, requestId?)` (or
 * `__craftBridgeReject`).
 *
 * Each request is assigned a cryptographically unique `requestId` so timed-out
 * or out-of-order replies can never resolve or reject a subsequent request
 * sharing the same action bucket. Legacy 2-argument callers without a
 * `requestId` remain supported for backward compatibility.
 */

import { secureUUID } from './ids.js'

const DEFAULT_TIMEOUT_MS = 30_000
let webkitRequestSeq = 0

/**
 * Return the next positive integer request id matching `macos.zig`'s
 * `{ t, a, d, i }` bridge wire envelope.
 */
export function nextWebKitId(): number {
  webkitRequestSeq = (webkitRequestSeq + 1) % 2_147_483_647
  if (webkitRequestSeq === 0) webkitRequestSeq = 1
  return webkitRequestSeq
}

interface PendingEntry<T> {
  id: string
  numericId?: number
  bucket: string
  resolve: (value: T) => void
  reject: (reason: unknown) => void
}

interface CraftBridgePendingHost {
  __craftBridgePending?: Record<string, Array<PendingEntry<any>>>
  __craftBridgePendingById?: Record<string, PendingEntry<any>>
  __craftBridgeResolve?: (bucketOrId: string, payload: unknown, requestId?: string | number) => boolean
  __craftBridgeReject?: (bucketOrId: string, error: unknown, requestId?: string | number) => boolean
}

function host(): CraftBridgePendingHost | null {
  if (typeof window === 'undefined') return null
  return window as unknown as CraftBridgePendingHost
}

function extractRequestId(value: unknown): string | undefined {
  if (!value || typeof value !== 'object') return undefined
  const record = value as Record<string, unknown>
  if (typeof record.requestId === 'string' && record.requestId.length > 0) return record.requestId
  if (typeof record._requestId === 'string' && record._requestId.length > 0) return record._requestId
  return undefined
}

function findEntry(
  w: CraftBridgePendingHost,
  bucketOrId: string,
  payloadOrError: unknown,
  explicitRequestId?: string | number,
): PendingEntry<any> | null {
  const byId = w.__craftBridgePendingById
  if (!byId) return null

  // 1. Explicit requestId argument: strict match only — never fall back to FIFO
  //    so a late/spoofed reply for a timed-out request cannot corrupt a newer one.
  if (
    (typeof explicitRequestId === 'string' && explicitRequestId.length > 0)
    || typeof explicitRequestId === 'number'
  ) {
    const key = String(explicitRequestId)
    const entry = byId[key]
    if (!entry || entry.bucket !== bucketOrId) return null
    return entry
  }

  // 2. Direct lookup when the first argument is itself a requestId.
  if (Object.prototype.hasOwnProperty.call(byId, bucketOrId)) {
    return byId[bucketOrId]
  }

  // 3. Embedded requestId on payload/error: strict match only.
  const embeddedId = extractRequestId(payloadOrError)
  if (embeddedId) {
    const entry = byId[embeddedId]
    if (!entry || entry.bucket !== bucketOrId) return null
    return entry
  }

  // 4. Legacy 2-argument native callback using only bucket name.
  const list = w.__craftBridgePending?.[bucketOrId]
  if (!list || list.length === 0) return null
  return list[0]
}

/**
 * Install the native-callable hooks (`window.__craftBridgeResolve` and
 * `window.__craftBridgeReject`) once. Idempotent — safe to call from every
 * helper that needs them.
 */
function ensureGlobalHooks(): void {
  const w = host()
  if (!w) return
  w.__craftBridgePending = w.__craftBridgePending || {}
  w.__craftBridgePendingById = w.__craftBridgePendingById || {}
  if (!w.__craftBridgeResolve) {
    w.__craftBridgeResolve = (bucketOrId: string, payload: unknown, requestId?: string | number) => {
      const entry = findEntry(w, bucketOrId, payload, requestId)
      if (!entry) return false
      entry.resolve(payload)
      return true
    }
  }
  if (!w.__craftBridgeReject) {
    w.__craftBridgeReject = (bucketOrId: string, error: unknown, requestId?: string | number) => {
      const entry = findEntry(w, bucketOrId, error, requestId)
      if (!entry) return false
      entry.reject(error instanceof Error ? error : new Error(String(error)))
      return true
    }
  }
}

/**
 * Returns true when the page is running inside a WKWebView with a registered
 * `craft` message handler.
 */
export function isWebKitHost(): boolean {
  return typeof window !== 'undefined' && !!window.webkit?.messageHandlers?.craft
}

/** Desktop window handles use the injected Craft envelope on both WebKit and WebView2. */
export function isDesktopWebViewHost(): boolean {
  if (isWebKitHost()) return true
  if (typeof window === 'undefined') return false
  const winHost = window as Window & { chrome?: { webview?: { postMessage?: (message: unknown) => void } } }
  return typeof winHost.chrome?.webview?.postMessage === 'function'
}

/**
 * Send a fire-and-forget message into the WKWebView host. Returns true if
 * the message was delivered, false otherwise.
 */
export function postWebKit(message: unknown): boolean {
  if (!isWebKitHost()) return false
  window.webkit!.messageHandlers!.craft!.postMessage(message)
  return true
}

/**
 * Send a request via the WKWebView host and wait for the native side to
 * resolve it through `window.__craftBridgeResolve(bucket, payload, requestId?)`.
 *
 * Each request receives a unique `requestId` attached to object messages and
 * indexed in `__craftBridgePendingById` so timed-out requests never corrupt
 * subsequent promises.
 */
export function webkitRequest<T>(
  bucket: string,
  message: unknown,
  options: { timeoutMs?: number; signal?: AbortSignal } = {},
): Promise<T> {
  if (options.signal?.aborted) {
    return Promise.reject(new Error(`[WKWebView] ${bucket} aborted`))
  }
  if (!isWebKitHost()) {
    return Promise.reject(new Error('No WKWebView host'))
  }
  ensureGlobalHooks()
  const timeoutMs = options.timeoutMs ?? DEFAULT_TIMEOUT_MS
  const signal = options.signal
  const w = host()!
  const requestId = `wk-${secureUUID()}`
  const isCompactEnvelope = Boolean(
    message
    && typeof message === 'object'
    && !Array.isArray(message)
    && 't' in (message as Record<string, unknown>)
    && 'a' in (message as Record<string, unknown>),
  )
  const numericId = isCompactEnvelope ? nextWebKitId() : undefined

  return new Promise<T>((resolve, reject) => {
    let settled = false
    const list = (w.__craftBridgePending![bucket] = w.__craftBridgePending![bucket] || [])
    let timer: ReturnType<typeof setTimeout>
    const onAbort = () => {
      entry.reject(new Error(`[WKWebView] ${bucket} aborted`))
    }
    const cleanup = () => {
      clearTimeout(timer)
      if (signal) signal.removeEventListener('abort', onAbort)
      delete w.__craftBridgePendingById?.[requestId]
      if (numericId !== undefined) delete w.__craftBridgePendingById?.[String(numericId)]
      const idx = list.indexOf(entry)
      if (idx >= 0) list.splice(idx, 1)
    }
    const entry: PendingEntry<T> = {
      id: requestId,
      numericId,
      bucket,
      resolve: (v: T) => {
        if (settled) return
        settled = true
        cleanup()
        resolve(v)
      },
      reject: (e: unknown) => {
        if (settled) return
        settled = true
        cleanup()
        reject(e)
      },
    }
    list.push(entry)
    w.__craftBridgePendingById![requestId] = entry
    if (numericId !== undefined) {
      w.__craftBridgePendingById![String(numericId)] = entry
    }
    if (signal) signal.addEventListener('abort', onAbort, { once: true })
    timer = setTimeout(() => {
      entry.reject(new Error(`[WKWebView] ${bucket} timed out after ${timeoutMs}ms`))
    }, timeoutMs)

    let outbound = message
    if (message && typeof message === 'object' && !Array.isArray(message)) {
      const record = message as Record<string, unknown>
      if (isCompactEnvelope) {
        outbound = 'i' in record ? record : { ...record, i: numericId }
      }
      else if (!('requestId' in record)) {
        outbound = { ...record, requestId }
      }
    }

    try {
      window.webkit!.messageHandlers!.craft!.postMessage(outbound)
    }
    catch (e) {
      entry.reject(e)
    }
  })
}

/**
 * Test helper: drain every queued promise and reject them with the given
 * error. Used by the test suite to assert that we don't leak closures.
 */
export function _drainPendingForTests(error: Error = new Error('drain')): number {
  const w = host()
  if (!w?.__craftBridgePending) return 0
  let count = 0
  for (const bucket of Object.keys(w.__craftBridgePending)) {
    const list = w.__craftBridgePending[bucket]
    while (list.length > 0) {
      const entry = list.shift()!
      entry.reject(error)
      count++
    }
  }
  if (w.__craftBridgePendingById) {
    for (const id of Object.keys(w.__craftBridgePendingById)) {
      const entry = w.__craftBridgePendingById[id]
      delete w.__craftBridgePendingById[id]
      entry.reject(error)
      count++
    }
  }
  return count
}
