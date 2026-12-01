import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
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
  type CapabilitiesManifest,
  type EscPosEncodeOptions,
  type KeyboardMetrics,
  type KitchenTicket,
  type NativePaymentCapabilities,
  type NativePaymentRequest,
  type NativeStore,
  type NativeStoreOptions,
  type NavigationEntry,
  type NavigationStackOptions,
  type OfflineQueueOptions,
  type OfflineQueueStatus,
  type ShortcutEvent,
  type ShortcutOptions,
  type SpeechRecognitionOptions,
  type ThemeAppearance,
  type ViewportMetrics,
  type VirtualListOptions,
  type VirtualRange,
} from 'craft-native/client';

/**
 * Subscribe to the OS light/dark theme across desktop, mobile, and browsers.
 */
export function useTheme() {
  const [appearance, setAppearance] = useState<ThemeAppearance>('light');

  useEffect(() => {
    let active = true;
    theme.get().then((info) => {
      if (active) setAppearance(info.appearance);
    }).catch(() => {});
    const off = theme.onChange((info) => {
      if (active) setAppearance(info.appearance);
    });
    return () => {
      active = false;
      off();
    };
  }, []);

  return {
    appearance,
    isDark: appearance === 'dark',
  };
}

/**
 * Read and write system clipboard contents (with automatic browser fallback).
 */
export function useClipboard() {
  const readText = useCallback(() => clipboard.readText(), []);
  const writeText = useCallback((text: string) => clipboard.writeText(text), []);
  const readHTML = useCallback(() => clipboard.readHTML(), []);
  const writeHTML = useCallback((html: string) => clipboard.writeHTML(html), []);
  const clear = useCallback(() => clipboard.clear(), []);
  const historySnapshot = useCallback((since?: number) => clipboard.historySnapshot(since), []);

  return {
    readText,
    writeText,
    readHTML,
    writeHTML,
    clear,
    historySnapshot,
  };
}

/**
 * Open native file pickers, alerts, confirms, prompts, color picker, and folder access dialogs.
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
  };
}

/**
 * Listen for incoming custom URL scheme / universal deep links across desktop and mobile.
 */
export function useDeepLink(onUrl?: (url: string) => void) {
  const [initialUrl, setInitialUrl] = useState<string | null>(null);
  const [lastUrl, setLastUrl] = useState<string | null>(null);
  const cbRef = useRef(onUrl);

  useEffect(() => {
    cbRef.current = onUrl;
  }, [onUrl]);

  useEffect(() => {
    let active = true;
    deepLink.getInitialUrl().then((url) => {
      if (!active || !url) return;
      setInitialUrl(url);
      setLastUrl(url);
      cbRef.current?.(url);
    }).catch(() => {});

    const off = deepLink.onUrl(({ url }) => {
      if (!active) return;
      setLastUrl(url);
      cbRef.current?.(url);
    });

    return () => {
      active = false;
      off();
    };
  }, []);

  return { initialUrl, lastUrl };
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
  const handlerRef = useRef(handler);
  useEffect(() => {
    handlerRef.current = handler;
  }, [handler]);

  const enabled = options?.enabled !== false;

  useEffect(() => {
    if (!enabled || !id || !accelerator) return;
    let dispose: (() => Promise<void>) | null = null;
    let cancelled = false;

    shortcuts.bind(id, accelerator, (event) => handlerRef.current(event), options)
      .then((fn) => {
        if (cancelled) {
          void fn();
        }
        else {
          dispose = fn;
        }
      })
      .catch(() => {});

    return () => {
      cancelled = true;
      if (dispose) void dispose();
    };
  }, [id, accelerator, enabled]);
}

/**
 * Subscribe to native OS file drops onto the Craft window.
 */
export function useFileDrop(onDrop: (paths: string[]) => void) {
  const cbRef = useRef(onDrop);
  useEffect(() => {
    cbRef.current = onDrop;
  }, [onDrop]);

  useEffect(() => {
    return dragDrop.onFileDrop(({ paths }) => {
      cbRef.current(paths);
    });
  }, []);
}

/**
 * Access native OS preferences (CFPreferences on macOS, localStorage in browsers).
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
  };
}

/**
 * Inspect the host's live capability manifest and query feature availability.
 */
export function useCapabilities() {
  const [capabilities, setCapabilities] = useState<CapabilitiesManifest | null>(() => runtime.getCapabilitiesSync());
  const [loading, setLoading] = useState(capabilities === null);

  useEffect(() => {
    let active = true;
    runtime.getCapabilities()
      .then((manifest) => {
        if (active) setCapabilities(manifest);
      })
      .finally(() => {
        if (active) setLoading(false);
      });
    return () => {
      active = false;
    };
  }, []);

  const supports = useCallback((path: string) => runtime.supports(path), [capabilities]);

  return { capabilities, supports, loading };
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
  });
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    let active = true;
    payments.getCapabilities()
      .then((caps) => {
        if (active) setCapabilities(caps);
      })
      .finally(() => {
        if (active) setLoading(false);
      });
    return () => {
      active = false;
    };
  }, []);

  const presentSheet = useCallback((request: NativePaymentRequest) => payments.presentSheet(request), []);

  return { capabilities, loading, presentSheet };
}

