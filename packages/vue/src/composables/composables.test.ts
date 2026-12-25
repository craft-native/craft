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
} from '../craft-bridge.js'
import * as vueBindings from '../index.js'
import { useNativeStore, useVirtualList } from './useNative.js'

const g = globalThis as Record<string, any>
const origWindow = g.window

afterEach(() => {
  if (origWindow === undefined) delete g.window
  else g.window = origWindow
})

describe('@craft-native/vue composables and bridge helpers', () => {
  it('exposes all public composables as functions', () => {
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
      expect(typeof (vueBindings as Record<string, unknown>)[name]).toBe('function')
    }
  })

  it('useVirtualList computes reactive visible ranges and updates item measurements', () => {
    const list = useVirtualList({ totalCount: 100, estimateRowHeight: 40, overscan: 2 })
    list.viewportHeight.value = 200
    list.scrollTop.value = 0

    const first = list.range.value
    expect(first.startIndex).toBe(0)
    expect(first.endIndex).toBeGreaterThanOrEqual(4)
    expect(first.totalHeight).toBe(4000)

    expect(list.measureItem(0, 80)).toBe(true)
    expect(list.range.value.totalHeight).toBe(4040)

    list.setTotalCount(20)
    expect(list.range.value.totalHeight).toBe(840)

    const targetOffset = list.scrollToIndex(10, 'start')
    expect(targetOffset).toBeGreaterThan(0)
  })

  it('useNativeStore stays SSR-safe before mount and reads external stores synchronously', () => {
    let current = { count: 3 }
    const external = {
      key: 'vue-external',
      get: () => current,
      set: (next: { count: number }) => { current = next },
      update: (fn: (c: { count: number }) => { count: number }) => { current = fn(current) },
      patch: (partial: Partial<{ count: number }>) => { current = { ...current, ...partial } },
      reset: () => { current = { count: 0 } },
      flush: () => {},
      select: () => () => {},
      subscribe: () => () => {},
      destroy: () => {},
    }

    const fromExternal = useNativeStore(external)
    expect(fromExternal.state.value).toEqual({ count: 3 })
    expect(fromExternal.store.value).toBe(external)

    const fromOptions = useNativeStore({ key: 'vue-owned-ssr', initial: () => ({ count: 7 }), sync: false })
    expect(fromOptions.state.value).toEqual({ count: 7 })
    expect(fromOptions.store.value).toBeNull()
  })

  it('subscribeCraftReady, platform/device caching, permissions, and capability matching work cleanly', async () => {
    delete g.window
    expect(getCraftGlobal()).toBeNull()

    const listeners = new Map<string, Set<EventListener>>()
    let added = 0
    let removed = 0
    g.window = {
      addEventListener: (event: string, fn: EventListener) => {
        added++
        if (!listeners.has(event)) listeners.set(event, new Set())
        listeners.get(event)!.add(fn)
      },
      removeEventListener: (event: string, fn: EventListener) => {
        removed++
        listeners.get(event)?.delete(fn)
      },
    }

    let readyCalls = 0
    const off1 = subscribeCraftReady(() => { readyCalls++ })
    const off2 = subscribeCraftReady(() => { readyCalls++ })
    expect(added).toBe(1)
    for (const fn of listeners.get('craft:ready') ?? []) fn(new Event('craft:ready'))
    expect(readyCalls).toBe(2)
    off1()
    off2()
    expect(removed).toBe(1)

    const toasts: Array<[string, string]> = []
    const haptics: string[] = []
    const mockCraft = {
      getPlatform: async () => ({ platform: 'ios', version: '18.2' }),
      getDeviceInfo: async () => ({ platform: 'ios', model: 'iPhone', os_version: '18.2' }),
      showToast: async (msg: string, dur: string) => { toasts.push([msg, dur]) },
      haptic: async (style: string) => { haptics.push(style) },
      requestPermission: async (perm: string) => ({ granted: perm === 'notifications', message: 'ok' }),
    } as unknown as CraftAPI

    expect(await fetchPlatformInfo(mockCraft)).toEqual({ platform: 'ios', version: '18.2' })
    expect(getCachedPlatform(mockCraft)).toEqual({ platform: 'ios', version: '18.2' })
    expect(await fetchDeviceInfo(mockCraft)).toEqual({ platform: 'ios', model: 'iPhone', os_version: '18.2' })
    expect(getCachedDeviceInfo(mockCraft)).toEqual({ platform: 'ios', model: 'iPhone', os_version: '18.2' })

    await showCraftToast(mockCraft, 'Saved', 'short')
    await triggerCraftHaptic(mockCraft, 'medium')
    expect(toasts).toEqual([['Saved', 'short']])
    expect(haptics).toEqual(['medium'])
    expect(await requestCraftPermission(mockCraft, 'notifications')).toEqual({ granted: true, message: 'ok' })

    const domReceived: unknown[] = []
    const unsubDom = subscribeCraftEvent(mockCraft, 'craft:custom', payload => domReceived.push(payload))
    for (const fn of listeners.get('craft:custom') ?? []) fn(new CustomEvent('craft:custom', { detail: { ok: 1 } }))
    unsubDom()
    expect(domReceived).toEqual([{ ok: 1 }])

    const manifest = {
      version: '0.0.610',
      platform: 'ios',
      namespaces: {
        camera: { status: 'available', actions: { capture: { status: 'available' }, scan: { status: 'unavailable' } } },
      },
    } as unknown as CapabilitiesManifest

    expect(evaluateCapabilitySupport(manifest, 'camera.capture')).toBe(true)
    expect(evaluateCapabilitySupport(manifest, 'camera.scan')).toBe(false)
    expect(stripFunctionProps({ a: 1, fn: () => {} })).toEqual({ a: 1 })
  })
})
