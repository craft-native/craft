import { computed, onMounted, onUnmounted, ref, shallowRef, type ComputedRef, type Ref, type ShallowRef } from 'vue'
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
  type VirtualRange,
} from 'craft-native/client'
import { evaluateCapabilitySupport } from '../craft-bridge.js'

export interface UseThemeReturn {
  appearance: Ref<ThemeAppearance>
  isDark: ComputedRef<boolean>
}

/**
 * Reactive OS light/dark theme composable across desktop, mobile, and browsers.
 */
export function useTheme(): UseThemeReturn {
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

export interface UseClipboardReturn {
  readText: () => Promise<string>
  writeText: (text: string) => Promise<void>
  readHTML: () => Promise<string>
  writeHTML: (html: string) => Promise<void>
  clear: () => Promise<void>
  historySnapshot: (since?: number) => ReturnType<typeof clipboard.historySnapshot>
}

/**
 * Composable for native clipboard operations (with browser fallback).
 */
export function useClipboard(): UseClipboardReturn {
  return {
    readText: (): Promise<string> => clipboard.readText(),
    writeText: (text: string): Promise<void> => clipboard.writeText(text),
    readHTML: (): Promise<string> => clipboard.readHTML(),
    writeHTML: (html: string): Promise<void> => clipboard.writeHTML(html),
    clear: (): Promise<void> => clipboard.clear(),
    historySnapshot: (since?: number) => clipboard.historySnapshot(since),
  }
}

export interface UseDialogReturn {
  openFile: typeof dialog.openFile
  openFolder: typeof dialog.openFolder
  saveFile: typeof dialog.saveFile
  showAlert: typeof dialog.showAlert
  showConfirm: typeof dialog.showConfirm
  showPrompt: typeof dialog.showPrompt
  requestFolderAccess: typeof dialog.requestFolderAccess
  grantedFolders: typeof dialog.grantedFolders
  revokeFolderAccess: typeof dialog.revokeFolderAccess
  showColorPicker: typeof dialog.showColorPicker
}

/**
 * Composable for native dialogs, file pickers, color picker, and folder access.
 */
export function useDialog(): UseDialogReturn {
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

export interface UseDeepLinkReturn {
  initialUrl: Ref<string | null>
  lastUrl: Ref<string | null>
}

/**
 * Reactive deep-link composable across desktop and mobile.
 */
export function useDeepLink(onUrl?: (url: string) => void): UseDeepLinkReturn {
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
): void {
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
export function useFileDrop(onDrop: (paths: string[]) => void): void {
  let off: (() => void) | null = null

  onMounted(() => {
    off = dragDrop.onFileDrop(({ paths }) => onDrop(paths))
  })

  onUnmounted(() => {
    off?.()
    off = null
  })
}

export interface UsePrefsReturn {
  get: typeof prefs.get
  set: typeof prefs.set
  delete: typeof prefs.delete
  has: typeof prefs.has
  keys: typeof prefs.keys
  clear: typeof prefs.clear
  info: typeof prefs.info
  getJson: typeof prefs.getJson
  setJson: typeof prefs.setJson
}

/**
 * Composable for native preferences (CFPreferences on macOS, localStorage in browsers).
 */
export function usePrefs(): UsePrefsReturn {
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

export interface UseCapabilitiesReturn {
  capabilities: Ref<CapabilitiesManifest | null>
  supports: (path: string) => boolean
  loading: Ref<boolean>
}

/**
 * Reactive host capability manifest composable.
 * `supports(path)` reads `capabilities.value` so Vue templates and computeds
 * re-evaluate automatically when capabilities resolve.
 */
export function useCapabilities(): UseCapabilitiesReturn {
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

export interface UsePaymentsReturn {
  capabilities: Ref<NativePaymentCapabilities>
  loading: Ref<boolean>
  presentSheet: (request: NativePaymentRequest) => ReturnType<typeof payments.presentSheet>
}

/**
 * Reactive native payments composable (Apple Pay / Google Pay / PaymentSheet).
 */
export function usePayments(): UsePaymentsReturn {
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

export interface UsePrinterReturn {
  printTicket: (ticket: KitchenTicket, opts?: EscPosEncodeOptions & { printerHost?: string; printerPort?: number }) => ReturnType<typeof printer.printKitchenTicket>
  encodeEscPos: typeof printer.encodeKitchenTicketEscPos
  renderHtml: typeof printer.renderKitchenTicketHtml
}

/**
 * Composable for ESC/POS thermal receipt and AirPrint/Android Print tickets.
 */
export function usePrinter(): UsePrinterReturn {
  const printTicket = (ticket: KitchenTicket, opts?: EscPosEncodeOptions & { printerHost?: string; printerPort?: number }) =>
    printer.printKitchenTicket(ticket, opts)

  return {
    printTicket,
    encodeEscPos: printer.encodeKitchenTicketEscPos,
    renderHtml: printer.renderKitchenTicketHtml,
  }
}

export interface UseViewportReturn {
  metrics: Ref<ViewportMetrics>
  formFactor: ComputedRef<ViewportMetrics['formFactor']>
  sizeClass: ComputedRef<ViewportMetrics['sizeClass']>
  orientation: ComputedRef<ViewportMetrics['orientation']>
  isKeyboardVisible: ComputedRef<boolean>
  keyboardHeight: ComputedRef<number>
}

/**
 * Reactive adaptive viewport composable across phones, tablets, and desktop windows.
 */
export function useViewport(): UseViewportReturn {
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

export interface UseKeyboardReturn {
  keyboard: Ref<KeyboardMetrics>
  visible: ComputedRef<boolean>
  height: ComputedRef<number>
}

/**
 * Reactive virtual keyboard composable for phones and tablets.
 */
export function useKeyboard(): UseKeyboardReturn {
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

export interface UseNetworkReturn {
  status: Ref<{ type: string; isConnected: boolean }>
  isConnected: ComputedRef<boolean>
  type: ComputedRef<string>
}

/**
 * Reactive network reachability composable across iOS, Android, desktop, and web.
 */
export function useNetwork(): UseNetworkReturn {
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

export interface UseBiometricsReturn {
  available: Ref<boolean>
  biometricType: Ref<string | null>
  loading: Ref<boolean>
  authenticate: (reason: string) => Promise<boolean>
}

/**
 * Unified Face ID / Touch ID / Fingerprint biometrics composable across iOS, Android, and macOS.
 */
export function useBiometrics(): UseBiometricsReturn {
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

export interface UseAudioReturn {
  play: (path: string, opts?: Parameters<typeof audio.play>[1]) => Promise<boolean>
  playSystemSound: (name: string) => Promise<boolean>
  stop: () => Promise<void>
  isPlaying: () => Promise<boolean>
  startRecording: (path: string, opts?: Parameters<typeof audio.startRecording>[1]) => Promise<boolean>
  stopRecording: () => Promise<void>
  isRecording: () => Promise<boolean>
}

/**
 * Native audio playback and recording composable.
 */
export function useAudio(): UseAudioReturn {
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

export interface UseFocusModeReturn {
  getStatus: () => ReturnType<typeof focusMode.getStatus>
  requestAuthorization: () => ReturnType<typeof focusMode.requestAuthorization>
  setEnabled: (enabled: boolean, opts?: { shortcutName?: string; [key: string]: unknown }) => ReturnType<typeof focusMode.setEnabled>
  runShortcut: (name: string) => ReturnType<typeof focusMode.runShortcut>
  listShortcuts: () => ReturnType<typeof focusMode.listShortcuts>
}

/**
 * Native Focus / Do Not Disturb & Shortcuts composable.
 */
export function useFocusMode(): UseFocusModeReturn {
  return {
    getStatus: () => focusMode.getStatus(),
    requestAuthorization: () => focusMode.requestAuthorization(),
    setEnabled: (enabled: boolean, opts?: { shortcutName?: string; [key: string]: unknown }) => focusMode.setEnabled(enabled, opts),
    runShortcut: (name: string) => focusMode.runShortcut(name),
    listShortcuts: () => focusMode.listShortcuts(),
  }
}

export interface UseVirtualListReturn {
  scrollTop: Ref<number>
  viewportHeight: Ref<number>
  range: ComputedRef<VirtualRange>
  measureItem: (index: number, height: number) => boolean
  setTotalCount: (count: number) => void
  setColumns: (cols: number) => void
  scrollToIndex: (index: number, align?: 'start' | 'center' | 'end' | 'auto') => number
}

/**
 * 120fps virtual list / adaptive grid composable for Vue 3.
 */
export function useVirtualList(options: VirtualListOptions): UseVirtualListReturn {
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

export interface UseNavigationReturn {
  current: Ref<NavigationEntry>
  stack: Ref<NavigationEntry[]>
  canGoBack: ComputedRef<boolean>
  push: NavigationStack['push']
  pop: () => ReturnType<NavigationStack['pop']>
  popToRoot: () => ReturnType<NavigationStack['popToRoot']>
  replace: NavigationStack['replace']
  reset: NavigationStack['reset']
  matchRoute: NavigationStack['matchRoute']
  onBeforePop: NavigationStack['onBeforePop']
}

/**
 * Cross-platform navigation stack composable with Android hardware back-button support.
 * Instantiates the underlying stack inside `onMounted` so SSR requests never attach
 * global listeners or timers during `setup()`.
 */
export function useNavigation(options?: NavigationStackOptions): UseNavigationReturn {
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

export interface UseOfflineQueueReturn<TPayload = unknown> {
  status: Ref<OfflineQueueStatus>
  enqueue: OfflineQueue<TPayload>['enqueue']
  flush: () => ReturnType<OfflineQueue<TPayload>['flush']>
  getPending: () => ReturnType<OfflineQueue<TPayload>['getPending']>
  pause: () => ReturnType<OfflineQueue<TPayload>['pause']>
  resume: () => ReturnType<OfflineQueue<TPayload>['resume']>
  clear: () => ReturnType<OfflineQueue<TPayload>['clear']>
}

/**
 * Offline-first persistent sync queue composable with automatic reconnect flushing.
 * Instantiates the queue inside `onMounted` so SSR requests never leak timers/listeners.
 */
export function useOfflineQueue<TPayload = unknown>(options: OfflineQueueOptions<TPayload>): UseOfflineQueueReturn<TPayload> {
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

export interface UseSpeechRecognitionReturn {
  available: Ref<boolean>
  listening: Ref<boolean>
  transcript: Ref<string>
  isFinal: Ref<boolean>
  start: (options?: SpeechRecognitionOptions) => Promise<unknown>
  stop: () => Promise<void>
}

/**
 * On-device speech-to-text composable with live partial and final transcripts.
 */
export function useSpeechRecognition(): UseSpeechRecognitionReturn {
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
