import { ref, onMounted, onUnmounted, computed, watch } from 'vue';

// Core owns Window.craft; bindings retain their legacy flat host view.
import type { CraftBindingsAPI as CraftAPI } from 'craft-native';

/**
 * Composable to access the Craft API
 */
export function useCraft() {
  const craft = ref<CraftAPI | null>(null);
  const isReady = ref(false);
  let checkCraft: ReturnType<typeof setInterval> | null = null;
  let readyListener: (() => void) | null = null;

  const cleanup = () => {
    if (checkCraft !== null) {
      clearInterval(checkCraft);
      checkCraft = null;
    }
    if (readyListener && typeof window !== 'undefined') {
      window.removeEventListener('craft:ready', readyListener);
      readyListener = null;
    }
  };

  onMounted(() => {
    if (typeof window === 'undefined') return;

    const attach = () => {
      if (window.craft) {
        craft.value = window.craft as unknown as CraftAPI;
        isReady.value = true;
        cleanup();
        return true;
      }
      return false;
    };

    if (attach()) return;

    readyListener = () => {
      attach();
    };
    window.addEventListener('craft:ready', readyListener);
    checkCraft = setInterval(() => {
      attach();
    }, 100);
  });

  onUnmounted(cleanup);

  return { craft, isReady };
}

/**
 * Composable to get platform information
 */
export function usePlatform() {
  const { craft, isReady } = useCraft();
  const platform = ref<{ platform: string; version: string } | null>(null);
  const loading = ref(true);
  const error = ref<Error | null>(null);

  watch(isReady, async (ready) => {
    if (ready && craft.value) {
      try {
        platform.value = await craft.value.getPlatform();
      }
catch (err) {
        error.value = err as Error;
      }
finally {
        loading.value = false;
      }
    }
  }, { immediate: true });

  return { platform, loading, error };
}

/**
 * Composable to get device information
 */
export function useDeviceInfo() {
  const { craft, isReady } = useCraft();
  const deviceInfo = ref<{ platform: string; model: string; os_version: string } | null>(null);
  const loading = ref(true);
  const error = ref<Error | null>(null);

  watch(isReady, async (ready) => {
    if (ready && craft.value) {
      try {
        deviceInfo.value = await craft.value.getDeviceInfo();
      }
catch (err) {
        error.value = err as Error;
      }
finally {
        loading.value = false;
      }
    }
  }, { immediate: true });

  return { deviceInfo, loading, error };
}

/**
 * Composable to show toast notifications
 */
export function useToast() {
  const { craft, isReady } = useCraft();

  const showToast = async (message: string, duration: 'short' | 'long' = 'short') => {
    if (!isReady.value || !craft.value) {
      console.warn('Craft not ready');
      return;
    }
    await craft.value.showToast(message, duration);
  };

  return { showToast };
}

/**
 * Composable to trigger haptic feedback
 */
export function useHaptic() {
  const { craft, isReady } = useCraft();

  const haptic = async (type: string = 'selection') => {
    if (!isReady.value || !craft.value) {
      console.warn('Craft not ready');
      return;
    }
    try {
      await craft.value.haptic(type);
    }
    catch (error) {
      // Feedback: an app built with haptics off plays nothing, the same as
      // Craft not being ready. Any other failure still reaches the caller.
      if ((error as { code?: string } | null)?.code !== 'CAPABILITY_DISABLED') throw error;
    }
  };

  return { haptic };
}

/**
 * Composable to request permissions
 */
export function usePermission(permission: string) {
  const { craft, isReady } = useCraft();
  const granted = ref<boolean | null>(null);
  const loading = ref(false);
  const error = ref<Error | null>(null);

  const request = async () => {
    if (!isReady.value || !craft.value) {
      console.warn('Craft not ready');
      return;
    }

    loading.value = true;
    try {
      const result = await craft.value.requestPermission(permission);
      granted.value = result.granted;
    }
catch (err) {
      error.value = err as Error;
    }
finally {
      loading.value = false;
    }
  };

  return { granted, request, loading, error };
}

/**
 * Composable to listen to Craft events
 */
export function useCraftEvent(event: string, callback: (...args: any[]) => void) {
  const { craft, isReady } = useCraft();

  const unsubscribe = () => {
    if (craft.value) {
      craft.value.off(event, callback);
    }
  };

  watch(isReady, (ready) => {
    if (ready && craft.value) {
      craft.value.on(event, callback);
    }
  }, { immediate: true });

  onUnmounted(unsubscribe);

  return { unsubscribe };
}

/**
 * Composable to invoke Craft methods
 */
export function useCraftInvoke() {
  const { craft, isReady } = useCraft();

  const invoke = async (method: string, params?: any) => {
    if (!isReady.value || !craft.value) {
      throw new Error('Craft not ready');
    }
    return await craft.value.invoke(method, params);
  };

  return { invoke, isReady };
}

/**
 * Composable to check if running on mobile
 */
export function useIsMobile() {
  const { platform } = usePlatform();

  const isMobile = computed(() => {
    if (!platform.value) return false;
    return platform.value.platform === 'ios' || platform.value.platform === 'android';
  });

  return isMobile;
}

/**
 * Composable to check if running on desktop
 */
export function useIsDesktop() {
  const { platform } = usePlatform();

  const isDesktop = computed(() => {
    if (!platform.value) return false;
    return ['macos', 'windows', 'linux'].includes(platform.value.platform);
  });

  return isDesktop;
}

// Re-export composables
export * from './composables/useWindow.js';
export * from './composables/useTray.js';
export * from './composables/useNotification.js';
export * from './composables/useFileSystem.js';
export * from './composables/useDatabase.js';
export * from './composables/useHttp.js';
export * from './composables/useNative.js';