/**
 * Print ESC/POS thermal kitchen tickets or render HTML receipts via OS print dialogs.
 */
export function usePrinter() {
  const printTicket = useCallback(
    (ticket: KitchenTicket, opts?: EscPosEncodeOptions & { printerHost?: string; printerPort?: number }) =>
      printer.printKitchenTicket(ticket, opts),
    [],
  );

  return {
    printTicket,
    encodeEscPos: printer.encodeKitchenTicketEscPos,
    renderHtml: printer.renderKitchenTicketHtml,
  };
}

/**
 * Live adaptive viewport metrics across phones, tablets, and desktop windows
 * (dimensions, `formFactor`, `sizeClass`, `orientation`, `safeArea`, `keyboardHeight`).
 */
export function useViewport(): ViewportMetrics {
  const [metrics, setMetrics] = useState<ViewportMetrics>(() => viewport.getMetrics());

  useEffect(() => {
    setMetrics(viewport.getMetrics());
    return viewport.onChange(setMetrics);
  }, []);

  return metrics;
}

/**
 * Track virtual keyboard visibility and height on iOS/Android phones and tablets.
 */
export function useKeyboard(): KeyboardMetrics {
  const [keyboard, setKeyboard] = useState<KeyboardMetrics>(() => {
    const m = viewport.getMetrics();
    return { visible: m.isKeyboardVisible, height: m.keyboardHeight };
  });

  useEffect(() => {
    return viewport.onKeyboard(setKeyboard);
  }, []);

  return keyboard;
}

/**
 * Live network connectivity status across iOS, Android, desktop, and web.
 */
export function useNetwork() {
  const [status, setStatus] = useState<{ type: string; isConnected: boolean }>({
    type: 'unknown',
    isConnected: typeof navigator === 'undefined' ? true : navigator.onLine,
  });

  useEffect(() => {
    let active = true;
    network.getStatus().then((s) => {
      if (active) setStatus(s);
    }).catch(() => {});
    const off = network.onChange((s) => {
      if (active) setStatus(s);
    });
    return () => {
      active = false;
      off();
    };
  }, []);

  return status;
}

/**
 * Unified Face ID / Touch ID / Fingerprint biometrics hook across iOS, Android, and macOS.
 */
export function useBiometrics() {
  const [available, setAvailable] = useState(false);
  const [biometricType, setBiometricType] = useState<string | null>(null);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    let active = true;
    Promise.all([biometrics.isAvailable(), biometrics.getBiometricType()])
      .then(([avail, type]) => {
        if (!active) return;
        setAvailable(avail);
        setBiometricType(type);
      })
      .catch(() => {})
      .finally(() => {
        if (active) setLoading(false);
      });
    return () => {
      active = false;
    };
  }, []);

  const authenticate = useCallback((reason: string) => biometrics.authenticate(reason), []);

  return { available, biometricType, loading, authenticate };
}

/**
 * Native audio playback and recording hook.
 */
export function useAudio() {
  return {
    play: audio.play,
    playSystemSound: audio.playSystemSound,
    stop: audio.stop,
    isPlaying: audio.isPlaying,
    startRecording: audio.startRecording,
    stopRecording: audio.stopRecording,
    isRecording: audio.isRecording,
  };
}

/**
 * Native Focus / Do Not Disturb & Shortcuts hook.
 */
export function useFocusMode() {
  return {
    getStatus: focusMode.getStatus,
    requestAuthorization: focusMode.requestAuthorization,
    setEnabled: focusMode.setEnabled,
    runShortcut: focusMode.runShortcut,
    listShortcuts: focusMode.listShortcuts,
  };
}

/**
 * 120fps virtual list / adaptive grid hook for React.
 */
export function useVirtualList(options: VirtualListOptions & { scrollTop: number; viewportHeight: number }): VirtualRange & {
  measureItem: (index: number, height: number) => boolean;
  scrollToIndex: (index: number, align?: 'start' | 'center' | 'end' | 'auto') => number;
} {
  const listRef = useRef<ReturnType<typeof createVirtualList> | null>(null);
  const [measureVersion, setMeasureVersion] = useState(0);

  if (!listRef.current) {
    listRef.current = createVirtualList(options);
  }

  useEffect(() => {
    listRef.current?.setTotalCount(options.totalCount);
  }, [options.totalCount]);

  useEffect(() => {
    if (options.columns !== undefined) {
      listRef.current?.setColumns(options.columns);
    }
  }, [options.columns]);

  const measureItem = useCallback((index: number, height: number) => {
    const changed = listRef.current?.measureItem(index, height) ?? false;
    if (changed) setMeasureVersion(v => v + 1);
    return changed;
  }, []);

  const scrollToIndex = useCallback(
    (index: number, align: 'start' | 'center' | 'end' | 'auto' = 'auto') =>
      listRef.current?.scrollToIndex(index, options.viewportHeight, options.scrollTop, align) ?? 0,
    [options.viewportHeight, options.scrollTop],
  );

  const range = useMemo(
    () => listRef.current!.getVisibleRange(options.scrollTop, options.viewportHeight),
    [options.scrollTop, options.viewportHeight, options.totalCount, options.columns, measureVersion],
  );

  return { ...range, measureItem, scrollToIndex };
}

