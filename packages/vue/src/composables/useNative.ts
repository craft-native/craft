import { computed, onMounted, onUnmounted, ref, shallowRef, type ShallowRef } from 'vue'
import { clipboard } from 'craft-native/clipboard'
import { dialog } from 'craft-native/dialog'
import { biometrics, network } from 'craft-native/mobile'
import { runtime, type CapabilitiesManifest } from 'craft-native/runtime'
import { createNativeStore, type NativeStore, type NativeStoreOptions } from 'craft-native/store'
import { viewport, type KeyboardMetrics, type ViewportMetrics } from 'craft-native/viewport'
import {
  audio,
  createNavigationStack,
  createOfflineQueue,
  createVirtualList,
  deepLink,
  dragDrop,
  focusMode,
  payments,
  prefs,
  printer,
  shortcuts,
  speechRecognition,
  theme,
  type EscPosEncodeOptions,
  type KitchenTicket,
  type NativePaymentCapabilities,
  type NativePaymentRequest,
  type NavigationEntry,
  type NavigationStack,
  type NavigationStackOptions,
  type OfflineQueue,
  type OfflineQueueOptions,
  type OfflineQueueStatus,
  type ShortcutEvent,
  type ShortcutOptions,
  type SpeechRecognitionOptions,
  type ThemeAppearance,
  type VirtualListOptions,
} from 'craft-native/client'
import { evaluateCapabilitySupport } from '../craft-bridge.js'

/**
 * Reactive OS light/dark theme composable across desktop, mobile, and browsers.
 */
export function useTheme() {
  const appearance = ref<ThemeAppearance>('light')
  const isDark = computed(() => appearance.value === 'dark')
  let off: (() => void) | null = null
  let isActive = true

  onMounted(() => {
    isActive = true
    theme.get().then((info) => {
      if (isActive) appearance.value = info.appearance
    }).catch(() => {})
    off = theme.onChange((info) => {
      if (isActive) appearance.value = info.appearance
    })
  })

  onUnmounted(() => {
    isActive = false
    off?.()
    off = null
  })

  return { appearance, isDark }
}

/**
 * Composable for native clipboard operations (with browser fallback).
 */
export function useClipboard() {
  return {
    readText: (): Promise<string> => clipboard.readText(),
    writeText: (text: string): Promise<void> => clipboard.writeText(text),
    readHTML: (): Promise<string> => clipboard.readHTML(),
    writeHTML: (html: string): Promise<void> => clipboard.writeHTML(html),
    clear: (): Promise<void> => clipboard.clear(),
    historySnapshot: (since?: number) => clipboard.historySnapshot(since),
  }
}

/**
 * Composable for native dialogs, file pickers, color picker, and folder access.
 */
export function useDialog() {
  return {
    openFile: dialog.openFile,
    openFolder: dialog.openFolder,
    saveFile: dialog.saveFile,
    showAlert: dialog.showAlert,
    showConfirm: dialog.showConfirm,
    showPrompt: dialog.showPrompt,
    requestFolderAccess: dialog.requestFolderAccess,
    grantedFolders: dialog.grantedFolders,
    revokeFolderAccess: dialog.revokeFolderAccess,
    showColorPicker: dialog.showColorPicker,
  }
}

/**
 * Reactive deep-link composable across desktop and mobile.
 */
export function useDeepLink(onUrl?: (url: string) => void) {
  const initialUrl = ref<string | null>(null)
  const lastUrl = ref<string | null>(null)
  let off: (() => void) | null = null
  let isActive = true

  onMounted(() => {
    isActive = true
    deepLink.getInitialUrl().then((url) => {
      if (!isActive || !url) return
      initialUrl.value = url
      lastUrl.value = url
      onUrl?.(url)
    }).catch(() => {})
    off = deepLink.onUrl(({ url }) => {
      if (!isActive) return
      lastUrl.value = url
      onUrl?.(url)
    })
  })

  onUnmounted(() => {
    isActive = false
    off?.()
    off = null
  })

  return { initialUrl, lastUrl }
}

/**
 * Register a global OS shortcut scoped to the current component lifecycle.
 */
