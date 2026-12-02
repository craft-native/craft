import { afterEach, describe, expect, it } from 'bun:test'
import { get } from 'svelte/store'
import { createDatabase } from './api/database.js'
import { filesystem } from './api/filesystem.js'
import { nativeStore } from './stores/native.js'
import { createWindowActions, createWindowStores, isMaximized } from './stores/window.js'

const g = globalThis as Record<string, any>
const origWindow = g.window

afterEach(() => {
  if (origWindow === undefined) delete g.window
  else g.window = origWindow
})

describe('Svelte adapter Pass 2 fixes', () => {
  it('calls store.destroy() when nativeStore subscriber count drops to 0', () => {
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

    const s = nativeStore(mockStore)
    const off1 = s.subscribe(() => {})
    const off2 = s.subscribe(() => {})
    expect(destroyed).toBe(0)
    off1()
    expect(destroyed).toBe(0)
    off2()
    expect(destroyed).toBe(1)
    // Idempotent second unsubscribe
    off2()
    expect(destroyed).toBe(1)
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