/**
 * Cross-platform navigation stack hook with Android hardware back-button support.
 */
export function useNavigation(options?: NavigationStackOptions) {
  const navRef = useRef<ReturnType<typeof createNavigationStack> | null>(null);
  if (!navRef.current) {
    navRef.current = createNavigationStack(options);
  }
  const nav = navRef.current;

  const [current, setCurrent] = useState<NavigationEntry>(() => nav.current());
  const [stack, setStack] = useState<NavigationEntry[]>(() => nav.stack());

  useEffect(() => {
    const off = nav.onChange((event) => {
      setCurrent(event.current);
      setStack(event.stack);
    });
    return () => {
      off();
      nav.destroy();
    };
  }, [nav]);

  return {
    current,
    stack,
    canGoBack: stack.length > 1,
    push: nav.push,
    pop: nav.pop,
    popToRoot: nav.popToRoot,
    replace: nav.replace,
    reset: nav.reset,
    matchRoute: nav.matchRoute,
    onBeforePop: nav.onBeforePop,
  };
}

/**
 * Offline-first persistent sync queue hook with automatic reconnect flushing.
 */
export function useOfflineQueue<TPayload = unknown>(options: OfflineQueueOptions<TPayload>) {
  const queueRef = useRef<ReturnType<typeof createOfflineQueue<TPayload>> | null>(null);
  if (!queueRef.current) {
    queueRef.current = createOfflineQueue(options);
  }
  const queue = queueRef.current;
  const [status, setStatus] = useState<OfflineQueueStatus>(() => queue.getStatus());

  useEffect(() => {
    void queue.hydrate();
    const off = queue.onStatusChange(setStatus);
    return () => {
      off();
      queue.destroy();
    };
  }, [queue]);

  return {
    status,
    enqueue: queue.enqueue,
    flush: queue.flush,
    getPending: queue.getPending,
    pause: queue.pause,
    resume: queue.resume,
    clear: queue.clear,
  };
}

function isNativeStoreInstance<T>(value: NativeStoreOptions<T> | NativeStore<T>): value is NativeStore<T> {
  return typeof (value as NativeStore<T>).get === 'function' && typeof (value as NativeStore<T>).subscribe === 'function';
}

/**
 * Reactive persisted native state store hook with cross-window sync.
 * Pass either a shared `NativeStore<T>` instance or `NativeStoreOptions<T>`.
 */
export function useNativeStore<T>(optionsOrStore: NativeStoreOptions<T> | NativeStore<T>) {
  const ownedRef = useRef(false);
  const storeRef = useRef<NativeStore<T> | null>(null);
  if (!storeRef.current) {
    if (isNativeStoreInstance(optionsOrStore)) {
      storeRef.current = optionsOrStore;
      ownedRef.current = false;
    }
    else {
      storeRef.current = createNativeStore(optionsOrStore);
      ownedRef.current = true;
    }
  }
  const store = storeRef.current;
  const [state, setState] = useState<T>(() => store.get());

  useEffect(() => {
    setState(store.get());
    const off = store.subscribe(next => setState(next));
    return () => {
      off();
      if (ownedRef.current) {
        store.destroy();
      }
    };
  }, [store]);

  return {
    state,
    set: store.set,
    update: store.update,
    patch: store.patch,
    reset: store.reset,
    flush: store.flush,
    store,
  };
}

/**
 * On-device speech-to-text hook with live partial and final transcripts.
 */
export function useSpeechRecognition() {
  const [available, setAvailable] = useState(false);
  const [listening, setListening] = useState(false);
  const [transcript, setTranscript] = useState('');
  const [isFinal, setIsFinal] = useState(false);

  useEffect(() => {
    let active = true;
    speechRecognition.isAvailable().then((ok) => {
      if (active) setAvailable(ok);
    }).catch(() => {});

    const offPartial = speechRecognition.onPartial((event) => {
      if (!active) return;
      const text = event.transcript ?? event.text ?? '';
      setTranscript(text);
      setIsFinal(false);
    });
    const offFinal = speechRecognition.onFinal((event) => {
      if (!active) return;
      const text = event.transcript ?? event.text ?? '';
      setTranscript(text);
      setIsFinal(true);
      setListening(false);
    });

    return () => {
      active = false;
      offPartial();
      offFinal();
    };
  }, []);

  const start = useCallback(async (options?: SpeechRecognitionOptions) => {
    setIsFinal(false);
    setListening(true);
    try {
      return await speechRecognition.start(options);
    }
    catch (err) {
      setListening(false);
      throw err;
    }
  }, []);

  const stop = useCallback(async () => {
    setListening(false);
    await speechRecognition.stop();
  }, []);

  return { available, listening, transcript, isFinal, start, stop };
}
