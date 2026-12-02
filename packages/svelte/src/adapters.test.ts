import { afterEach, describe, expect, it } from 'bun:test'
import { get } from 'svelte/store'
import { haptic } from './actions/haptic.js'
import { createDatabase } from './api/database.js'
import { filesystem } from './api/filesystem.js'
import { http } from './api/http.js'
import { nativeStore } from './stores/native.js'
import { createWindowActions, createWindowStores, isMaximized } from './stores/window.js'

const g = globalThis as Record<string, any>
const origWindow = g.window

afterEach(() => {
  if (origWindow === undefined) delete g.window
  else g.window = origWindow
})

describe('Svelte adapter Pass 2 & Pass 3 fixes', () => {
  it('never destroys caller-owned external NativeStore on unsubscribe, and lazily owns options stores', () => {
    let destroyed = 0
    let current = { count: 1 }
    const listeners = new Set<(next: { count: number }, prev: { count: number }) => void>()
    const mockStore = {
      key: 'test-store',
      get: () => current,
      set: (next: { count: number }) => {
        const prev = current
        current = next
        for (const fn of listeners) fn(next, prev)
      },
      update: (updater: (c: { count: number }) => { count: number }) => mockStore.set(updater(current)),
      patch: (partial: Partial<{ count: number }>) => mockStore.set({ ...current, ...partial }),
      reset: () => mockStore.set({ count: 0 }),
      flush: () => {},
      select: () => () => {},
      subscribe: (fn: (next: { count: number }, prev: { count: number }) => void) => {
        listeners.add(fn)
        return () => listeners.delete(fn)
      },
      destroy: () => {
        destroyed++
      },
    }

    const external = nativeStore(mockStore)
    const off1 = external.subscribe(() => {})
    const off2 = external.subscribe(() => {})
    off1()
    off2()
    // Caller-owned external store must remain intact
    expect(destroyed).toBe(0)
    expect(listeners.size).toBe(0)

    // Owned store created from options is lazy until subscribed and survives re-subscribe
    const owned = nativeStore({ key: 'svelte-owned-lazy', initial: { count: 5 }, sync: false })
    expect(owned.key).toBe('svelte-owned-lazy')
    expect(owned.get()).toEqual({ count: 5 })
    const values: Array<{ count: number }> = []
    const unsub = owned.subscribe(v => values.push(v))
    owned.set({ count: 9 })
    expect(values).toEqual([{ count: 5 }, { count: 9 }])
    unsub()
    // Idempotent second unsubscribe
    unsub()
  })

  it('forwards { recursive } to nativeFs.mkdir and cleanOptions to nativeHttp.upload', async () => {
    const mkdirCalls: Array<{ path: string; opts: any }> = []
    const uploadCalls: Array<{ url: string; filePath: string; opts: any }> = []
    g.window = {
      addEventListener: () => {},
      removeEventListener: () => {},
      craft: {
        fs: {
          mkdir: async (path: string, opts?: any) => {
            mkdirCalls.push({ path, opts })
          },
        },
        http: {
          upload: async (url: string, filePath: string, opts?: any) => {
            uploadCalls.push({ url, filePath, opts })
            return { ok: true }
          },
        },
      },
    }

    await filesystem.mkdir('/app/nested', true)
    expect(mkdirCalls).toEqual([{ path: '/app/nested', opts: { recursive: true } }])

    await http.upload('https://example.com/up', '/tmp/a.png', {
      method: 'PUT',
      headers: { Authorization: 'Bearer tok' },
    })
    expect(uploadCalls).toEqual([{
      url: 'https://example.com/up',
      filePath: '/tmp/a.png',
      opts: { method: 'PUT', headers: { Authorization: 'Bearer tok' } },
    }])
  })

  it('haptic action catches bridge errors without unhandled promise rejection', async () => {
    let clickHandler: (() => Promise<void>) | null = null
    g.window = {
      addEventListener: () => {},
      removeEventListener: () => {},
      craft: {
        haptic: async () => {
          throw new Error('bridge offline')
        },
      },
    }
    const fakeNode = {
      addEventListener: (_type: string, fn: () => Promise<void>) => { clickHandler = fn },
      removeEventListener: () => {},
    } as unknown as HTMLElement

    const action = haptic(fakeNode, 'light')
    expect(clickHandler).not.toBeNull()
    await expect(clickHandler!()).resolves.toBeUndefined()
    action.destroy()
  })

  it('createWindowActions mutates only its scoped stores and not module singletons', async () => {
    const invoked: string[] = []
    g.window = {
      addEventListener: () => {},
      removeEventListener: () => {},
      craft: {
        invoke: async (method: string) => {
          invoked.push(method)
        },
      },
    }

    const scoped = createWindowStores()
    const actions = createWindowActions(scoped)
    await actions.maximize()
    expect(get(scoped.isMaximized)).toBe(true)
    expect(get(isMaximized)).toBe(false)
    expect(invoked).toContain('window.maximize')
  })

  it('encodes binary writeFile as base64 and decodes binary readFile to Uint8Array', async () => {
    const calls: Array<{ method: string; params: any }> = []
    g.window = {
      addEventListener: () => {},
      removeEventListener: () => {},
      craft: {
        invoke: async (method: string, params: any) => {
          calls.push({ method, params })
          if (method === 'fs.readBinaryFile') {
            return { data: Buffer.from([10, 20, 30]).toString('base64') }
          }
          return undefined
        },
      },
    }

    await filesystem.writeFile('/tmp/x.bin', new Uint8Array([1, 2, 3]), 'binary')
    expect(calls[0]!.method).toBe('fs.writeBinaryFile')
    expect(calls[0]!.params._binary).toBe(true)
    expect(typeof calls[0]!.params.data).toBe('string')
    expect(Buffer.from(calls[0]!.params.data, 'base64')).toEqual(Buffer.from([1, 2, 3]))

    const bytes = await filesystem.readFile('/tmp/x.bin', 'binary')
    expect(bytes).toBeInstanceOf(Uint8Array)
    expect(Array.from(bytes as Uint8Array)).toEqual([10, 20, 30])
  })

  it('createDatabase honors dbPath even when window.craft.db is present', async () => {
    const opened: string[] = []
    const invoked: Array<{ method: string; params: any }> = []
    g.window = {
      addEventListener: () => {},
      removeEventListener: () => {},
      craft: {
        db: {
          open: async (path: string) => { opened.push(path) },
          execute: async () => {},
          query: async () => [{ ok: 1 }],
          beginTransaction: async () => {},
          commit: async () => {},
          rollback: async () => {},
        },
        invoke: async (method: string, params: any) => {
          invoked.push({ method, params })
          return []
        },
      },
    }

    const myDb = createDatabase('/app/custom.db')
    expect(await myDb.query('SELECT 1')).toEqual([{ ok: 1 }])
    expect(opened).toEqual(['/app/custom.db'])

    // When window.craft.db has no open() method, fall back to invoke with { path: dbPath }
    delete g.window.craft.db.open
    const secondDb = createDatabase('/app/second.db')
    await secondDb.execute('CREATE TABLE t (id INT)')
    expect(invoked[0]).toEqual({
      method: 'db.execute',
      params: { path: '/app/second.db', sql: 'CREATE TABLE t (id INT)', params: [] },
    })
  })
})
