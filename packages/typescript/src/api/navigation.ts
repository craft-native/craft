/**
 * Craft Cross-Platform Native Navigation Stack API
 *
 * Unified stack navigation for phone, tablet, and desktop JS/TS apps:
 * - `push`, `pop`, `popToRoot`, `replace`, `reset`, `canGoBack`, `current`, `stack`
 * - Built-in `matchRoute(pattern, constraints?)` using Craft's `matchNativePath`
 * - `onBeforePop` guard (e.g. confirm before discarding unsaved form changes)
 * - Automatic Android hardware back button (`craft:backButton` / `craft:navigation:back`)
 *   and optional deep-link integration
 *
 * @module craft-native/api/navigation
 */

import {
  matchNativePath,
  normalizeNativePath,
  type NativePathMatch,
  type NativeRouteConstraints,
} from '../native-routing.js'

/**
 * Single entry on the navigation stack.
 */
export interface NavigationEntry<TParams = Record<string, unknown>> {
  key: string
  path: string
  params: TParams
  title?: string
  state?: Record<string, unknown>
}

/**
 * Navigation transition metadata emitted to listeners.
 */
export interface NavigationEvent {
  action: 'push' | 'pop' | 'popToRoot' | 'replace' | 'reset'
  current: NavigationEntry
  previous: NavigationEntry | null
  stack: NavigationEntry[]
}

/**
 * Guard invoked before popping a screen. Return `false` (or a Promise resolving
 * to `false`) to cancel the pop (e.g. unsaved form confirmation).
 */
export type BeforePopGuard = (current: NavigationEntry) => boolean | Promise<boolean>

/**
 * Configuration for {@link createNavigationStack}.
 */
export interface NavigationStackOptions {
  /** Initial root path (default `'/'`) */
  initialPath?: string
  /** Optional initial route params */
  initialParams?: Record<string, unknown>
  /** Optional initial route title */
  initialTitle?: string
  /** Automatically bind Android hardware back button events (default true) */
  bindBackButton?: boolean
}

/**
 * Stateful cross-platform navigation stack controller.
 */
export interface NavigationStack {
  /** Current active entry at the top of the stack. */
  current(): NavigationEntry
  /** Shallow copy of the full stack (index 0 = root). */
  stack(): NavigationEntry[]
  /** True when at least one previous entry exists behind the current screen. */
  canGoBack(): boolean
  /** Push a new screen onto the stack. */
  push<TParams extends Record<string, unknown> = Record<string, unknown>>(
    path: string,
    options?: { params?: TParams; title?: string; state?: Record<string, unknown> },
  ): NavigationEntry<TParams>
  /** Pop the top screen (respecting `onBeforePop` guards). Returns true if popped. */
  pop(): Promise<boolean>
  /** Pop all screens above the root screen (respecting `onBeforePop` guards). */
  popToRoot(): Promise<boolean>
  /** Replace the current top screen without growing the stack. */
  replace<TParams extends Record<string, unknown> = Record<string, unknown>>(
    path: string,
    options?: { params?: TParams; title?: string; state?: Record<string, unknown> },
  ): NavigationEntry<TParams>
  /** Reset the entire stack to a single root screen (or list of entries). */
  reset(path: string, options?: { params?: Record<string, unknown>; title?: string; state?: Record<string, unknown> }): NavigationEntry
  /** Match the current entry's path against a route pattern (e.g. `'/orders/:id'`). */
  matchRoute(pattern: string, constraints?: NativeRouteConstraints): NativePathMatch | null
  /** Register a before-pop guard. Returns an unsubscribe function. */
  onBeforePop(guard: BeforePopGuard): () => void
  /** Subscribe to stack navigation changes. Returns an unsubscribe function. */
  onChange(callback: (event: NavigationEvent) => void): () => void
  /** Detach native hardware back-button listeners and clear subscribers. */
  destroy(): void
}

let navKeySeq = 0
function nextNavKey(): string {
  navKeySeq++
  return `nav_${Date.now().toString(36)}_${navKeySeq.toString(36)}`
}

function safePath(raw: string): string {
  const withSlash = raw.startsWith('/') ? raw : `/${raw}`
  return normalizeNativePath(withSlash) ?? '/'
}

/**
 * Create a cross-platform native navigation stack.
 */
