import { afterEach, describe, expect, it } from 'bun:test'
import { get } from 'svelte/store'
import { haptic } from '../actions/haptic.js'
import { showToast } from '../actions/toast.js'
import { filesystem } from '../api/filesystem.js'
import { http } from '../api/http.js'
import { createTrayStore, trayActions, trayVisible } from './tray.js'
import { createWindowActions, createWindowStores } from './window.js'

const g = globalThis as Record<string, any>
const origWindow = g.window

afterEach(() => {
  trayVisible.set(false)
  if (origWindow === undefined) delete g.window
  else g.window = origWindow
})

describe('Svelte stores, actions, and API helpers', () => {
  it('trayActions manages tray visibility and forwards bridge commands', async () => {
    const calls: Array<{ method: string; params: any }> = []
    g.window = {
      addEventListener: () => {},
      removeEventListener: () => {},
      craft: {
        invoke: async (method: string, params?: any) => {
          calls.push({ method, params })
        },
      },
    }

    const isolated = createTrayStore()
    expect(get(isolated)).toBe(false)

    await trayActions.create('icon.png', 'Craft')
    expect(get(trayVisible)).toBe(true)
    expect(get(isolated)).toBe(false)

    await trayActions.setIcon('next.png')
    await trayActions.setTooltip('Updated')
    await trayActions.setTitle('Status')
    await trayActions.setMenu([{ id: 'quit', label: 'Quit' }])
    await trayActions.destroy()
    expect(get(trayVisible)).toBe(false)
    expect(calls.map(c => c.method)).toEqual([
      'tray.show',
      'tray.setIcon',
      'tray.setTooltip',
      'tray.setIcon',
      'tray.setTooltip',
      'tray.setTitle',
      'tray.setMenu',
      'tray.destroy',
    ])
  })

  it('createWindowActions updates scoped stores and forwards window commands', async () => {
    const calls: string[] = []
    g.window = {
      addEventListener: () => {},
      removeEventListener: () => {},
      craft: {
        invoke: async (method: string) => {
          calls.push(method)
        },
      },
    }

    const stores = createWindowStores()
    const actions = createWindowActions(stores)

    await actions.setTitle('Demo')
    await actions.setSize(800, 600)
    await actions.setPosition(10, 20)
    await actions.minimize()
    expect(get(stores.isMinimized)).toBe(true)

    await actions.restore()
    expect(get(stores.isMinimized)).toBe(false)
    expect(get(stores.isMaximized)).toBe(false)

    await actions.toggleFullscreen()
    expect(get(stores.isFullscreen)).toBe(true)
    await actions.toggleFullscreen()
    expect(get(stores.isFullscreen)).toBe(false)

    await actions.center()
    await actions.setAlwaysOnTop(true)
    await actions.close()

    expect(calls).toContain('window.setTitle')
    expect(calls).toContain('window.setSize')
    expect(calls).toContain('window.setPosition')
    expect(calls).toContain('window.minimize')
    expect(calls).toContain('window.restore')
    expect(calls).toContain('window.toggleFullscreen')
    expect(calls).toContain('window.center')
    expect(calls).toContain('window.setAlwaysOnTop')
    expect(calls).toContain('window.close')
  })

  it('haptic action updates its feedback type and showToast delegates safely', async () => {
    const haptics: string[] = []
    const toasts: Array<{ message: string; duration: string }> = []
    let clickHandler: (() => Promise<void>) | null = null
    let removed = false

    g.window = {
      addEventListener: () => {},
      removeEventListener: () => {},
      craft: {
        haptic: async (type: string) => { haptics.push(type) },
        showToast: async (message: string, duration: string) => { toasts.push({ message, duration }) },
      },
    }
    const fakeNode = {
      addEventListener: (_type: string, fn: () => Promise<void>) => { clickHandler = fn },
      removeEventListener: () => { removed = true },
    } as unknown as HTMLElement

    const action = haptic(fakeNode, 'light')
    await clickHandler!()
    action.update('heavy')
    await clickHandler!()
    action.destroy()

    expect(haptics).toEqual(['light', 'heavy'])
    expect(removed).toBe(true)

    await showToast('Saved', 'long')
    expect(toasts).toEqual([{ message: 'Saved', duration: 'long' }])
  })

  it('filesystem and http helpers handle invoke fallbacks cleanly', async () => {
    const calls: Array<{ method: string; params: any }> = []
    g.window = {
      addEventListener: () => {},
      removeEventListener: () => {},
      craft: {
        invoke: async (method: string, params?: any) => {
          calls.push({ method, params })
          if (method === 'fs.exists') return { exists: true }
          if (method === 'fs.readDir') return { entries: [{ name: 'a.txt', isDirectory: false }] }
          if (method === 'fs.stat') return { size: 42 }
          if (method === 'http.fetch') return { ok: true }
          return undefined
        },
      },
    }

    expect(await filesystem.exists('/app/a.txt')).toBe(true)
    expect(await filesystem.readDir('/app')).toEqual([{ name: 'a.txt', isDirectory: false }])
    expect(await filesystem.stat('/app/a.txt')).toEqual({ size: 42 })
    await filesystem.remove('/app/a.txt')
    await filesystem.remove('/app/dir', true)
    expect(await http.fetch<{ ok: boolean }>('https://example.com')).toEqual({ ok: true })
    await http.download('https://example.com/a.bin', '/tmp/a.bin')

    expect(calls.map(c => c.method)).toEqual([
      'fs.exists',
      'fs.readDir',
      'fs.stat',
      'fs.deleteFile',
      'fs.rmdir',
      'http.fetch',
      'http.download',
    ])
  })
})