export function useShortcut(
  id: string,
  accelerator: string,
  handler: (event: ShortcutEvent) => void,
  options?: ShortcutOptions,
) {
  let dispose: (() => Promise<void>) | null = null
  let unmounted = false

  onMounted(() => {
    shortcuts.bind(id, accelerator, handler, options)
      .then((fn) => {
        if (unmounted) void fn()
        else dispose = fn
      })
      .catch(() => {})
  })

  onUnmounted(() => {
    unmounted = true
    if (dispose) void dispose()
    dispose = null
  })
}

/**
 * Subscribe to native OS file drops scoped to the current component lifecycle.
 */
export function useFileDrop(onDrop: (paths: string[]) => void) {
  let off: (() => void) | null = null

  onMounted(() => {
    off = dragDrop.onFileDrop(({ paths }) => onDrop(paths))
  })

  onUnmounted(() => {
    off?.()
    off = null
  })
}

/**
 * Composable for native preferences (CFPreferences on macOS, localStorage in browsers).
 */
export function usePrefs() {
  return {
    get: prefs.get,
    set: prefs.set,
    delete: prefs.delete,
    has: prefs.has,
    keys: prefs.keys,
    clear: prefs.clear,
    info: prefs.info,
    getJson: prefs.getJson,
    setJson: prefs.setJson,
  }
}

/**
 * Reactive host capability manifest composable.
 * `supports(path)` reads `capabilities.value` so Vue templates and computeds
 * re-evaluate automatically when capabilities resolve.
 */
export function useCapabilities() {
  const capabilities = ref<CapabilitiesManifest | null>(runtime.getCapabilitiesSync())
  const loading = ref(capabilities.value === null)
  let isActive = true

  onMounted(() => {
    isActive = true
    runtime.getCapabilities()
      .then((manifest) => {
        if (isActive) capabilities.value = manifest
      })
      .catch(() => {})
      .finally(() => {
        if (isActive) loading.value = false
      })
  })

  onUnmounted(() => {
    isActive = false
  })

  const supports = (path: string) => evaluateCapabilitySupport(capabilities.value, path)

  return { capabilities, supports, loading }
}

/**
 * Reactive native payments composable (Apple Pay / Google Pay / PaymentSheet).
 */
export function usePayments() {
  const capabilities = ref<NativePaymentCapabilities>({
    available: false,
    applePay: false,
    googlePay: false,
    paymentSheet: false,
  })
  const loading = ref(true)
  let isActive = true

  onMounted(() => {
    isActive = true
    payments.getCapabilities()
      .then((caps) => {
        if (isActive) capabilities.value = caps
      })
      .catch(() => {})
      .finally(() => {
        if (isActive) loading.value = false
      })
  })

  onUnmounted(() => {
    isActive = false
  })

  const presentSheet = (request: NativePaymentRequest) => payments.presentSheet(request)

  return { capabilities, loading, presentSheet }
}

/**
 * Composable for ESC/POS thermal receipt and AirPrint/Android Print tickets.
 */
export function usePrinter() {
  const printTicket = (ticket: KitchenTicket, opts?: EscPosEncodeOptions & { printerHost?: string; printerPort?: number }) =>
    printer.printKitchenTicket(ticket, opts)

  return {
    printTicket,
    encodeEscPos: printer.encodeKitchenTicketEscPos,
    renderHtml: printer.renderKitchenTicketHtml,
  }
}

/**
 * Reactive adaptive viewport composable across phones, tablets, and desktop windows.
 */
export function useViewport() {
  const metrics = ref<ViewportMetrics>(viewport.getMetrics())
  let off: (() => void) | null = null

  onMounted(() => {
    metrics.value = viewport.getMetrics()
    off = viewport.onChange((next) => {
      metrics.value = next
    })
  })

  onUnmounted(() => {
    off?.()
    off = null
  })

  return {
    metrics,
    formFactor: computed(() => metrics.value.formFactor),
    sizeClass: computed(() => metrics.value.sizeClass),
    orientation: computed(() => metrics.value.orientation),
    isKeyboardVisible: computed(() => metrics.value.isKeyboardVisible),
    keyboardHeight: computed(() => metrics.value.keyboardHeight),
  }
}

