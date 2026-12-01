import { computed, onMounted, onUnmounted, ref } from 'vue';
import {
  audio,
  biometrics,
  clipboard,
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
  theme,
  viewport,
  type CapabilitiesManifest,
  type EscPosEncodeOptions,
  type KeyboardMetrics,
  type KitchenTicket,
  type NativePaymentCapabilities,
  type NativePaymentRequest,
  type ShortcutEvent,
  type ShortcutOptions,
  type ThemeAppearance,
  type ViewportMetrics,
} from 'craft-native/client';

/**
 * Reactive OS light/dark theme composable across desktop, mobile, and browsers.
 */
export function useTheme() {
  const appearance = ref<ThemeAppearance>('light');
  const isDark = computed(() => appearance.value === 'dark');
  let off: (() => void) | null = null;

  onMounted(() => {
    theme.get().then((info) => {
      appearance.value = info.appearance;
    }).catch(() => {});
    off = theme.onChange((info) => {
      appearance.value = info.appearance;
    });
  });

  onUnmounted(() => {
    off?.();
    off = null;
  });

  return { appearance, isDark };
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
  };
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
  };
}

/**
 * Reactive deep-link composable across desktop and mobile.
 */
export function useDeepLink(onUrl?: (url: string) => void) {
  const initialUrl = ref<string | null>(null);
  const lastUrl = ref<string | null>(null);
  let off: (() => void) | null = null;

  onMounted(() => {
    deepLink.getInitialUrl().then((url) => {
      if (!url) return;
      initialUrl.value = url;
      lastUrl.value = url;
      onUrl?.(url);
    }).catch(() => {});
    off = deepLink.onUrl(({ url }) => {
      lastUrl.value = url;
      onUrl?.(url);
    });
  });

  onUnmounted(() => {
    off?.();
    off = null;
  });

  return { initialUrl, lastUrl };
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
  let dispose: (() => Promise<void>) | null = null;
  let unmounted = false;

  onMounted(() => {
    shortcuts.bind(id, accelerator, handler, options)
      .then((fn) => {
        if (unmounted) void fn();
        else dispose = fn;
      })
      .catch(() => {});
  });

  onUnmounted(() => {
    unmounted = true;
    if (dispose) void dispose();
    dispose = null;
  });
}

/**
 * Subscribe to native OS file drops scoped to the current component lifecycle.
 */
export function useFileDrop(onDrop: (paths: string[]) => void) {
  let off: (() => void) | null = null;

  onMounted(() => {
    off = dragDrop.onFileDrop(({ paths }) => onDrop(paths));
  });

  onUnmounted(() => {
    off?.();
    off = null;
  });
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
  };
}

/**
 * Reactive host capability manifest composable.
 */
export function useCapabilities() {
  const capabilities = ref<CapabilitiesManifest | null>(runtime.getCapabilitiesSync());
  const loading = ref(capabilities.value === null);

  onMounted(() => {
    runtime.getCapabilities()
      .then((manifest) => {
        capabilities.value = manifest;
      })
      .finally(() => {
        loading.value = false;
      });
  });

  const supports = (path: string) => runtime.supports(path);

  return { capabilities, supports, loading };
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
  });
  const loading = ref(true);

  onMounted(() => {
    payments.getCapabilities()
      .then((caps) => {
        capabilities.value = caps;
      })
      .finally(() => {
        loading.value = false;
      });
  });

  const presentSheet = (request: NativePaymentRequest) => payments.presentSheet(request);

  return { capabilities, loading, presentSheet };
}

/**
 * Composable for ESC/POS thermal receipt and AirPrint/Android Print tickets.
 */
export function usePrinter() {
  const printTicket = (ticket: KitchenTicket, opts?: EscPosEncodeOptions & { printerHost?: string; printerPort?: number }) =>
    printer.printKitchenTicket(ticket, opts);

  return {
    printTicket,
    encodeEscPos: printer.encodeKitchenTicketEscPos,
    renderHtml: printer.renderKitchenTicketHtml,
  };
}

/**
 * Reactive adaptive viewport composable across phones, tablets, and desktop windows.
 */
export function useViewport() {
  const metrics = ref<ViewportMetrics>(viewport.getMetrics());
  let off: (() => void) | null = null;

  onMounted(() => {
    metrics.value = viewport.getMetrics();
    off = viewport.onChange((next) => {
      metrics.value = next;
    });
  });

  onUnmounted(() => {
    off?.();
    off = null;
  });

  return {
    metrics,
    formFactor: computed(() => metrics.value.formFactor),
    sizeClass: computed(() => metrics.value.sizeClass),
    orientation: computed(() => metrics.value.orientation),
    isKeyboardVisible: computed(() => metrics.value.isKeyboardVisible),
    keyboardHeight: computed(() => metrics.value.keyboardHeight),
  };
}

/**
 * Reactive virtual keyboard composable for phones and tablets.
 */
export function useKeyboard() {
  const initial = viewport.getMetrics();
  const keyboard = ref<KeyboardMetrics>({
    visible: initial.isKeyboardVisible,
    height: initial.keyboardHeight,
  });
  let off: (() => void) | null = null;

  onMounted(() => {
    off = viewport.onKeyboard((next) => {
      keyboard.value = next;
    });
  });

  onUnmounted(() => {
    off?.();
    off = null;
  });

  return {
    keyboard,
    visible: computed(() => keyboard.value.visible),
    height: computed(() => keyboard.value.height),
  };
}

/**
 * Reactive network reachability composable across iOS, Android, desktop, and web.
 */
export function useNetwork() {
  const status = ref<{ type: string; isConnected: boolean }>({
    type: 'unknown',
    isConnected: typeof navigator === 'undefined' ? true : navigator.onLine,
  });
  let off: (() => void) | null = null;

  onMounted(() => {
    network.getStatus().then((s) => {
      status.value = s;
    }).catch(() => {});
    off = network.onChange((s) => {
      status.value = s;
    });
  });

  onUnmounted(() => {
    off?.();
    off = null;
  });

  return {
    status,
    isConnected: computed(() => status.value.isConnected),
    type: computed(() => status.value.type),
  };
}

/**
 * Unified Face ID / Touch ID / Fingerprint biometrics composable across iOS, Android, and macOS.
 */
export function useBiometrics() {
  const available = ref(false);
  const biometricType = ref<string | null>(null);
  const loading = ref(true);

  onMounted(() => {
    Promise.all([biometrics.isAvailable(), biometrics.getBiometricType()])
      .then(([avail, type]) => {
        available.value = avail;
        biometricType.value = type;
      })
      .catch(() => {})
      .finally(() => {
        loading.value = false;
      });
  });

  const authenticate = (reason: string): Promise<boolean> => biometrics.authenticate(reason);

  return { available, biometricType, loading, authenticate };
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
  };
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
  };
}