export function createNavigationStack(options: NavigationStackOptions = {}): NavigationStack {
  const rootEntry: NavigationEntry = {
    key: nextNavKey(),
    path: safePath(options.initialPath ?? '/'),
    params: { ...(options.initialParams ?? {}) },
    ...(options.initialTitle ? { title: options.initialTitle } : {}),
  }

  let entries: NavigationEntry[] = [rootEntry]
  let transitionChain: Promise<unknown> = Promise.resolve()
  const listeners = new Set<(event: NavigationEvent) => void>()
  const guards = new Set<BeforePopGuard>()

  function runSerializedTransition(task: () => Promise<boolean>): Promise<boolean> {
    const next = transitionChain.then(task, task)
    transitionChain = next.then(() => undefined, () => undefined)
    return next
  }

  function emit(action: NavigationEvent['action'], previous: NavigationEntry | null): void {
    const event: NavigationEvent = {
      action,
      current: entries[entries.length - 1],
      previous,
      stack: [...entries],
    }
    for (const cb of [...listeners]) {
      try {
        cb(event)
      }
      catch {
        // Isolate subscriber exceptions from navigation state
      }
    }
  }

  async function canLeaveCurrent(): Promise<boolean> {
    const top = entries[entries.length - 1]
    for (const guard of [...guards]) {
      const allowed = await guard(top)
      if (allowed === false) return false
    }
    return true
  }

  function pop(): Promise<boolean> {
    return runSerializedTransition(async () => {
      if (entries.length <= 1) return false
      if (!(await canLeaveCurrent())) return false
      if (entries.length <= 1) return false
      const previous = entries.pop()!
      emit('pop', previous)
      return true
    })
  }

  function popToRoot(): Promise<boolean> {
    return runSerializedTransition(async () => {
      if (entries.length <= 1) return false
      if (!(await canLeaveCurrent())) return false
      if (entries.length <= 1) return false
      const previous = entries[entries.length - 1]
      entries = [entries[0]]
      emit('popToRoot', previous)
      return true
    })
  }

  // Bind Android hardware back button / native navigation back events cleanly
  let backHandler: EventListener | null = null
  if (options.bindBackButton !== false && typeof window !== 'undefined' && typeof window.addEventListener === 'function') {
    backHandler = (event: Event) => {
      if (entries.length > 1) {
        if (typeof event.preventDefault === 'function') event.preventDefault()
        void pop()
      }
    }
    window.addEventListener('craft:backButton', backHandler)
    window.addEventListener('craft:navigation:back', backHandler)
  }

  return {
    current(): NavigationEntry {
      return entries[entries.length - 1]
    },
    stack(): NavigationEntry[] {
      return [...entries]
    },
    canGoBack(): boolean {
      return entries.length > 1
    },
    push<TParams extends Record<string, unknown> = Record<string, unknown>>(
      path: string,
      opts?: { params?: TParams; title?: string; state?: Record<string, unknown> },
    ): NavigationEntry<TParams> {
      const previous = entries[entries.length - 1]
      const entry: NavigationEntry<TParams> = {
        key: nextNavKey(),
        path: safePath(path),
        params: { ...(opts?.params ?? ({} as TParams)) },
        ...(opts?.title ? { title: opts.title } : {}),
        ...(opts?.state ? { state: opts.state } : {}),
      }
      entries.push(entry)
      emit('push', previous)
      return entry
    },
    pop,
    popToRoot,
    replace<TParams extends Record<string, unknown> = Record<string, unknown>>(
      path: string,
      opts?: { params?: TParams; title?: string; state?: Record<string, unknown> },
    ): NavigationEntry<TParams> {
      const previous = entries[entries.length - 1]
      const entry: NavigationEntry<TParams> = {
        key: nextNavKey(),
        path: safePath(path),
        params: { ...(opts?.params ?? ({} as TParams)) },
        ...(opts?.title ? { title: opts.title } : {}),
        ...(opts?.state ? { state: opts.state } : {}),
      }
      entries[entries.length - 1] = entry
      emit('replace', previous)
      return entry
    },
    reset(
      path: string,
      opts?: { params?: Record<string, unknown>; title?: string; state?: Record<string, unknown> },
    ): NavigationEntry {
      const previous = entries[entries.length - 1]
      const entry: NavigationEntry = {
        key: nextNavKey(),
        path: safePath(path),
        params: { ...(opts?.params ?? {}) },
        ...(opts?.title ? { title: opts.title } : {}),
        ...(opts?.state ? { state: opts.state } : {}),
      }
      entries = [entry]
      emit('reset', previous)
      return entry
    },
    matchRoute(pattern: string, constraints?: NativeRouteConstraints): NativePathMatch | null {
      return matchNativePath({ [pattern]: pattern }, entries[entries.length - 1].path, constraints)
    },
    onBeforePop(guard: BeforePopGuard): () => void {
      guards.add(guard)
      return () => {
        guards.delete(guard)
      }
    },
    onChange(callback: (event: NavigationEvent) => void): () => void {
      listeners.add(callback)
      return () => {
        listeners.delete(callback)
      }
    },
    destroy(): void {
      if (backHandler && typeof window !== 'undefined' && typeof window.removeEventListener === 'function') {
        window.removeEventListener('craft:backButton', backHandler)
        window.removeEventListener('craft:navigation:back', backHandler)
      }
      backHandler = null
      listeners.clear()
      guards.clear()
    },
  }
}

export default createNavigationStack
