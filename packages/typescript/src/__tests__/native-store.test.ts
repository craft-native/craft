import { describe, expect, test } from 'bun:test'
import { createNativeStore, type NativeStoreStorage } from '../api/store.js'

function createMemoryStorage(): NativeStoreStorage & { writes: number, map: Map<string, string> } {
  const map = new Map<string, string>()
  const storage = {
    writes: 0,
    map,
    getItem(key: string): string | null {
      return map.has(key) ? (map.get(key) as string) : null
    },
    setItem(key: string, value: string): void {
      storage.writes += 1
      map.set(key, value)
    },
    removeItem(key: string): void {
      map.delete(key)
    },
  }
  return storage
}

describe('createNativeStore', () => {
  test('hydrates, patches, deduplicates selectors, debounces writes, and flushes', () => {
    const mem = createMemoryStorage()
    const store = createNativeStore({
      key: 'app:prefs',
      initial: { theme: 'dark', fontSize: 14, sidebarOpen: true },
      storage: mem,
      debounceMs: 40,
      crossTab: false,
    })

    expect(store.get()).toEqual({ theme: 'dark', fontSize: 14, sidebarOpen: true })

    const themeChanges: Array<[string, string]> = []
    const unsubTheme = store.select(
      s => s.theme,
      (next, prev) => themeChanges.push([next, prev]),
    )

    // Patch unrelated field — theme selector must not fire
    store.patch({ fontSize: 16 })
    store.patch({ fontSize: 16 }) // No-op patch
    expect(themeChanges).toEqual([])
    expect(store.get().fontSize).toBe(16)

    // Debounced: not written synchronously yet
    expect(mem.writes).toBe(0)

    // Patch theme — selector fires once
    store.patch({ theme: 'light' })
    expect(themeChanges).toEqual([['light', 'dark']])

    // Flush coalesces all mutations into a single storage write
    store.flush()
    expect(mem.writes).toBe(1)

    unsubTheme()
    store.destroy()

    // New store instance hydrates persisted state cleanly
    const rehydrated = createNativeStore({
      key: 'app:prefs',
      initial: { theme: 'dark', fontSize: 14, sidebarOpen: true },
      storage: mem,
      debounceMs: 0,
      crossTab: false,
    })
    expect(rehydrated.get()).toEqual({ theme: 'light', fontSize: 16, sidebarOpen: true })

    rehydrated.reset()
    expect(rehydrated.get()).toEqual({ theme: 'dark', fontSize: 14, sidebarOpen: true })
    rehydrated.destroy()
  })

  test('migrates older persisted schema versions cleanly', () => {
    const mem = createMemoryStorage()
    mem.setItem(
      'app:session',
      JSON.stringify({ __craftStore: true, version: 1, data: { name: 'Chris' } }),
    )

    const store = createNativeStore({
      key: 'app:session',
      initial: { displayName: '', role: 'user' },
      storage: mem,
      version: 2,
      migrate: (persisted, fromVersion) => {
        expect(fromVersion).toBe(1)
        const old = persisted as { name?: string }
        return { displayName: old.name ?? '', role: 'admin' }
      },
      crossTab: false,
    })

    expect(store.get()).toEqual({ displayName: 'Chris', role: 'admin' })
    store.destroy()
  })

  test('syncs cross-window storage events without triggering a write loop', () => {
    const prevWindow = (globalThis as Record<string, unknown>).window
    const listeners = new Map<string, Set<(e: Event) => void>>()
    const fakeWindow = {
      addEventListener(type: string, fn: (e: Event) => void) {
        if (!listeners.has(type)) listeners.set(type, new Set())
        listeners.get(type)!.add(fn)
      },
      removeEventListener(type: string, fn: (e: Event) => void) {
        listeners.get(type)?.delete(fn)
      },
      dispatch(type: string, event: unknown) {
        for (const fn of listeners.get(type) ?? []) {
          fn(event as Event)
        }
      },
    }
    ;(globalThis as Record<string, unknown>).window = fakeWindow

    try {
      const mem = createMemoryStorage()
      const store = createNativeStore({
        key: 'app:counter',
        initial: { count: 0 },
        storage: mem,
        debounceMs: 0,
        crossTab: true,
      })

      const observed: number[] = []
      store.subscribe(next => observed.push(next.count))

      // Simulate another Craft window updating localStorage
      fakeWindow.dispatch('storage', {
        key: 'app:counter',
        newValue: JSON.stringify({ __craftStore: true, version: 1, data: { count: 42 } }),
      })

      expect(store.get()).toEqual({ count: 42 })
      expect(observed).toEqual([42])
      // Must NOT echo-write back to storage
      expect(mem.writes).toBe(0)

      store.destroy()
      // Listeners cleaned up on destroy
      expect(listeners.get('storage')?.size ?? 0).toBe(0)
      expect(listeners.get('pagehide')?.size ?? 0).toBe(0)
    }
    finally {
      if (prevWindow === undefined) {
        delete (globalThis as Record<string, unknown>).window
      }
      else {
        ;(globalThis as Record<string, unknown>).window = prevWindow
      }
    }
  })
})
