import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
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
  type BeforePopGuard,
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

const SSR_DEFAULT_VIEWPORT: ViewportMetrics = {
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

export interface UseThemeReturn {
  appearance: ThemeAppearance
  isDark: boolean
}

/**
 * Subscribe to the OS light/dark theme across desktop, mobile, and browsers.
 */
export function useTheme(): UseThemeReturn {
  const [appearance, setAppearance] = useState<ThemeAppearance>('light')

  useEffect(() => {
    let active = true
    theme.get().then((info) => {
      if (active) setAppearance(info.appearance)
    }).catch(() => {})
    const off = theme.onChange((info) => {
      if (active) setAppearance(info.appearance)
    })
    return () => {
      active = false
      off()
    }
  }, [])

  return {
    appearance,
    isDark: appearance === 'dark',
  }
}

export interface UseClipboardReturn {
  readText: () => ReturnType<typeof clipboard.readText>
  writeText: (text: string) => ReturnType<typeof clipboard.writeText>
  readHTML: () => ReturnType<typeof clipboard.readHTML>
  writeHTML: (html: string) => ReturnType<typeof clipboard.writeHTML>
  clear: () => ReturnType<typeof clipboard.clear>
  historySnapshot: (since?: number) => ReturnType<typeof clipboard.historySnapshot>
}

/**
 * Read and write system clipboard contents (with automatic browser fallback).
 */
export function useClipboard(): UseClipboardReturn {
  const readText = useCallback(() => clipboard.readText(), [])
  const writeText = useCallback((text: string) => clipboard.writeText(text), [])
  const readHTML = useCallback(() => clipboard.readHTML(), [])
  const writeHTML = useCallback((html: string) => clipboard.writeHTML(html), [])
  const clear = useCallback(() => clipboard.clear(), [])
  const historySnapshot = useCallback((since?: number) => clipboard.historySnapshot(since), [])

  return {
    readText,
    writeText,
    readHTML,
    writeHTML,
    clear,
    historySnapshot,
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
 * Open native file pickers, alerts, confirms, prompts, color picker, and folder access dialogs.
 */
export function useDialog(): UseDialogReturn {
  return useMemo(
    () => ({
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
    }),
    [],
  )
}

export interface UseDeepLinkReturn {
  initialUrl: string | null
  lastUrl: string | null
}

/**
 * Listen for incoming custom URL scheme / universal deep links across desktop and mobile.
 */
export function useDeepLink(onUrl?: (url: string) => void): UseDeepLinkReturn {
  const [initialUrl, setInitialUrl] = useState<string | null>(null)
  const [lastUrl, setLastUrl] = useState<string | null>(null)
  const cbRef = useRef(onUrl)

  useEffect(() => {
    cbRef.current = onUrl
  }, [onUrl])

  useEffect(() => {
    let active = true
    deepLink.getInitialUrl().then((url) => {
      if (!active || !url) return
      setInitialUrl(url)
      setLastUrl(url)
      cbRef.current?.(url)
    }).catch(() => {})

    const off = deepLink.onUrl(({ url }) => {
      if (!active) return
      setLastUrl(url)
      cbRef.current?.(url)
    })

    return () => {
      active = false
      off()
    }
  }, [])

  return { initialUrl, lastUrl }
}

/**
 * Register a global OS shortcut while the component is mounted, automatically
 * unregistering on unmount or when `id` / `accelerator` changes.
 */
export function useShortcut(
  id: string,
  accelerator: string,
  handler: (event: ShortcutEvent) => void,
  options?: ShortcutOptions & { enabled?: boolean },
): void {
  const handlerRef = useRef(handler)
  useEffect(() => {
    handlerRef.current = handler
  }, [handler])

  const enabled = options?.enabled !== false
  const hasExplicitEnabled = options?.enabled !== undefined
  const description = options?.description

  useEffect(() => {
    if (!enabled || !id || !accelerator) return
    let dispose: (() => Promise<void>) | null = null
    let cancelled = false
    const bindOptions: ShortcutOptions | undefined = description !== undefined || hasExplicitEnabled
      ? { enabled, ...(description !== undefined ? { description } : {}) }
      : undefined

    shortcuts.bind(id, accelerator, event => handlerRef.current(event), bindOptions)
      .then((fn) => {
        if (cancelled) {
          void fn()
        }
        else {
          dispose = fn
        }
      })
      .catch(() => {})

    return () => {
      cancelled = true
      if (dispose) void dispose()
    }
  }, [id, accelerator, enabled, hasExplicitEnabled, description])
}

/**
 * Subscribe to native OS file drops onto the Craft window.
 */
export function useFileDrop(onDrop: (paths: string[]) => void): void {
  const cbRef = useRef(onDrop)
  useEffect(() => {
    cbRef.current = onDrop
  }, [onDrop])

  useEffect(() => {
    return dragDrop.onFileDrop(({ paths }) => {
      cbRef.current(paths)
    })
  }, [])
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
 * Access native OS preferences (CFPreferences on macOS, localStorage in browsers).
 */
export function usePrefs(): UsePrefsReturn {
  return useMemo(
    () => ({
      get: prefs.get,
      set: prefs.set,
      delete: prefs.delete,
      has: prefs.has,
      keys: prefs.keys,
      clear: prefs.clear,
      info: prefs.info,
      getJson: prefs.getJson,
      setJson: prefs.setJson,
    }),
    [],
  )
}

export interface UseCapabilitiesReturn {
  capabilities: CapabilitiesManifest | null
  supports: (path: string) => boolean
  loading: boolean
}

/**
 * Inspect the host's live capability manifest and query feature availability.
 */
export function useCapabilities(): UseCapabilitiesReturn {
  const [capabilities, setCapabilities] = useState<CapabilitiesManifest | null>(null)
  const [loading, setLoading] = useState(true)

  useEffect(() => {
    let active = true
    const sync = runtime.getCapabilitiesSync()
    if (sync) {
      setCapabilities(sync)
    }
    runtime.getCapabilities()
      .then((manifest) => {
        if (active) setCapabilities(manifest)
      })
      .catch(() => {})
      .finally(() => {
        if (active) setLoading(false)
      })
    return () => {
      active = false
    }
  }, [])

  const supports = useCallback(
    (path: string) => evaluateCapabilitySupport(capabilities, path),
    [capabilities],
  )

  return { capabilities, supports, loading }
}

export interface UsePaymentsReturn {
  capabilities: NativePaymentCapabilities
  loading: boolean
  presentSheet: (request: NativePaymentRequest) => ReturnType<typeof payments.presentSheet>
}

/**
 * Inspect native Apple Pay / Google Pay / PaymentSheet availability and present checkout sheets.
 */
export function usePayments(): UsePaymentsReturn {
  const [capabilities, setCapabilities] = useState<NativePaymentCapabilities>({
    available: false,
    applePay: false,
    googlePay: false,
    paymentSheet: false,
  })
  const [loading, setLoading] = useState(true)

  useEffect(() => {
    let active = true
    payments.getCapabilities()
      .then((caps) => {
        if (active) setCapabilities(caps)
      })
      .catch(() => {})
      .finally(() => {
        if (active) setLoading(false)
      })
    return () => {
      active = false
    }
  }, [])

  const presentSheet = useCallback((request: NativePaymentRequest) => payments.presentSheet(request), [])

  return { capabilities, loading, presentSheet }
}

export interface UsePrinterReturn {
  printTicket: (ticket: KitchenTicket, opts?: EscPosEncodeOptions & { printerHost?: string; printerPort?: number }) => ReturnType<typeof printer.printKitchenTicket>
  encodeEscPos: typeof printer.encodeKitchenTicketEscPos
  renderHtml: typeof printer.renderKitchenTicketHtml
}

/**
 * Print ESC/POS thermal kitchen tickets or render HTML receipts via OS print dialogs.
 */
export function usePrinter(): UsePrinterReturn {
  const printTicket = useCallback(
    (ticket: KitchenTicket, opts?: EscPosEncodeOptions & { printerHost?: string; printerPort?: number }) =>
      printer.printKitchenTicket(ticket, opts),
    [],
  )

  return useMemo(
    () => ({
      printTicket,
      encodeEscPos: printer.encodeKitchenTicketEscPos,
      renderHtml: printer.renderKitchenTicketHtml,
    }),
    [printTicket],
  )
}

/**
 * Live adaptive viewport metrics across phones, tablets, and desktop windows
 * (dimensions, `formFactor`, `sizeClass`, `orientation`, `safeArea`, `keyboardHeight`).
 */
export function useViewport(): ViewportMetrics {
  const [metrics, setMetrics] = useState<ViewportMetrics>(SSR_DEFAULT_VIEWPORT)

  useEffect(() => {
    setMetrics(viewport.getMetrics())
    return viewport.onChange(setMetrics)
  }, [])

  return metrics
}

/**
 * Track virtual keyboard visibility and height on iOS/Android phones and tablets.
 */
export function useKeyboard(): KeyboardMetrics {
  const [keyboard, setKeyboard] = useState<KeyboardMetrics>({ visible: false, height: 0 })

  useEffect(() => {
    const m = viewport.getMetrics()
    setKeyboard({ visible: m.isKeyboardVisible, height: m.keyboardHeight })
    return viewport.onKeyboard(setKeyboard)
  }, [])

  return keyboard
}

export interface UseNetworkReturn {
  type: string
  isConnected: boolean
}

/**
 * Live network connectivity status across iOS, Android, desktop, and web.
 */
export function useNetwork(): UseNetworkReturn {
  const [status, setStatus] = useState<{ type: string; isConnected: boolean }>({
    type: 'unknown',
    isConnected: true,
  })

  useEffect(() => {
    let active = true
    if (typeof navigator !== 'undefined') {
      setStatus(prev => (prev.isConnected === navigator.onLine ? prev : { ...prev, isConnected: navigator.onLine }))
    }
    network.getStatus().then((s) => {
      if (active) setStatus(s)
    }).catch(() => {})
    const off = network.onChange((s) => {
      if (active) setStatus(s)
    })
    return () => {
      active = false
      off()
    }
  }, [])

  return status
}

export interface UseBiometricsReturn {
  available: boolean
  biometricType: string | null
  loading: boolean
  authenticate: (reason: string) => ReturnType<typeof biometrics.authenticate>
}

/**
 * Unified Face ID / Touch ID / Fingerprint biometrics hook across iOS, Android, and macOS.
 */
export function useBiometrics(): UseBiometricsReturn {
  const [available, setAvailable] = useState(false)
  const [biometricType, setBiometricType] = useState<string | null>(null)
  const [loading, setLoading] = useState(true)

  useEffect(() => {
    let active = true
    Promise.all([biometrics.isAvailable(), biometrics.getBiometricType()])
      .then(([avail, type]) => {
        if (!active) return
        setAvailable(avail)
        setBiometricType(type)
      })
      .catch(() => {})
      .finally(() => {
        if (active) setLoading(false)
      })
    return () => {
      active = false
    }
  }, [])

  const authenticate = useCallback((reason: string) => biometrics.authenticate(reason), [])

  return { available, biometricType, loading, authenticate }
}

export interface UseAudioReturn {
  play: typeof audio.play
  playSystemSound: typeof audio.playSystemSound
  stop: typeof audio.stop
  isPlaying: typeof audio.isPlaying
  startRecording: typeof audio.startRecording
  stopRecording: typeof audio.stopRecording
  isRecording: typeof audio.isRecording
}

/**
 * Native audio playback and recording hook.
 */
export function useAudio(): UseAudioReturn {
  return useMemo(
    () => ({
      play: audio.play,
      playSystemSound: audio.playSystemSound,
      stop: audio.stop,
      isPlaying: audio.isPlaying,
      startRecording: audio.startRecording,
      stopRecording: audio.stopRecording,
      isRecording: audio.isRecording,
    }),
    [],
  )
}

export interface UseFocusModeReturn {
  getStatus: typeof focusMode.getStatus
  requestAuthorization: typeof focusMode.requestAuthorization
  setEnabled: typeof focusMode.setEnabled
  runShortcut: typeof focusMode.runShortcut
  listShortcuts: typeof focusMode.listShortcuts
}

/**
 * Native Focus / Do Not Disturb & Shortcuts hook.
 */
export function useFocusMode(): UseFocusModeReturn {
  return useMemo(
    () => ({
      getStatus: focusMode.getStatus,
      requestAuthorization: focusMode.requestAuthorization,
      setEnabled: focusMode.setEnabled,
      runShortcut: focusMode.runShortcut,
      listShortcuts: focusMode.listShortcuts,
    }),
    [],
  )
}

/**
 * 120fps virtual list / adaptive grid hook for React.
 */
export function useVirtualList(options: VirtualListOptions & { scrollTop: number; viewportHeight: number }): VirtualRange & {
  measureItem: (index: number, height: number) => boolean
  scrollToIndex: (index: number, align?: 'start' | 'center' | 'end' | 'auto') => number
} {
  const listRef = useRef<ReturnType<typeof createVirtualList> | null>(null)
  const [measureVersion, setMeasureVersion] = useState(0)

  if (!listRef.current) {
    listRef.current = createVirtualList(options)
  }

  useEffect(() => {
    listRef.current?.setTotalCount(options.totalCount)
    setMeasureVersion(v => v + 1)
  }, [options.totalCount])

  useEffect(() => {
    if (options.columns !== undefined) {
      listRef.current?.setColumns(options.columns)
      setMeasureVersion(v => v + 1)
    }
  }, [options.columns])

  const measureItem = useCallback((index: number, height: number) => {
    const changed = listRef.current?.measureItem(index, height) ?? false
    if (changed) setMeasureVersion(v => v + 1)
    return changed
  }, [])

  const scrollToIndex = useCallback(
    (index: number, align: 'start' | 'center' | 'end' | 'auto' = 'auto') =>
      listRef.current?.scrollToIndex(index, options.viewportHeight, options.scrollTop, align) ?? 0,
    [options.viewportHeight, options.scrollTop],
  )

  const range = useMemo(
    () => listRef.current!.getVisibleRange(options.scrollTop, options.viewportHeight),
    [options.scrollTop, options.viewportHeight, options.totalCount, options.columns, measureVersion],
  )

  return { ...range, measureItem, scrollToIndex }
}

export interface UseNavigationReturn {
  current: NavigationEntry
  stack: NavigationEntry[]
  canGoBack: boolean
  push: NavigationStack['push']
  pop: () => ReturnType<NavigationStack['pop']>
  popToRoot: () => ReturnType<NavigationStack['popToRoot']>
  replace: NavigationStack['replace']
  reset: NavigationStack['reset']
  matchRoute: NavigationStack['matchRoute']
  onBeforePop: (guard: BeforePopGuard) => ReturnType<NavigationStack['onBeforePop']>
}

/**
 * Cross-platform navigation stack hook with Android hardware back-button support.
 * Defers stack creation & global listener attachment to `useEffect` so SSR and
 * React 18 concurrent renders never leak listeners.
 */
export function useNavigation(options?: NavigationStackOptions): UseNavigationReturn {
  const optionsRef = useRef(options)
  optionsRef.current = options

  const navRef = useRef<NavigationStack | null>(null)
  const ensureNav = useCallback((): NavigationStack => {
    if (!navRef.current) {
      navRef.current = createNavigationStack(optionsRef.current)
    }
    return navRef.current
  }, [])

  const initialEntryRef = useRef<NavigationEntry | null>(null)
  if (!initialEntryRef.current) {
    initialEntryRef.current = {
      key: 'ssr-root',
      path: options?.initialPath ?? '/',
      params: { ...(options?.initialParams ?? {}) },
      ...(options?.initialTitle !== undefined ? { title: options.initialTitle } : {}),
    }
  }

  const [current, setCurrent] = useState<NavigationEntry>(() => initialEntryRef.current!)
  const [stack, setStack] = useState<NavigationEntry[]>(() => [initialEntryRef.current!])

  useEffect(() => {
    const nav = ensureNav()
    setCurrent(nav.current())
    setStack(nav.stack())

    const off = nav.onChange((event) => {
      setCurrent(event.current)
      setStack(event.stack)
    })
    return () => {
      off()
      nav.destroy()
      if (navRef.current === nav) {
        navRef.current = null
      }
    }
  }, [ensureNav])

  const push: NavigationStack['push'] = useCallback(
    (path, opts) => ensureNav().push(path, opts),
    [ensureNav],
  )
  const pop = useCallback(() => ensureNav().pop(), [ensureNav])
  const popToRoot = useCallback(() => ensureNav().popToRoot(), [ensureNav])
  const replace: NavigationStack['replace'] = useCallback(
    (path, opts) => ensureNav().replace(path, opts),
    [ensureNav],
  )
  const reset: NavigationStack['reset'] = useCallback(
    (path, opts) => ensureNav().reset(path, opts),
    [ensureNav],
  )
  const matchRoute: NavigationStack['matchRoute'] = useCallback(
    (pattern, constraints) => ensureNav().matchRoute(pattern, constraints),
    [ensureNav],
  )
  const onBeforePop = useCallback(
    (guard: BeforePopGuard) => ensureNav().onBeforePop(guard),
    [ensureNav],
  )

  return {
    current,
    stack,
    canGoBack: stack.length > 1,
    push,
    pop,
    popToRoot,
    replace,
    reset,
    matchRoute,
    onBeforePop,
  }
}

export interface UseOfflineQueueReturn<TPayload = unknown> {
  status: OfflineQueueStatus
  enqueue: OfflineQueue<TPayload>['enqueue']
  flush: () => ReturnType<OfflineQueue<TPayload>['flush']>
  getPending: () => ReturnType<OfflineQueue<TPayload>['getPending']>
  pause: () => ReturnType<OfflineQueue<TPayload>['pause']>
  resume: () => ReturnType<OfflineQueue<TPayload>['resume']>
  clear: () => ReturnType<OfflineQueue<TPayload>['clear']>
}

/**
 * Offline-first persistent sync queue hook with automatic reconnect flushing.
 * Defers queue instantiation & network listener attachment to `useEffect` so
 * SSR and React 18 concurrent renders never leak timers or listeners.
 */
export function useOfflineQueue<TPayload = unknown>(options: OfflineQueueOptions<TPayload>): UseOfflineQueueReturn<TPayload> {
  const optionsRef = useRef(options)
  optionsRef.current = options

  const queueRef = useRef<OfflineQueue<TPayload> | null>(null)
  const ensureQueue = useCallback((): OfflineQueue<TPayload> => {
    if (!queueRef.current) {
      queueRef.current = createOfflineQueue(optionsRef.current)
    }
    return queueRef.current
  }, [])

  const [status, setStatus] = useState<OfflineQueueStatus>({
    pendingCount: 0,
    flushing: false,
    paused: false,
    lastFlushedAt: null,
    lastError: null,
  })

  useEffect(() => {
    let active = true
    const queue = ensureQueue()
    setStatus(queue.getStatus())
    void queue.hydrate().catch(() => {})
    const off = queue.onStatusChange((next) => {
      if (active) setStatus(next)
    })
    return () => {
      active = false
      off()
      queue.destroy()
      if (queueRef.current === queue) {
        queueRef.current = null
      }
    }
  }, [ensureQueue])

  const enqueue: OfflineQueue<TPayload>['enqueue'] = useCallback(
    (type, payload, opts) => ensureQueue().enqueue(type, payload, opts),
    [ensureQueue],
  )
  const flush = useCallback(() => ensureQueue().flush(), [ensureQueue])
  const getPending = useCallback(() => queueRef.current ? queueRef.current.getPending() : [], [])
  const pause = useCallback(() => ensureQueue().pause(), [ensureQueue])
  const resume = useCallback(() => ensureQueue().resume(), [ensureQueue])
  const clear = useCallback(() => ensureQueue().clear(), [ensureQueue])

  return {
    status,
    enqueue,
    flush,
    getPending,
    pause,
    resume,
    clear,
  }
}

function isNativeStoreInstance<T>(value: NativeStoreOptions<T> | NativeStore<T>): value is NativeStore<T> {
  return typeof (value as NativeStore<T>).get === 'function' && typeof (value as NativeStore<T>).subscribe === 'function'
}

export interface UseNativeStoreReturn<T> {
  state: T
  set: (next: T) => void
  update: (updater: (current: T) => T) => void
  patch: (partial: Partial<T>) => void
  reset: () => void
  flush: () => void
  store: NativeStore<T> | null
}

/**
 * Reactive persisted native state store hook with cross-window sync.
 * Pass either a shared `NativeStore<T>` instance or `NativeStoreOptions<T>`.
 * Defers owned store instantiation & cross-window listener attachment to
 * `useEffect` so SSR and React 18 concurrent renders stay pure and leak-free.
 */
export function useNativeStore<T>(optionsOrStore: NativeStoreOptions<T> | NativeStore<T>): UseNativeStoreReturn<T> {
  const externalStore = isNativeStoreInstance(optionsOrStore) ? optionsOrStore : null
  const optionsRef = useRef<NativeStoreOptions<T> | null>(externalStore ? null : (optionsOrStore as NativeStoreOptions<T>))
  if (!externalStore) {
    optionsRef.current = optionsOrStore as NativeStoreOptions<T>
  }

  const ownedStoreRef = useRef<NativeStore<T> | null>(null)
  const activeStoreRef = useRef<NativeStore<T> | null>(externalStore ?? ownedStoreRef.current)
  if (externalStore) {
    activeStoreRef.current = externalStore
  }

  const ensureStore = useCallback((): NativeStore<T> => {
    if (externalStore) {
      activeStoreRef.current = externalStore
      return externalStore
    }
    if (!ownedStoreRef.current) {
      ownedStoreRef.current = createNativeStore(optionsRef.current!)
    }
    activeStoreRef.current = ownedStoreRef.current
    return ownedStoreRef.current
  }, [externalStore])

  const [state, setState] = useState<T>(() => {
    if (externalStore) return externalStore.get()
    const init = (optionsOrStore as NativeStoreOptions<T>).initial
    return typeof init === 'function' ? (init as () => T)() : init
  })
  const [storeSnapshot, setStoreSnapshot] = useState<NativeStore<T> | null>(() => externalStore)

  useEffect(() => {
    const owned = !externalStore
    const store = ensureStore()
    setStoreSnapshot(store)
    setState(store.get())
    const off = store.subscribe(next => setState(next))

    return () => {
      off()
      if (owned) {
        store.destroy()
        if (ownedStoreRef.current === store) ownedStoreRef.current = null
        if (activeStoreRef.current === store) activeStoreRef.current = null
      }
    }
  }, [externalStore, ensureStore])

  const set = useCallback((next: T) => ensureStore().set(next), [ensureStore])
  const update = useCallback((updater: (current: T) => T) => ensureStore().update(updater), [ensureStore])
  const patch = useCallback((partial: Partial<T>) => ensureStore().patch(partial), [ensureStore])
  const reset = useCallback(() => ensureStore().reset(), [ensureStore])
  const flush = useCallback(() => ensureStore().flush(), [ensureStore])

  return {
    state,
    set,
    update,
    patch,
    reset,
    flush,
    store: externalStore ?? storeSnapshot,
  }
}

export interface UseSpeechRecognitionReturn {
  available: boolean
  listening: boolean
  transcript: string
  isFinal: boolean
  start: (options?: SpeechRecognitionOptions) => ReturnType<typeof speechRecognition.start>
  stop: () => Promise<void>
}

/**
 * On-device speech-to-text hook with live partial and final transcripts.
 */
export function useSpeechRecognition(): UseSpeechRecognitionReturn {
  const [available, setAvailable] = useState(false)
  const [listening, setListening] = useState(false)
  const [transcript, setTranscript] = useState('')
  const [isFinal, setIsFinal] = useState(false)

  useEffect(() => {
    let active = true
    speechRecognition.isAvailable().then((ok) => {
      if (active) setAvailable(ok)
    }).catch(() => {})

    const offPartial = speechRecognition.onPartial((event) => {
      if (!active) return
      const text = event.transcript ?? event.text ?? ''
      setTranscript(text)
      setIsFinal(false)
    })
    const offFinal = speechRecognition.onFinal((event) => {
      if (!active) return
      const text = event.transcript ?? event.text ?? ''
      setTranscript(text)
      setIsFinal(true)
      setListening(false)
    })

    return () => {
      active = false
      offPartial()
      offFinal()
    }
  }, [])

  const start = useCallback(async (options?: SpeechRecognitionOptions) => {
    setIsFinal(false)
    setListening(true)
    try {
      return await speechRecognition.start(options)
    }
    catch (err) {
      setListening(false)
      throw err
    }
  }, [])

  const stop = useCallback(async () => {
    setListening(false)
    await speechRecognition.stop()
  }, [])

  return { available, listening, transcript, isFinal, start, stop }
}
