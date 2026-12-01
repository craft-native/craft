import { useCallback, useEffect, useRef, useState } from 'react';
import {
  clipboard,
  deepLink,
  dialog,
  dragDrop,
  payments,
  prefs,
  printer,
  runtime,
  shortcuts,
  theme,
  type CapabilitiesManifest,
  type EscPosEncodeOptions,
  type KitchenTicket,
  type NativePaymentCapabilities,
  type NativePaymentRequest,
  type ShortcutEvent,
  type ShortcutOptions,
  type ThemeAppearance,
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
