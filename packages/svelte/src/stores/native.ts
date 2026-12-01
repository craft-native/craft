import { derived, readable } from 'svelte/store';
import type { Readable } from 'svelte/store';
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
  theme as nativeTheme,
  type CapabilitiesManifest,
  type ThemeAppearance,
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

export {
  clipboard as nativeClipboard,
  dialog as nativeDialog,
  dragDrop as nativeDragDrop,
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