/**
 * Reactive virtual keyboard composable for phones and tablets.
 */
export function useKeyboard() {
  const initial = viewport.getMetrics()
  const keyboard = ref<KeyboardMetrics>({
    visible: initial.isKeyboardVisible,
    height: initial.keyboardHeight,
  })
  let off: (() => void) | null = null

  onMounted(() => {
    const current = viewport.getMetrics()
    keyboard.value = {
      visible: current.isKeyboardVisible,
      height: current.keyboardHeight,
    }
    off = viewport.onKeyboard((next) => {
      keyboard.value = next
    })
  })

  onUnmounted(() => {
    off?.()
    off = null
  })

  return {
    keyboard,
    visible: computed(() => keyboard.value.visible),
    height: computed(() => keyboard.value.height),
  }
}

/**
 * Reactive network reachability composable across iOS, Android, desktop, and web.
 */
export function useNetwork() {
  const status = ref<{ type: string; isConnected: boolean }>({
    type: 'unknown',
    isConnected: typeof navigator === 'undefined' ? true : navigator.onLine,
  })
  let off: (() => void) | null = null
  let isActive = true

  onMounted(() => {
    isActive = true
    network.getStatus().then((s) => {
      if (isActive) status.value = s
    }).catch(() => {})
    off = network.onChange((s) => {
      if (isActive) status.value = s
    })
  })

  onUnmounted(() => {
    isActive = false
    off?.()
    off = null
  })

  return {
    status,
    isConnected: computed(() => status.value.isConnected),
    type: computed(() => status.value.type),
  }
}

/**
 * Unified Face ID / Touch ID / Fingerprint biometrics composable across iOS, Android, and macOS.
 */
export function useBiometrics() {
  const available = ref(false)
  const biometricType = ref<string | null>(null)
  const loading = ref(true)
  let isActive = true

  onMounted(() => {
    isActive = true
    Promise.all([biometrics.isAvailable(), biometrics.getBiometricType()])
      .then(([avail, type]) => {
        if (!isActive) return
        available.value = avail
        biometricType.value = type
      })
      .catch(() => {})
      .finally(() => {
        if (isActive) loading.value = false
      })
  })

  onUnmounted(() => {
    isActive = false
  })

  const authenticate = (reason: string): Promise<boolean> => biometrics.authenticate(reason)

  return { available, biometricType, loading, authenticate }
}

/**
 * Native audio playback and recording composable.
 */
export function useAudio() {
  return {
    play: (path: string, opts?: Parameters<typeof audio.play>[1]): Promise<boolean> => audio.play(path, opts),
    playSystemSound: (name: string): Promise<boolean> => audio.playSystemSound(name),
    stop: (): Promise<void> => audio.stop(),
    isPlaying: (): Promise<boolean> => audio.isPlaying(),
    startRecording: (path: string, opts?: Parameters<typeof audio.startRecording>[1]): Promise<boolean> => audio.startRecording(path, opts),
    stopRecording: (): Promise<void> => audio.stopRecording(),
    isRecording: (): Promise<boolean> => audio.isRecording(),
  }
}

/**
 * Native Focus / Do Not Disturb & Shortcuts composable.
 */
export function useFocusMode() {
  return {
    getStatus: () => focusMode.getStatus(),
    requestAuthorization: () => focusMode.requestAuthorization(),
    setEnabled: (enabled: boolean, opts?: { shortcutName?: string; [key: string]: unknown }) => focusMode.setEnabled(enabled, opts),
    runShortcut: (name: string) => focusMode.runShortcut(name),
    listShortcuts: () => focusMode.listShortcuts(),
  }
}

/**
 * 120fps virtual list / adaptive grid composable for Vue 3.
 */
