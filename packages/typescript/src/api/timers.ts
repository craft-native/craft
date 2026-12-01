/**
 * Craft Background-Safe Native Timers & High-Performance Frame Scheduler
 *
 * 1. `timers.sleep(delayMs, { signal })` uses Craft's native deadline timer
 *    (`window.craft.timers.sleep`) so timers keep firing on time even when a
 *    menubar popover or desktop window is hidden and WebKit suspends DOM timers.
 * 2. `createFrameScheduler()` and `rafThrottle()` coalesce rapid bursts of
 *    UI / bridge mutations to at most once per display refresh frame (60Hz or
 *    120Hz ProMotion) for silky-smooth rendering and low battery usage.
 *
 * @module craft-native/api/timers
 */

/**
 * Options for {@link sleep}.
 */
export interface SleepOptions {
  signal?: AbortSignal
}

function makeAbortError(): Error {
  if (typeof DOMException === 'function') {
    return new DOMException('Timer aborted', 'AbortError')
  }
  const err = new Error('Timer aborted')
  err.name = 'AbortError'
  return err
}

/**
 * Wait `delayMs` milliseconds using the host's native unthrottled timer when
 * running in Craft (or `setTimeout` outside Craft). Supports `AbortSignal`
 * cancellation so abandoned deadlines release immediately.
 */
export async function sleep(delayMs: number, options?: SleepOptions): Promise<void> {
  if (!Number.isFinite(delayMs) || delayMs < 0) {
    throw new RangeError('timers.sleep: delayMs must be a non-negative finite number')
  }
  const signal = options?.signal
  if (signal?.aborted) {
    throw makeAbortError()
  }

  const rounded = Math.trunc(delayMs)
  const native = typeof window !== 'undefined' ? (window as any).craft?.timers : null
  if (native && typeof native.sleep === 'function' && rounded <= 86_400_000) {
    await native.sleep(rounded, options)
    return
  }

  return new Promise<void>((resolve, reject) => {
    const onAbort = (): void => {
      clearTimeout(timer)
      reject(makeAbortError())
    }
    const timer = setTimeout(() => {
      if (signal) signal.removeEventListener('abort', onAbort)
      resolve()
    }, rounded)
    if (signal) signal.addEventListener('abort', onAbort, { once: true })
  })
}

export interface TimersAPI {
  sleep: typeof sleep
}

export const timers: TimersAPI = {
  sleep,
}

/**
 * Coalescing display-frame scheduler for 60Hz/120Hz native-feeling UI updates.
 */
export interface FrameScheduler {
  /**
   * Queue work under `key`. Calling `schedule` multiple times for the same key
   * before the next animation frame overwrites the callback so it runs once
   * with the latest state.
   */
  schedule(key: string, task: () => void): void
  /** Cancel a single pending keyed task. */
  cancel(key: string): boolean
  /** Synchronously flush all queued tasks immediately. */
  flush(): void
  /** Discard all queued tasks and cancel any scheduled frame. */
  clear(): void
  /** Number of currently queued tasks. */
  pendingCount(): number
}

/**
 * Create a frame-paced task scheduler that batches bursts of updates into one
 * animation frame. Ideal for drag gestures, scroll-linked headers, live charts,
 * and high-frequency native bridge updates.
 */
export function createFrameScheduler(): FrameScheduler {
  const queue = new Map<string, () => void>()
  let frameId: number | null = null
  let timerId: ReturnType<typeof setTimeout> | null = null

  const cancelPendingFrame = (): void => {
    if (frameId !== null && typeof cancelAnimationFrame === 'function') {
      cancelAnimationFrame(frameId)
    }
    if (timerId !== null) {
      clearTimeout(timerId)
    }
    frameId = null
    timerId = null
  }

  const flush = (): void => {
    cancelPendingFrame()
    if (queue.size === 0) return
    const tasks = [...queue.values()]
    queue.clear()
    for (const task of tasks) {
      task()
    }
  }

  const ensureScheduled = (): void => {
    if (frameId !== null || timerId !== null) return
    if (typeof requestAnimationFrame === 'function') {
      frameId = requestAnimationFrame(flush)
    }
    else {
      timerId = setTimeout(flush, 16)
    }
  }

  return {
    schedule(key: string, task: () => void): void {
      queue.set(key, task)
      ensureScheduled()
    },
    cancel(key: string): boolean {
      const removed = queue.delete(key)
      if (queue.size === 0) cancelPendingFrame()
      return removed
    },
    flush,
    clear(): void {
      queue.clear()
      cancelPendingFrame()
    },
    pendingCount(): number {
      return queue.size
    },
  }
}

/**
 * Function wrapped with animation-frame throttling plus a `.cancel()` disposer.
 */
// eslint-disable-next-line pickier/no-unused-vars
export type RafThrottledFunction<TArgs extends unknown[]> = ((...args: TArgs) => void) & {
  cancel(): void
}

/**
 * Throttle a high-frequency callback (scroll, pointermove, pinch, resize) to
 * invoke at most once per animation frame with the most recent arguments.
 */
// eslint-disable-next-line pickier/no-unused-vars
export function rafThrottle<TArgs extends unknown[]>(fn: (...args: TArgs) => void): RafThrottledFunction<TArgs> {
  let scheduled = false
  let frameId: number | null = null
  let timerId: ReturnType<typeof setTimeout> | null = null
  let latestArgs: TArgs | null = null

  const run = (): void => {
    scheduled = false
    frameId = null
    timerId = null
    if (latestArgs) {
      const args = latestArgs
      latestArgs = null
      fn(...args)
    }
  }

  const wrapped = ((...args: TArgs): void => {
    latestArgs = args
    if (scheduled) return
    scheduled = true
    if (typeof requestAnimationFrame === 'function') {
      frameId = requestAnimationFrame(run)
    }
    else {
      timerId = setTimeout(run, 16)
    }
  }) as RafThrottledFunction<TArgs>

  wrapped.cancel = (): void => {
    scheduled = false
    latestArgs = null
    if (frameId !== null && typeof cancelAnimationFrame === 'function') {
      cancelAnimationFrame(frameId)
    }
    if (timerId !== null) {
      clearTimeout(timerId)
    }
    frameId = null
    timerId = null
  }

  return wrapped
}

export default timers
