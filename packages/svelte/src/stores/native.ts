import { derived, readable } from 'svelte/store'
import type { Readable, Writable } from 'svelte/store'
import { clipboard } from 'craft-native/clipboard'
import { dialog } from 'craft-native/dialog'
import { biometrics, network } from 'craft-native/mobile'
import { runtime, type CapabilitiesManifest } from 'craft-native/runtime'
import { createNativeStore, type NativeStore, type NativeStoreOptions } from 'craft-native/store'
import { viewport as nativeViewport, type KeyboardMetrics, type ViewportMetrics } from 'craft-native/viewport'
import {
  audio,
  coreml,
  createNavigationStack,
  createOfflineQueue,
  createVirtualList,
  deepLink,
  dragDrop,
  focusMode,
  handoff,
  menubar,
  payments,
  prefs,
  printer,
  shortcuts,
  speechRecognition,
  theme as nativeTheme,
  vision,
  type ThemeAppearance,
} from 'craft-native/client'

const DEFAULT_VIEWPORT_METRICS: ViewportMetrics = {
  width: 0,
  height: 0,
  scale: 1,
  formFactor: 'desktop',
  sizeClass: 'regular',
  orientation: 'landscape',
  isTouch: false,
  safeArea: { top: 0, right: 0, bottom: 0, left: 0 },
  tabBarHeight: 0,
  floatingActionsHeight: 0,
  keyboardHeight: 0,
  isKeyboardVisible: false,
  windowControls: null,
}

/**
 * Reactive store tracking the OS light/dark appearance across desktop, mobile, and browsers.
 */
export const theme: Readable<ThemeAppearance> = /*#__PURE__*/ readable<ThemeAppearance>('light', (set) => {
  if (typeof window === 'undefined') return () => {}

  let active = true
  nativeTheme.get().then((info) => {
    if (active) set(info.appearance)
  }).catch(() => {})

  const off = nativeTheme.onChange((info) => {
    if (active) set(info.appearance)
  })

  return () => {
    active = false
    off()
  }
})

/**
 * Derived boolean store for dark mode.
 */
export const isDark: Readable<boolean> = /*#__PURE__*/ derived(theme, $theme => $theme === 'dark')

/**
 * Reactive store emitting the initial and most recent deep-link URL.
 */
export const deepLinkUrl: Readable<string | null> = /*#__PURE__*/ readable<string | null>(null, (set) => {
  if (typeof window === 'undefined') return () => {}

  let active = true
  deepLink.getInitialUrl().then((url) => {
    if (active && url) set(url)
  }).catch(() => {})

  const off = deepLink.onUrl(({ url }) => {
    if (active) set(url)
  })

  return () => {
    active = false
    off()
  }
})

/**
 * Reactive store holding the host's live capability manifest.
 */
export const capabilities: Readable<CapabilitiesManifest | null> = /*#__PURE__*/ readable<CapabilitiesManifest | null>(
  null,
  (set) => {
    if (typeof window === 'undefined') return () => {}
    const sync = runtime.getCapabilitiesSync()
    if (sync) set(sync)
    let active = true
    runtime.getCapabilities().then((manifest) => {
      if (active) set(manifest)
    }).catch(() => {})
    return () => {
      active = false
    }
  },
)

/**
 * Reactive store emitting live adaptive viewport metrics across phone, tablet, and desktop.
 */
export const viewport: Readable<ViewportMetrics> = /*#__PURE__*/ readable<ViewportMetrics>(
  DEFAULT_VIEWPORT_METRICS,
  (set) => {
    if (typeof window === 'undefined') return () => {}
    set(nativeViewport.getMetrics())
    return nativeViewport.onChange(set)
  },
)

/**
 * Reactive store tracking virtual keyboard visibility and height on mobile/tablet.
 */
export const keyboard: Readable<KeyboardMetrics> = /*#__PURE__*/ readable<KeyboardMetrics>(
  { visible: false, height: 0 },
  (set) => {
    if (typeof window === 'undefined') return () => {}
    const m = nativeViewport.getMetrics()
    set({ visible: m.isKeyboardVisible, height: m.keyboardHeight })
    return nativeViewport.onKeyboard(set)
  },
)

