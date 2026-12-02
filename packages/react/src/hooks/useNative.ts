import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import {
  audio,
  biometrics,
  clipboard,
  createNativeStore,
  createNavigationStack,
  createOfflineQueue,
  createVirtualList,
  deepLink,
  dialog,
  dragDrop,
  focusMode,
  network,
  payments,
  prefs,
  printer,
  runtime,
  shortcuts,
  speechRecognition,
  theme,
  viewport,
  type BeforePopGuard,
  type CapabilitiesManifest,
  type EscPosEncodeOptions,
  type KeyboardMetrics,
  type KitchenTicket,
  type NativePaymentCapabilities,
  type NativePaymentRequest,
  type NativeStore,
  type NativeStoreOptions,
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
  type ViewportMetrics,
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

/**
 * Subscribe to the OS light/dark theme across desktop, mobile, and browsers.
 */
export function useTheme() {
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

/**
 * Read and write system clipboard contents (with automatic browser fallback).
 */
export function useClipboard() {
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

/**
 * Open native file pickers, alerts, confirms, prompts, color picker, and folder access dialogs.
 */
export function useDialog() {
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

/**
 * Listen for incoming custom URL scheme / universal deep links across desktop and mobile.
 */
export function useDeepLink(onUrl?: (url: string) => void) {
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
) {
  const handlerRef = useRef(handler)
  useEffect(() => {
    handlerRef.current = handler
  }, [handler])

  const enabled = options?.enabled !== false
  const description = options?.description

  useEffect(() => {
    if (!enabled || !id || !accelerator) return
    let dispose: (() => Promise<void>) | null = null
    let cancelled = false
    const bindOptions: ShortcutOptions | undefined = description !== undefined || options?.enabled !== undefined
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
  }, [id, accelerator, enabled, description, options])
}

/**
 * Subscribe to native OS file drops onto the Craft window.
 */
export function useFileDrop(onDrop: (paths: string[]) => void) {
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

/**
 * Access native OS preferences (CFPreferences on macOS, localStorage in browsers).
 */
export function usePrefs() {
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

/**
 * Inspect the host's live capability manifest and query feature availability.
 */
export function useCapabilities() {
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

/**
 * Inspect native Apple Pay / Google Pay / PaymentSheet availability and present checkout sheets.
 */
export function usePayments() {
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

/**
 * Print ESC/POS thermal kitchen tickets or render HTML receipts via OS print dialogs.
 */
export function usePrinter() {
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

/**
 * Live network connectivity status across iOS, Android, desktop, and web.
 */
export function useNetwork() {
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

/**
 * Unified Face ID / Touch ID / Fingerprint biometrics hook across iOS, Android, and macOS.
 */
export function useBiometrics() {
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

/**
 * Native audio playback and recording hook.
 */
export function useAudio() {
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

/**
 * Native Focus / Do Not Disturb & Shortcuts hook.
 */
export function useFocusMode() {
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
  }, [options.totalCount])

  useEffect(() => {
    if (options.columns !== undefined) {
      listRef.current?.setColumns(options.columns)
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

/**
 * Cross-platform navigation stack hook with Android hardware back-button support.
 * Safe under React 18 StrictMode double-mount: recreates a fresh stack if the
 * previous instance was destroyed on cleanup.
 */
export function useNavigation(options?: NavigationStackOptions) {
  const optionsRef = useRef(options)
  optionsRef.current = options

  const navRef = useRef<NavigationStack | null>(null)
  const destroyedRef = useRef(false)
  if (!navRef.current) {
    navRef.current = createNavigationStack(options)
  }

  const [current, setCurrent] = useState<NavigationEntry>(() => navRef.current!.current())
  const [stack, setStack] = useState<NavigationEntry[]>(() => navRef.current!.stack())

  useEffect(() => {
    if (!navRef.current || destroyedRef.current) {
      navRef.current = createNavigationStack(optionsRef.current)
      destroyedRef.current = false
    }
    const nav = navRef.current
    setCurrent(nav.current())
    setStack(nav.stack())

    const off = nav.onChange((event) => {
      setCurrent(event.current)
      setStack(event.stack)
    })
    return () => {
      off()
      nav.destroy()
      destroyedRef.current = true
    }
  }, [])

  const push: NavigationStack['push'] = useCallback(
    (path, opts) => navRef.current!.push(path, opts),
    [],
  )
  const pop = useCallback(() => navRef.current!.pop(), [])
  const popToRoot = useCallback(() => navRef.current!.popToRoot(), [])
  const replace: NavigationStack['replace'] = useCallback(
    (path, opts) => navRef.current!.replace(path, opts),
    [],
  )
  const reset: NavigationStack['reset'] = useCallback(
    (path, opts) => navRef.current!.reset(path, opts),
    [],
  )
  const matchRoute: NavigationStack['matchRoute'] = useCallback(
    (pattern, constraints) => navRef.current!.matchRoute(pattern, constraints),
    [],
  )
  const onBeforePop = useCallback(
    (guard: BeforePopGuard) => navRef.current!.onBeforePop(guard),
    [],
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

/**
 * Offline-first persistent sync queue hook with automatic reconnect flushing.
 * Safe under React 18 StrictMode double-mount: recreates a fresh queue if the
 * previous instance was destroyed on cleanup.
 */
export function useOfflineQueue<TPayload = unknown>(options: OfflineQueueOptions<TPayload>) {
  const optionsRef = useRef(options)
  optionsRef.current = options

  const queueRef = useRef<OfflineQueue<TPayload> | null>(null)
  const destroyedRef = useRef(false)
  if (!queueRef.current) {
    queueRef.current = createOfflineQueue(options)
  }

  const [status, setStatus] = useState<OfflineQueueStatus>(() => queueRef.current!.getStatus())

  useEffect(() => {
    let active = true
    if (!queueRef.current || destroyedRef.current) {
      queueRef.current = createOfflineQueue(optionsRef.current)
      destroyedRef.current = false
    }
    const queue = queueRef.current
    setStatus(queue.getStatus())
    void queue.hydrate().catch(() => {})
    const off = queue.onStatusChange((next) => {
      if (active) setStatus(next)
    })
    return () => {
      active = false
      off()
      queue.destroy()
      destroyedRef.current = true
    }
  }, [])

  const enqueue: OfflineQueue<TPayload>['enqueue'] = useCallback(
    (type, payload, opts) => queueRef.current!.enqueue(type, payload, opts),
    [],
  )
  const flush = useCallback(() => queueRef.current!.flush(), [])
  const getPending = useCallback(() => queueRef.current!.getPending(), [])
  const pause = useCallback(() => queueRef.current!.pause(), [])
  const resume = useCallback(() => queueRef.current!.resume(), [])
  const clear = useCallback(() => queueRef.current!.clear(), [])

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

/**
 * Reactive persisted native state store hook with cross-window sync.
 * Pass either a shared `NativeStore<T>` instance or `NativeStoreOptions<T>`.
 * Safe under React 18 StrictMode double-mount and handles changing external `store` props.
 */
export function useNativeStore<T>(optionsOrStore: NativeStoreOptions<T> | NativeStore<T>) {
  const externalStore = isNativeStoreInstance(optionsOrStore) ? optionsOrStore : null
  const optionsRef = useRef<NativeStoreOptions<T> | null>(externalStore ? null : (optionsOrStore as NativeStoreOptions<T>))
  if (!externalStore) {
    optionsRef.current = optionsOrStore as NativeStoreOptions<T>
  }

  const ownedStoreRef = useRef<NativeStore<T> | null>(null)
  const ownedDestroyedRef = useRef(false)
  if (!externalStore && !ownedStoreRef.current) {
    ownedStoreRef.current = createNativeStore(optionsOrStore as NativeStoreOptions<T>)
  }

  const activeStoreRef = useRef<NativeStore<T>>(externalStore ?? ownedStoreRef.current!)
  activeStoreRef.current = externalStore ?? ownedStoreRef.current!

  const [state, setState] = useState<T>(() => activeStoreRef.current.get())
  const [, setStoreRevision] = useState(0)

  useEffect(() => {
    let store: NativeStore<T>
    let owned = false
    if (externalStore) {
      store = externalStore
    }
    else {
      if (!ownedStoreRef.current || ownedDestroyedRef.current) {
        ownedStoreRef.current = createNativeStore(optionsRef.current!)
        ownedDestroyedRef.current = false
        setStoreRevision(v => v + 1)
      }
      store = ownedStoreRef.current
      owned = true
    }

    activeStoreRef.current = store
    setState(store.get())
    const off = store.subscribe(next => setState(next))

    return () => {
      off()
      if (owned) {
        store.destroy()
        ownedDestroyedRef.current = true
      }
    }
  }, [externalStore])

  const set = useCallback((next: T) => activeStoreRef.current.set(next), [])
  const update = useCallback((updater: (current: T) => T) => activeStoreRef.current.update(updater), [])
  const patch = useCallback((partial: Partial<T>) => activeStoreRef.current.patch(partial), [])
  const reset = useCallback(() => activeStoreRef.current.reset(), [])
  const flush = useCallback(() => activeStoreRef.current.flush(), [])

  return {
    state,
    set,
    update,
    patch,
    reset,
    flush,
    store: activeStoreRef.current,
  }
}

/**
 * On-device speech-to-text hook with live partial and final transcripts.
 */
export function useSpeechRecognition() {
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
