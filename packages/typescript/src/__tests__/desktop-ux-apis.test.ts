import { afterEach, describe, expect, it } from 'bun:test'
import { menu } from '../api/menu'
import { getCapabilities, getCapabilitiesSync, getHostPlatform, invoke, isCraft, onReady, supports, waitForReady } from '../api/runtime'
import { shortcuts } from '../api/shortcuts'
import { theme } from '../api/theme'

const g = globalThis as Record<string, any>
const origWindow = g.window
const origCraft = g.craft

afterEach(() => {
  if (origWindow === undefined)
    delete g.window
  else
    g.window = origWindow
  if (origCraft === undefined)
    delete g.craft
  else
    g.craft = origCraft
})

describe('runtime API', () => {
  it('detects Craft host, platform, capabilities, and supports()', async () => {
    delete g.window
    delete g.craft
    expect(isCraft()).toBe(false)
    expect(getHostPlatform()).toBe('web')
    expect(supports('fs.readFile')).toBe(false)
    expect(await getCapabilities()).toBeNull()

    const manifest = {
      namespaces: {
        fs: { status: 'declared' as const, actions: { readFile: { status: 'available' as const } } },
        updater: { status: 'unavailable' as const, reason: 'Sparkle not linked' },
      },
    }

    g.window = {
      craft: {
        getPlatform: () => 'darwin',
        capabilities: async () => manifest,
        capabilitiesSync: () => manifest,
        supports: (path: string) => path !== 'updater',
        invoke: async (method: string, params: unknown) => ({ method, params }),
      },
    }

    expect(isCraft()).toBe(true)
    expect(getHostPlatform()).toBe('macos')
    expect(await getCapabilities()).toEqual(manifest)
    expect(getCapabilitiesSync()).toEqual(manifest)
    expect(supports('fs.readFile')).toBe(true)
    expect(supports('updater')).toBe(false)
    expect(await invoke<{ method: string, params: { path: string } }>('fs.stat', { path: '/tmp' })).toEqual({ method: 'fs.stat', params: { path: '/tmp' } })
  })

  it('resolves waitForReady and onReady when craft:ready fires', async () => {
    const events = new EventTarget()
    g.window = {
      addEventListener: events.addEventListener.bind(events),
      removeEventListener: events.removeEventListener.bind(events),
      dispatchEvent: events.dispatchEvent.bind(events),
    }

    let readyFired = false
    const off = onReady(() => {
      readyFired = true
    })
    const pending = waitForReady(1000)

    g.window.craft = {}
    g.window.dispatchEvent(new CustomEvent('craft:ready'))

    expect(await pending).toBe(true)
    expect(readyFired).toBe(true)
    off()
  })
})

describe('menu API', () => {
  it('delegates menu mutations and action subscriptions to window.craft.menu', async () => {
    const calls: Array<[string, ...any[]]> = []
    let listener: ((event: any) => void) | null = null

    g.window = {
      craft: {
        menu: {
          set: async (opts: any) => calls.push(['set', opts]),
          setDock: async (opts: any) => calls.push(['setDock', opts]),
          addItem: async (menuId: string, item: any) => calls.push(['addItem', menuId, item]),
          removeItem: async (id: string) => calls.push(['removeItem', id]),
          enableItem: async (id: string) => calls.push(['enableItem', id]),
          disableItem: async (id: string) => calls.push(['disableItem', id]),
          checkItem: async (id: string) => calls.push(['checkItem', id]),
          uncheckItem: async (id: string) => calls.push(['uncheckItem', id]),
          setItemLabel: async (id: string, label: string) => calls.push(['setItemLabel', id, label]),
          clearDock: async () => calls.push(['clearDock']),
          onAction: (cb: (event: any) => void) => {
            listener = cb
            return () => {
              listener = null
            }
          },
        },
      },
    }

    await menu.set({ menus: [{ id: 'file', label: 'File', items: [{ id: 'save', label: 'Save', shortcut: 'CmdOrCtrl+S' }] }] })
    await menu.setDock({ items: [{ id: 'new-doc', label: 'New Document' }] })
    await menu.addItem('file', { id: 'export', label: 'Export' })
    await menu.disableItem('export')
    await menu.enableItem('export')
    await menu.checkItem('export')
    await menu.uncheckItem('export')
    await menu.setItemLabel('export', 'Export PDF')
    await menu.removeItem('export')
    await menu.clearDock()

    const received: string[] = []
    const off = menu.onAction(evt => received.push(evt.itemId ?? ''))
    listener!({ itemId: 'save' })
    off()

    expect(received).toEqual(['save'])
    expect(listener).toBeNull()
    expect(calls.map(c => c[0])).toEqual([
      'set',
      'setDock',
      'addItem',
      'disableItem',
      'enableItem',
      'checkItem',
      'uncheckItem',
      'setItemLabel',
      'removeItem',
      'clearDock',
    ])
  })
})

describe('shortcuts API', () => {
  it('binds, dispatches, and cleans up a global shortcut', async () => {
    const events = new EventTarget()
    const registered = new Set<string>()
    g.window = {
      addEventListener: events.addEventListener.bind(events),
      removeEventListener: events.removeEventListener.bind(events),
      dispatchEvent: events.dispatchEvent.bind(events),
      craft: {
        shortcuts: {
          register: async (id: string) => {
            registered.add(id)
          },
          unregister: async (id: string) => {
            registered.delete(id)
          },
          isRegistered: async (id: string) => registered.has(id),
          list: async () => [...registered].map(id => ({ id, accelerator: 'CmdOrCtrl+K' })),
          on: (cb: (evt: any) => void) => {
            const h = (e: Event) => cb((e as CustomEvent).detail)
            events.addEventListener('craft:shortcut', h)
            return () => events.removeEventListener('craft:shortcut', h)
          },
        },
      },
    }

    let fired = 0
    const dispose = await shortcuts.bind('quick-open', 'CmdOrCtrl+K', () => {
      fired++
    })

    expect(await shortcuts.isRegistered('quick-open')).toBe(true)
    expect(await shortcuts.list()).toEqual([{ id: 'quick-open', accelerator: 'CmdOrCtrl+K' }])

    events.dispatchEvent(new CustomEvent('craft:shortcut', { detail: { id: 'quick-open', accelerator: 'CmdOrCtrl+K' } }))
    events.dispatchEvent(new CustomEvent('craft:shortcut', { detail: { id: 'other' } }))
    expect(fired).toBe(1)

    await dispose()
    expect(await shortcuts.isRegistered('quick-open')).toBe(false)
    events.dispatchEvent(new CustomEvent('craft:shortcut', { detail: { id: 'quick-open' } }))
    expect(fired).toBe(1)
  })
})

describe('theme API', () => {
  it('reads theme and reacts to native craft.theme changes', async () => {
    let cb: ((info: any) => void) | null = null
    g.window = {
      craft: {
        theme: {
          get: () => ({ appearance: 'dark' }),
          onChange: (fn: (info: any) => void) => {
            cb = fn
            return () => {
              cb = null
            }
          },
        },
      },
    }

    expect(await theme.get()).toEqual({ appearance: 'dark', dark: true })
    expect(await theme.isDark()).toBe(true)

    const seen: string[] = []
    const off = theme.onChange(info => seen.push(info.appearance))
    cb!({ appearance: 'light' })
    off()

    expect(seen).toEqual(['light'])
    expect(cb).toBeNull()
  })
})