/**
 * Reactive store tracking network reachability across iOS, Android, desktop, and web.
 */
export const networkStatus: Readable<{ type: string; isConnected: boolean }> = /*#__PURE__*/ readable<{ type: string; isConnected: boolean }>(
  { type: 'unknown', isConnected: true },
  (set) => {
    if (typeof window === 'undefined') return () => {}
    if (typeof navigator !== 'undefined') {
      set({ type: 'unknown', isConnected: navigator.onLine })
    }
    let active = true
    network.getStatus().then((s) => {
      if (active) set(s)
    }).catch(() => {})
    const off = network.onChange((s) => {
      if (active) set(s)
    })
    return () => {
      active = false
      off()
    }
  },
)

export interface SvelteNativeStore<T> extends Writable<T> {
  readonly key: string
  get: () => T
  patch: (partial: Partial<T>) => void
  reset: () => void
  flush: () => void
  destroy: () => void
}

function isNativeStoreInstance<T>(value: NativeStoreOptions<T> | NativeStore<T>): value is NativeStore<T> {
  return typeof (value as NativeStore<T>).get === 'function' && typeof (value as NativeStore<T>).subscribe === 'function'
}

/**
 * Create a Svelte `Writable`-compatible persisted store with cross-window sync.
 * Owned stores are instantiated lazily when first subscribed (or mutated) and
 * destroyed automatically when the active subscriber count drops to 0.
 * Caller-owned external `NativeStore` instances are never destroyed by this
 * wrapper on unsubscribe.
 */
export function nativeStore<T>(optionsOrStore: NativeStoreOptions<T> | NativeStore<T>): SvelteNativeStore<T> {
  const owned = !isNativeStoreInstance(optionsOrStore)
  let store: NativeStore<T> | null = owned ? null : (optionsOrStore as NativeStore<T>)
  let subscriberCount = 0

  const ensureStore = (): NativeStore<T> => {
    if (!store) {
      store = createNativeStore(optionsOrStore as NativeStoreOptions<T>)
    }
    return store
  }

  return {
    get key() {
      return store ? store.key : (optionsOrStore as NativeStoreOptions<T>).key
    },
    get: () => {
      if (store) return store.get()
      const init = (optionsOrStore as NativeStoreOptions<T>).initial
      return typeof init === 'function' ? (init as () => T)() : init
    },
    set: (next: T) => ensureStore().set(next),
    update: (updater: (current: T) => T) => ensureStore().update(updater),
    patch: (partial: Partial<T>) => ensureStore().patch(partial),
    reset: () => ensureStore().reset(),
    flush: () => ensureStore().flush(),
    destroy: () => {
      if (owned && store) {
        store.destroy()
        store = null
      }
    },
    subscribe(run: (value: T) => void): () => void {
      const currentStore = ensureStore()
      subscriberCount++
      run(currentStore.get())
      const off = currentStore.subscribe(next => run(next))
      let active = true
      return () => {
        if (!active) return
        active = false
        off()
        subscriberCount--
        if (subscriberCount === 0 && owned) {
          currentStore.destroy()
          if (store === currentStore) {
            store = null
          }
        }
      }
    },
  }
}

export {
  audio as nativeAudio,
  biometrics as nativeBiometrics,
  clipboard as nativeClipboard,
  coreml as nativeCoreML,
  createNativeStore,
  createNavigationStack,
  createOfflineQueue,
  createVirtualList,
  dialog as nativeDialog,
  dragDrop as nativeDragDrop,
  focusMode as nativeFocusMode,
  handoff as nativeHandoff,
  menubar as nativeMenubar,
  payments as nativePayments,
  prefs as nativePrefs,
  printer as nativePrinter,
  shortcuts as nativeShortcuts,
  speechRecognition as nativeSpeechRecognition,
  vision as nativeVision,
}

/**
 * Subscribe to native OS file drops onto the Craft window.
 */
export function onFileDrop(callback: (paths: string[]) => void): () => void {
  return dragDrop.onFileDrop(({ paths }) => callback(paths))
}
