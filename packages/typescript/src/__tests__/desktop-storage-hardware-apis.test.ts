import { afterEach, describe, expect, it } from 'bun:test'
import { keychain } from '../api/keychain'
import { power } from '../api/power'
import { prefs, settings } from '../api/prefs'
import { screen, screenCapture, screenSharing } from '../api/screen'

const g = globalThis as Record<string, any>
const origWindow = g.window
const origLocalStorage = g.localStorage

afterEach(() => {
  if (origWindow === undefined)
    delete g.window
  else
    g.window = origWindow
  if (origLocalStorage === undefined)
    delete g.localStorage
  else
    g.localStorage = origLocalStorage
})

describe('prefs & settings API', () => {
  it('supports native prefs and JSON helpers', async () => {
    const store = new Map<string, string | number | boolean>()
    g.window = {
      craft: {
        prefs: {
          get: async (k: string, fb?: any) => (store.has(k) ? store.get(k) : fb),
          set: async (k: string, v: any) => {
            store.set(k, v)
          },
          delete: async (k: string) => store.delete(k),
          keys: async () => [...store.keys()],
          clear: async () => {
            const count = store.size
            store.clear()
            return count
          },
          info: async () => ({ domain: 'dev.craft.test' }),
        },
        settings: {
          onOpen: (cb: (e: any) => void) => {
            cb({ source: 'menu' })
            return () => {}
          },
          open: async () => {},
        },
      },
    }

    await prefs.set('theme', 'dark')
    await prefs.set('fontSize', 14)
    await prefs.setJson('recent', ['/a', '/b'])

    expect(await prefs.get('theme')).toBe('dark')
    expect(await prefs.get('fontSize', 12)).toBe(14)
    expect(await prefs.has('theme')).toBe(true)
    expect(await prefs.getJson<string[]>('recent', [])).toEqual(['/a', '/b'])
    expect(await prefs.keys()).toEqual(['theme', 'fontSize', 'recent'])
    expect(await prefs.info()).toEqual({ domain: 'dev.craft.test' })
    expect(await prefs.delete('theme')).toBe(true)
    expect(await prefs.clear()).toBe(2)

    const sources: string[] = []
    const off = settings.onOpen(e => sources.push(e.source ?? ''))
    off()
    expect(sources).toEqual(['menu'])
  })

  it('falls back to localStorage in standard browsers', async () => {
    delete g.window
    const backing = new Map<string, string>()
    g.localStorage = {
      get length() {
        return backing.size
      },
      key(i: number) {
        return [...backing.keys()][i] ?? null
      },
      getItem(k: string) {
        return backing.get(k) ?? null
      },
      setItem(k: string, v: string) {
        backing.set(k, v)
      },
      removeItem(k: string) {
        backing.delete(k)
      },
    }

    await prefs.set('compact', true)
    expect(await prefs.get('compact', false)).toBe(true)
    expect(await prefs.keys()).toEqual(['compact'])
    expect(await prefs.delete('compact')).toBe(true)
    expect(await prefs.get('compact', false)).toBe(false)
  })
})

describe('keychain API', () => {
  it('routes to desktop keychain and falls back to mobile secureStorage', async () => {
    const vault = new Map<string, string>()
    g.window = {
      craft: {
        keychain: {
          set: async (s: string, a: string, p: string) => {
            vault.set(`${s}/${a}`, p)
          },
          get: async (s: string, a: string) => vault.get(`${s}/${a}`) ?? null,
          delete: async (s: string, a: string) => {
            vault.delete(`${s}/${a}`)
          },
          has: async (s: string, a: string) => vault.has(`${s}/${a}`),
        },
      },
    }

    await keychain.set('com.example.app', 'token', 'secret-123')
    expect(await keychain.has('com.example.app', 'token')).toBe(true)
    expect(await keychain.get('com.example.app', 'token')).toBe('secret-123')
    await keychain.delete('com.example.app', 'token')
    expect(await keychain.get('com.example.app', 'token')).toBeNull()

    // Mobile fallback
    const mobileStore = new Map<string, string>()
    g.window = {
      craft: {
        secureStorage: {
          set: async (k: string, v: string) => {
            mobileStore.set(k, v)
          },
          get: async (k: string) => mobileStore.get(k) ?? null,
          remove: async (k: string) => {
            mobileStore.delete(k)
          },
        },
      },
    }

    await keychain.set('auth', 'refresh', 'mob-tok')
    expect(await keychain.has('auth', 'refresh')).toBe(true)
    expect(await keychain.get('auth', 'refresh')).toBe('mob-tok')
    await keychain.delete('auth', 'refresh')
    expect(await keychain.has('auth', 'refresh')).toBe(false)
  })
})

describe('screen, screenCapture, screenSharing, and power APIs', () => {
  it('delegates display, capture, sharing, and power queries cleanly', async () => {
    let sleepReason = ''
    let allowedSleep = false
    g.window = {
      craft: {
        screen: {
          getDisplays: async () => [{ id: '1', name: 'Main', width: 2560, height: 1440, scaleFactor: 2, isPrimary: true, bounds: { x: 0, y: 0, width: 2560, height: 1440 }, workArea: { x: 0, y: 25, width: 2560, height: 1415 } }],
          getPrimary: async () => ({ id: '1', name: 'Main', width: 2560, height: 1440, scaleFactor: 2, isPrimary: true, bounds: { x: 0, y: 0, width: 2560, height: 1440 }, workArea: { x: 0, y: 25, width: 2560, height: 1415 } }),
        },
        screenCapture: {
          captureScreen: async () => 'data:image/png;base64,AAA',
          captureWindow: async (id: number) => `win:${id}`,
          listWindows: async () => [{ id: 101, title: 'Craft' }],
        },
        screenSharing: {
          getState: async () => ({ isSharing: true, sources: ['Zoom'] }),
          watch: async () => {},
          unwatch: async () => {},
        },
        power: {
          isCharging: async () => true,
          isPluggedIn: async () => true,
          isLowPowerMode: async () => false,
          batteryLevel: async () => 0.85,
          batteryState: async () => 'charging',
          timeRemaining: async () => 45,
          thermalState: async () => 'nominal',
          uptimeSeconds: async () => 3600,
          preventSleep: async (r: string) => {
            sleepReason = r
          },
          allowSleep: async () => {
            allowedSleep = true
          },
        },
      },
    }

    expect((await screen.getDisplays()).length).toBe(1)
    expect((await screen.getPrimary())?.name).toBe('Main')
    expect(await screenCapture.captureScreen()).toBe('data:image/png;base64,AAA')
    expect(await screenCapture.captureWindow(101)).toBe('win:101')
    expect(await screenCapture.listWindows()).toEqual([{ id: 101, title: 'Craft' }])
    expect(await screenSharing.getState()).toEqual({ isSharing: true, sources: ['Zoom'] })

    expect(await power.isCharging()).toBe(true)
    expect(await power.isPluggedIn()).toBe(true)
    expect(await power.isLowPowerMode()).toBe(false)
    expect(await power.batteryLevel()).toBe(0.85)
    expect(await power.batteryState()).toBe('charging')
    expect(await power.timeRemaining()).toBe(45)
    expect(await power.thermalState()).toBe('nominal')
    expect(await power.uptimeSeconds()).toBe(3600)
    await power.preventSleep('Exporting video')
    await power.allowSleep()
    expect(sleepReason).toBe('Exporting video')
    expect(allowedSleep).toBe(true)
  })
})
