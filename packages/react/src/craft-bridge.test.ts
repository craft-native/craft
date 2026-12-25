import { afterEach, describe, expect, it } from 'bun:test'
import type { CraftBindingsAPI as CraftAPI } from 'craft-native'
import type { CapabilitiesManifest } from 'craft-native/runtime'
import {
  evaluateCapabilitySupport,
  fetchDeviceInfo,
  fetchPlatformInfo,
  getCachedDeviceInfo,
  getCachedPlatform,
  getCraftGlobal,
  requestCraftPermission,
  showCraftToast,
  stripFunctionProps,
  subscribeCraftEvent,
  subscribeCraftReady,
  triggerCraftHaptic,
} from './craft-bridge.js'
import * as reactBindings from './index.js'

const g = globalThis as Record<string, any>
const origWindow = g.window

afterEach(() => {
  if (origWindow === undefined) delete g.window
  else g.window = origWindow
})

describe('@craft-native/react bridge helpers and public exports', () => {
  it('exposes all public hooks as functions', () => {
    for (const name of [
      'useCraft',
      'usePlatform',
      'useDeviceInfo',
      'useToast',
      'useHaptic',
      'usePermission',
      'useCraftEvent',
      'useCraftInvoke',
      'useIsMobile',
      'useIsDesktop',
      'useWindow',
      'useTray',
      'useNotification',
      'useFileSystem',
      'useDatabase',
      'useHttp',
      'useTheme',
      'useClipboard',
      'useDialog',
      'useDeepLink',
      'useShortcut',
      'useFileDrop',
      'usePrefs',
      'useCapabilities',
      'usePayments',
      'usePrinter',
      'useViewport',
      'useKeyboard',
      'useNetwork',
      'useBiometrics',
      'useAudio',
      'useFocusMode',
      'useVirtualList',
      'useNavigation',
      'useOfflineQueue',
      'useNativeStore',
      'useSpeechRecognition',
    ]) {
      expect(typeof (reactBindings as Record<string, unknown>)[name]).toBe('function')
    }
  })

  it('subscribeCraftReady attaches one shared DOM listener and detaches when last subscriber leaves', () => {
    delete g.window
    expect(getCraftGlobal()).toBeNull()
    const noop = subscribeCraftReady(() => {})
    noop()

    const listeners = new Map<string, Set<EventListener>>()
    let addCount = 0
    let removeCount = 0
    g.window = {
      addEventListener: (event: string, fn: EventListener) => {
        addCount++
        if (!listeners.has(event)) listeners.set(event, new Set())
        listeners.get(event)!.add(fn)
      },
      removeEventListener: (event: string, fn: EventListener) => {
        removeCount++
        listeners.get(event)?.delete(fn)
      },
    }

    let firedA = 0
    let firedB = 0
    const offA = subscribeCraftReady(() => { firedA++ })
    const offB = subscribeCraftReady(() => { firedB++ })
    expect(addCount).toBe(1)

    for (const fn of listeners.get('craft:ready') ?? []) fn(new Event('craft:ready'))
    expect(firedA).toBe(1)
    expect(firedB).toBe(1)

    offA()
    expect(removeCount).toBe(0)
    offB()
    expect(removeCount).toBe(1)
  })

  it('caches platform and device info per Craft instance and evicts rejected promises', async () => {
    let platformCalls = 0
    const mockCraft = {
      getPlatform: async () => {
        platformCalls++
        return { platform: 'macos', version: '15.0' }
      },
      getDeviceInfo: async () => ({ platform: 'macos', model: 'MacBookPro', os_version: '15.0' }),
    } as unknown as CraftAPI

    expect(getCachedPlatform(mockCraft)).toBeNull()
    expect(getCachedDeviceInfo(mockCraft)).toBeNull()

    const [p1, p2] = await Promise.all([fetchPlatformInfo(mockCraft), fetchPlatformInfo(mockCraft)])
    expect(platformCalls).toBe(1)
    expect(p1).toEqual({ platform: 'macos', version: '15.0' })
    expect(p2).toEqual(p1)
    expect(getCachedPlatform(mockCraft)).toEqual(p1)

    const info = await fetchDeviceInfo(mockCraft)
    expect(info).toEqual({ platform: 'macos', model: 'MacBookPro', os_version: '15.0' })
    expect(getCachedDeviceInfo(mockCraft)).toEqual(info)

    // String getPlatform return is normalized cleanly
    const stringCraft = { getPlatform: () => 'ios' } as unknown as CraftAPI
    expect(await fetchPlatformInfo(stringCraft)).toEqual({ platform: 'ios', version: '' })

    // Failed promise is evicted so a subsequent retry can succeed
    let attempts = 0
    const flakyCraft = {
      getDeviceInfo: async () => {
        attempts++
        if (attempts === 1) throw new Error('temporary')
        return { platform: 'ios', model: 'iPhone', os_version: '18.0' }
      },
    } as unknown as CraftAPI
    await expect(fetchDeviceInfo(flakyCraft)).rejects.toThrow('temporary')
    expect(await fetchDeviceInfo(flakyCraft)).toEqual({ platform: 'ios', model: 'iPhone', os_version: '18.0' })
  })

  it('delegates toast, haptic, permission, and event subscriptions cleanly', async () => {
    const toasts: Array<[string, string]> = []
    const haptics: string[] = []
    const events = new Map<string, Set<(...args: any[]) => void>>()
    const mockCraft = {
      showToast: async (msg: string, dur: string) => { toasts.push([msg, dur]) },
      haptic: async (style: string) => { haptics.push(style) },
      requestPermission: async (perm: string) => ({ granted: perm === 'camera', message: 'ok' }),
      on: (ev: string, cb: (...args: any[]) => void) => {
        if (!events.has(ev)) events.set(ev, new Set())
        events.get(ev)!.add(cb)
      },
      off: (ev: string, cb: (...args: any[]) => void) => {
        events.get(ev)?.delete(cb)
      },
    } as unknown as CraftAPI

    await showCraftToast(mockCraft, 'Done', 'long')
    expect(toasts).toEqual([['Done', 'long']])

    await triggerCraftHaptic(mockCraft, 'heavy')
    expect(haptics).toEqual(['heavy'])

    // CAPABILITY_DISABLED haptic errors are swallowed; other errors propagate
    const disabledHaptic = {
      haptic: async () => {
        const err = new Error('disabled') as Error & { code: string }
        err.code = 'CAPABILITY_DISABLED'
        throw err
      },
    } as unknown as CraftAPI
    await expect(triggerCraftHaptic(disabledHaptic, 'light')).resolves.toBeUndefined()

    const failingHaptic = {
      haptic: async () => { throw new Error('unexpected') },
    } as unknown as CraftAPI
    await expect(triggerCraftHaptic(failingHaptic, 'light')).rejects.toThrow('unexpected')

    expect(await requestCraftPermission(mockCraft, 'camera')).toEqual({ granted: true, message: 'ok' })
    expect(await requestCraftPermission(mockCraft, 'mic')).toEqual({ granted: false, message: 'ok' })

    const received: unknown[] = []
    const unsub = subscribeCraftEvent(mockCraft, 'custom', payload => received.push(payload))
    for (const cb of events.get('custom') ?? []) cb({ id: 1 })
    unsub()
    for (const cb of events.get('custom') ?? []) cb({ id: 2 })
    expect(received).toEqual([{ id: 1 }])
  })

  it('evaluates capability manifest paths and strips non-serializable function props', () => {
    const manifest = {
      version: '0.0.610',
      platform: 'macos',
      namespaces: {
        fs: {
          status: 'available',
          actions: {
            readFile: { status: 'available' },
            watch: { status: 'unavailable' },
          },
        },
        biometrics: {
          status: 'unavailable',
          actions: {},
        },
        tray: {
          status: 'declared',
          actions: {},
        },
      },
    } as unknown as CapabilitiesManifest

    expect(evaluateCapabilitySupport(manifest, 'fs')).toBe(true)
    expect(evaluateCapabilitySupport(manifest, 'fs.readFile')).toBe(true)
    expect(evaluateCapabilitySupport(manifest, 'fs.watch')).toBe(false)
    expect(evaluateCapabilitySupport(manifest, 'biometrics')).toBe(false)
    expect(evaluateCapabilitySupport(manifest, 'tray')).toBe(true)

    expect(stripFunctionProps({ method: 'POST', timeout: 5000, onProgress: () => {} })).toEqual({
      method: 'POST',
      timeout: 5000,
    })
  })
})
