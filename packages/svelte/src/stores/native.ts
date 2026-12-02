import { derived, readable } from 'svelte/store'
import type { Readable, Writable } from 'svelte/store'
import {
  audio,
  biometrics,
  clipboard,
  coreml,
  createNativeStore,
  createNavigationStack,
  createOfflineQueue,
  createVirtualList,
  deepLink,
  dialog,
  dragDrop,
  focusMode,
  handoff,
  menubar,
  network,
  payments,
  prefs,
  printer,
  runtime,
  shortcuts,
  speechRecognition,
  theme as nativeTheme,
  viewport as nativeViewport,
  vision,
  type CapabilitiesManifest,
  type KeyboardMetrics,
  type NativeStore,
  type NativeStoreOptions,
  type ThemeAppearance,
  type ViewportMetrics,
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
 * Automatically calls `store.destroy()` when the active subscriber count drops
 * to 0 (and recreates an owned store cleanly if subscribed again later).
 */
export function nativeStore<T>(optionsOrStore: NativeStoreOptions<T> | NativeStore<T>): SvelteNativeStore<T> {
  const owned = !isNativeStoreInstance(optionsOrStore)
  let store: NativeStore<T> = owned
    ? createNativeStore(optionsOrStore as NativeStoreOptions<T>)
    : (optionsOrStore as NativeStore<T>)
  let destroyed = false
  let subscriberCount = 0

  const ensureStore = (): NativeStore<T> => {
    if (destroyed && owned) {
      store = createNativeStore(optionsOrStore as NativeStoreOptions<T>)
      destroyed = false
    }
    return store
  }

  return {
    get key() {
      return store.key
    },
    get: () => ensureStore().get(),
    set: (next: T) => ensureStore().set(next),
    update: (updater: (current: T) => T) => ensureStore().update(updater),
    patch: (partial: Partial<T>) => ensureStore().patch(partial),
    reset: () => ensureStore().reset(),
    flush: () => ensureStore().flush(),
    destroy: () => {
      if (!destroyed) {
        destroyed = true
        store.destroy()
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
        if (subscriberCount === 0 && !destroyed) {
          destroyed = true
          currentStore.destroy()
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