export function useVirtualList(options: VirtualListOptions) {
  const list = createVirtualList(options)
  const scrollTop = ref(0)
  const viewportHeight = ref(600)
  const version = ref(0)

  const range = computed(() => {
    void version.value
    return list.getVisibleRange(scrollTop.value, viewportHeight.value)
  })

  const measureItem = (index: number, height: number): boolean => {
    const changed = list.measureItem(index, height)
    if (changed) version.value++
    return changed
  }

  const setTotalCount = (count: number): void => {
    list.setTotalCount(count)
    version.value++
  }

  const setColumns = (cols: number): void => {
    list.setColumns(cols)
    version.value++
  }

  const scrollToIndex = (index: number, align: 'start' | 'center' | 'end' | 'auto' = 'auto'): number =>
    list.scrollToIndex(index, viewportHeight.value, scrollTop.value, align)

  return {
    scrollTop,
    viewportHeight,
    range,
    measureItem,
    setTotalCount,
    setColumns,
    scrollToIndex,
  }
}

/**
 * Cross-platform navigation stack composable with Android hardware back-button support.
 * Instantiates the underlying stack inside `onMounted` so SSR requests never attach
 * global listeners or timers during `setup()`.
 */
export function useNavigation(options?: NavigationStackOptions) {
  let nav: NavigationStack | null = null
  const initialEntry: NavigationEntry = {
    key: 'ssr-root',
    path: options?.initialPath ?? '/',
    params: options?.initialParams ?? {},
    ...(options?.initialTitle !== undefined ? { title: options.initialTitle } : {}),
  }
  const current = ref<NavigationEntry>(initialEntry)
  const stack = ref<NavigationEntry[]>([initialEntry])
  const canGoBack = computed(() => stack.value.length > 1)
  let off: (() => void) | null = null

  const ensureNav = (): NavigationStack => {
    if (!nav) {
      nav = createNavigationStack(options)
    }
    return nav
  }

  onMounted(() => {
    const instance = ensureNav()
    current.value = instance.current()
    stack.value = instance.stack()
    off = instance.onChange((event) => {
      current.value = event.current
      stack.value = event.stack
    })
  })

  onUnmounted(() => {
    off?.()
    off = null
    nav?.destroy()
    nav = null
  })

  return {
    current,
    stack,
    canGoBack,
    push: ((...args: Parameters<NavigationStack['push']>) => ensureNav().push(...args)) as NavigationStack['push'],
    pop: () => ensureNav().pop(),
    popToRoot: () => ensureNav().popToRoot(),
    replace: ((...args: Parameters<NavigationStack['replace']>) => ensureNav().replace(...args)) as NavigationStack['replace'],
    reset: ((...args: Parameters<NavigationStack['reset']>) => ensureNav().reset(...args)) as NavigationStack['reset'],
    matchRoute: ((...args: Parameters<NavigationStack['matchRoute']>) => ensureNav().matchRoute(...args)) as NavigationStack['matchRoute'],
    onBeforePop: ((...args: Parameters<NavigationStack['onBeforePop']>) => ensureNav().onBeforePop(...args)) as NavigationStack['onBeforePop'],
  }
}

/**
 * Offline-first persistent sync queue composable with automatic reconnect flushing.
 * Instantiates the queue inside `onMounted` so SSR requests never leak timers/listeners.
 */
export function useOfflineQueue<TPayload = unknown>(options: OfflineQueueOptions<TPayload>) {
  let queue: OfflineQueue<TPayload> | null = null
  const status = ref<OfflineQueueStatus>({
    pendingCount: 0,
    flushing: false,
    paused: false,
    lastFlushedAt: null,
    lastError: null,
  })
  let off: (() => void) | null = null

  const ensureQueue = (): OfflineQueue<TPayload> => {
    if (!queue) {
      queue = createOfflineQueue(options)
    }
    return queue
  }

  onMounted(() => {
    const instance = ensureQueue()
    status.value = instance.getStatus()
    void instance.hydrate().catch(() => {})
    off = instance.onStatusChange((next) => {
      status.value = next
    })
  })

  onUnmounted(() => {
    off?.()
    off = null
    queue?.destroy()
    queue = null
  })

  return {
    status,
    enqueue: ((...args: Parameters<OfflineQueue<TPayload>['enqueue']>) => ensureQueue().enqueue(...args)) as OfflineQueue<TPayload>['enqueue'],
    flush: () => ensureQueue().flush(),
    getPending: () => queue ? queue.getPending() : [],
    pause: () => ensureQueue().pause(),
    resume: () => ensureQueue().resume(),
    clear: () => ensureQueue().clear(),
  }
}

