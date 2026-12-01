import { derived, readable } from 'svelte/store';
import type { Readable } from 'svelte/store';
import {
  audio,
  biometrics,
  clipboard,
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
  theme as nativeTheme,
  viewport as nativeViewport,
  type CapabilitiesManifest,
  type KeyboardMetrics,
  type ThemeAppearance,
  type ViewportMetrics,
} from 'craft-native/client';

/**
 * Reactive store tracking the OS light/dark appearance across desktop, mobile, and browsers.
 */
export const theme: Readable<ThemeAppearance> = readable<ThemeAppearance>('light', (set) => {
  if (typeof window === 'undefined') return () => {};

  let active = true;
  nativeTheme.get().then((info) => {
    if (active) set(info.appearance);
  }).catch(() => {});

  const off = nativeTheme.onChange((info) => {
    if (active) set(info.appearance);
  });

  return () => {
    active = false;
    off();
  };
});

/**
 * Derived boolean store for dark mode.
 */
export const isDark: Readable<boolean> = derived(theme, ($theme) => $theme === 'dark');

/**
 * Reactive store emitting the initial and most recent deep-link URL.
 */
export const deepLinkUrl: Readable<string | null> = readable<string | null>(null, (set) => {
  if (typeof window === 'undefined') return () => {};

  let active = true;
  deepLink.getInitialUrl().then((url) => {
    if (active && url) set(url);
  }).catch(() => {});

  const off = deepLink.onUrl(({ url }) => {
    if (active) set(url);
  });

  return () => {
    active = false;
    off();
  };
});

/**
 * Reactive store holding the host's live capability manifest.
 */
export const capabilities: Readable<CapabilitiesManifest | null> = readable<CapabilitiesManifest | null>(
  runtime.getCapabilitiesSync(),
  (set) => {
    if (typeof window === 'undefined') return () => {};
    let active = true;
    runtime.getCapabilities().then((manifest) => {
      if (active) set(manifest);
    }).catch(() => {});
    return () => {
      active = false;
    };
  },
);

/**
 * Reactive store emitting live adaptive viewport metrics across phone, tablet, and desktop.
 */
export const viewport: Readable<ViewportMetrics> = readable<ViewportMetrics>(
  nativeViewport.getMetrics(),
  (set) => {
    if (typeof window === 'undefined') return () => {};
    set(nativeViewport.getMetrics());
    return nativeViewport.onChange(set);
  },
);

/**
 * Reactive store tracking virtual keyboard visibility and height on mobile/tablet.
 */
export const keyboard: Readable<KeyboardMetrics> = readable<KeyboardMetrics>(
  { visible: false, height: 0 },
  (set) => {
    if (typeof window === 'undefined') return () => {};
    const m = nativeViewport.getMetrics();
    set({ visible: m.isKeyboardVisible, height: m.keyboardHeight });
    return nativeViewport.onKeyboard(set);
  },
);

/**
 * Reactive store tracking network reachability across iOS, Android, desktop, and web.
 */
export const networkStatus: Readable<{ type: string; isConnected: boolean }> = readable<{ type: string; isConnected: boolean }>(
  { type: 'unknown', isConnected: typeof navigator === 'undefined' ? true : navigator.onLine },
  (set) => {
    if (typeof window === 'undefined') return () => {};
    let active = true;
    network.getStatus().then((s) => {
      if (active) set(s);
    }).catch(() => {});
    const off = network.onChange((s) => {
      if (active) set(s);
    });
    return () => {
      active = false;
      off();
    };
  },
);

export {
  audio as nativeAudio,
  biometrics as nativeBiometrics,
  clipboard as nativeClipboard,
  createNavigationStack,
  createOfflineQueue,
  createVirtualList,
  dialog as nativeDialog,
  dragDrop as nativeDragDrop,
  focusMode as nativeFocusMode,
  payments as nativePayments,
  prefs as nativePrefs,
  printer as nativePrinter,
  shortcuts as nativeShortcuts,
};

/**
 * Subscribe to native OS file drops onto the Craft window.
 */
export function onFileDrop(callback: (paths: string[]) => void): () => void {
  return dragDrop.onFileDrop(({ paths }) => callback(paths));
}