function isNativeStoreInstance<T>(value: NativeStoreOptions<T> | NativeStore<T>): value is NativeStore<T> {
  return typeof (value as NativeStore<T>).get === 'function' && typeof (value as NativeStore<T>).subscribe === 'function'
}

export interface UseNativeStoreReturn<T> {
  state: ShallowRef<T>
  set: (next: T) => void
  update: (updater: (current: T) => T) => void
  patch: (partial: Partial<T>) => void
  reset: () => void
  flush: () => void
  store: ShallowRef<NativeStore<T> | null>
}

/**
 * Reactive persisted native state store composable with cross-window sync.
 * Pass either a shared `NativeStore<T>` instance or `NativeStoreOptions<T>`.
 * Owned stores are instantiated inside `onMounted` so SSR requests never leak
 * storage/lifecycle listeners or timers.
 */
export function useNativeStore<T>(optionsOrStore: NativeStoreOptions<T> | NativeStore<T>): UseNativeStoreReturn<T> {
  const owned = !isNativeStoreInstance(optionsOrStore)
  const initialValue: T = owned
    ? (typeof (optionsOrStore as NativeStoreOptions<T>).initial === 'function'
        ? ((optionsOrStore as NativeStoreOptions<T>).initial as () => T)()
        : (optionsOrStore as NativeStoreOptions<T>).initial as T)
    : (optionsOrStore as NativeStore<T>).get()

  const storeRef = shallowRef<NativeStore<T> | null>(owned ? null : (optionsOrStore as NativeStore<T>))
  const state = shallowRef<T>(initialValue)
  let off: (() => void) | null = null

  const ensureStore = (): NativeStore<T> => {
    if (!storeRef.value) {
      storeRef.value = createNativeStore(optionsOrStore as NativeStoreOptions<T>)
    }
    return storeRef.value
  }

  onMounted(() => {
    const instance = ensureStore()
    state.value = instance.get()
    off = instance.subscribe((next) => {
      state.value = next
    })
  })

  onUnmounted(() => {
    off?.()
    off = null
    if (owned && storeRef.value) {
      storeRef.value.destroy()
      storeRef.value = null
    }
  })

  return {
    state,
    set: (next: T) => ensureStore().set(next),
    update: (updater: (current: T) => T) => ensureStore().update(updater),
    patch: (partial: Partial<T>) => ensureStore().patch(partial),
    reset: () => ensureStore().reset(),
    flush: () => ensureStore().flush(),
    store: storeRef,
  }
}

/**
 * On-device speech-to-text composable with live partial and final transcripts.
 */
export function useSpeechRecognition() {
  const available = ref(false)
  const listening = ref(false)
  const transcript = ref('')
  const isFinal = ref(false)
  let offPartial: (() => void) | null = null
  let offFinal: (() => void) | null = null
  let isActive = true

  onMounted(() => {
    isActive = true
    speechRecognition.isAvailable().then((ok) => {
      if (isActive) available.value = ok
    }).catch(() => {})

    offPartial = speechRecognition.onPartial((event) => {
      if (!isActive) return
      transcript.value = event.transcript ?? event.text ?? ''
      isFinal.value = false
    })
    offFinal = speechRecognition.onFinal((event) => {
      if (!isActive) return
      transcript.value = event.transcript ?? event.text ?? ''
      isFinal.value = true
      listening.value = false
    })
  })

  onUnmounted(() => {
    isActive = false
    offPartial?.()
    offFinal?.()
    offPartial = null
    offFinal = null
  })

  const start = async (options?: SpeechRecognitionOptions): Promise<unknown> => {
    isFinal.value = false
    listening.value = true
    try {
      return await speechRecognition.start(options)
    }
    catch (err) {
      if (isActive) listening.value = false
      throw err
    }
  }

  const stop = async (): Promise<void> => {
    listening.value = false
    await speechRecognition.stop()
  }

  return { available, listening, transcript, isFinal, start, stop }
}
