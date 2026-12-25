import { ref, onMounted, onUnmounted, computed, watch, type ComputedRef, type Ref } from 'vue'
import type { CraftBindingsAPI as CraftAPI } from 'craft-native'
import { runtime } from 'craft-native/runtime'
import {
  fetchDeviceInfo,
  fetchPlatformInfo,
  getCachedDeviceInfo,
  getCachedPlatform,
  getCraftGlobal,
  requestCraftPermission,
  showCraftToast,
  subscribeCraftEvent,
  subscribeCraftReady,
  triggerCraftHaptic,
  type DeviceInfoResult,
  type PlatformInfo,
} from './craft-bridge.js'

export type { DeviceInfoResult, PlatformInfo } from './craft-bridge.js'

export interface UseCraftReturn {
  craft: Ref<CraftAPI | null>
  isReady: Ref<boolean>
}

/**
 * Composable to access the Craft API
 */
export function useCraft(): UseCraftReturn {
  const craft = ref<CraftAPI | null>(null)
  const isReady = ref(false)
  let unsubscribeReady: (() => void) | null = null

  const cleanup = () => {
    unsubscribeReady?.()
    unsubscribeReady = null
  }

  onMounted(() => {
    if (typeof window === 'undefined') return

    const attach = (): boolean => {
      const api = getCraftGlobal()
      if (api) {
        craft.value = api
        isReady.value = true
        cleanup()
        return true
      }
      return false
    }

    if (attach()) return

    unsubscribeReady = subscribeCraftReady(() => {
      attach()
    })
  })

  onUnmounted(cleanup)

  return { craft, isReady }
}

export interface UsePlatformReturn {
  platform: Ref<PlatformInfo | null>
  loading: Ref<boolean>
  error: Ref<Error | null>
}

/**
 * Composable to get platform information
 */
export function usePlatform(): UsePlatformReturn {
  const { craft, isReady } = useCraft()
  const platform = ref<PlatformInfo | null>(null)
  const loading = ref(true)
  const error = ref<Error | null>(null)
  let isActive = true

  onUnmounted(() => {
    isActive = false
  })

  watch(isReady, async (ready) => {
    if (ready && craft.value) {
      const cached = getCachedPlatform(craft.value)
      if (cached) {
        platform.value = cached
        loading.value = false
        return
      }
      try {
        const info = await fetchPlatformInfo(craft.value)
        if (isActive) platform.value = info
      }
      catch (err) {
        if (isActive) error.value = err as Error
      }
      finally {
        if (isActive) loading.value = false
      }
    }
  }, { immediate: true })

  return { platform, loading, error }
}

export interface UseDeviceInfoReturn {
  deviceInfo: Ref<DeviceInfoResult | null>
  loading: Ref<boolean>
  error: Ref<Error | null>
}

/**
 * Composable to get device information
 */
export function useDeviceInfo(): UseDeviceInfoReturn {
  const { craft, isReady } = useCraft()
  const deviceInfo = ref<DeviceInfoResult | null>(null)
  const loading = ref(true)
  const error = ref<Error | null>(null)
  let isActive = true

  onUnmounted(() => {
    isActive = false
  })

  watch(isReady, async (ready) => {
    if (ready && craft.value) {
      const cached = getCachedDeviceInfo(craft.value)
      if (cached) {
        deviceInfo.value = cached
        loading.value = false
        return
      }
      try {
        const info = await fetchDeviceInfo(craft.value)
        if (isActive) deviceInfo.value = info
      }
      catch (err) {
        if (isActive) error.value = err as Error
      }
      finally {
        if (isActive) loading.value = false
      }
    }
  }, { immediate: true })

  return { deviceInfo, loading, error }
}

export interface UseToastReturn {
  showToast: (message: string, duration?: 'short' | 'long') => Promise<void>
}

/**
 * Composable to show toast notifications
 */
export function useToast(): UseToastReturn {
  const { craft, isReady } = useCraft()

  const showToast = async (message: string, duration: 'short' | 'long' = 'short') => {
    if (!isReady.value || !craft.value) {
      console.warn('Craft not ready')
      return
    }
    await showCraftToast(craft.value, message, duration)
  }

  return { showToast }
}

export interface UseHapticReturn {
  haptic: (type?: string) => Promise<void>
}

/**
 * Composable to trigger haptic feedback
 */
export function useHaptic(): UseHapticReturn {
  const { craft, isReady } = useCraft()

  const haptic = async (type: string = 'selection') => {
    if (!isReady.value || !craft.value) {
      console.warn('Craft not ready')
      return
    }
    await triggerCraftHaptic(craft.value, type)
  }

  return { haptic }
}

export interface UsePermissionReturn {
  granted: Ref<boolean | null>
  request: () => Promise<void>
  loading: Ref<boolean>
  error: Ref<Error | null>
}

/**
 * Composable to request permissions
 */
export function usePermission(permission: string): UsePermissionReturn {
  const { craft, isReady } = useCraft()
  const granted = ref<boolean | null>(null)
  const loading = ref(false)
  const error = ref<Error | null>(null)

  const request = async () => {
    if (!isReady.value || !craft.value) {
      console.warn('Craft not ready')
      return
    }

    loading.value = true
    error.value = null
    try {
      const result = await requestCraftPermission(craft.value, permission)
      granted.value = result.granted
    }
    catch (err) {
      error.value = err as Error
    }
    finally {
      loading.value = false
    }
  }

  return { granted, request, loading, error }
}

export interface UseCraftEventReturn {
  unsubscribe: () => void
}

/**
 * Composable to listen to Craft events
 */
export function useCraftEvent(event: string, callback: (...args: any[]) => void): UseCraftEventReturn {
  const { craft, isReady } = useCraft()
  let off: (() => void) | null = null

  const unsubscribe = () => {
    off?.()
    off = null
  }

  watch(isReady, (ready) => {
    unsubscribe()
    if (ready && craft.value) {
      off = subscribeCraftEvent(craft.value, event, callback)
    }
  }, { immediate: true })

  onUnmounted(unsubscribe)

  return { unsubscribe }
}

export interface UseCraftInvokeReturn {
  invoke: (method: string, params?: any) => Promise<unknown>
  isReady: Ref<boolean>
}

/**
 * Composable to invoke Craft methods
 */
export function useCraftInvoke(): UseCraftInvokeReturn {
  const { craft, isReady } = useCraft()

  const invoke = async (method: string, params?: any) => {
    if (!isReady.value || !craft.value) {
      throw new Error('Craft not ready')
    }
    return await runtime.invoke(method, params)
  }

  return { invoke, isReady }
}

/**
 * Composable to check if running on mobile
 */
export function useIsMobile(): ComputedRef<boolean> {
  const { platform } = usePlatform()

  const isMobile = computed(() => {
    if (!platform.value) return false
    return platform.value.platform === 'ios' || platform.value.platform === 'android'
  })

  return isMobile
}

/**
 * Composable to check if running on desktop
 */
export function useIsDesktop(): ComputedRef<boolean> {
  const { platform } = usePlatform()

  const isDesktop = computed(() => {
    if (!platform.value) return false
    return ['macos', 'windows', 'linux'].includes(platform.value.platform)
  })

  return isDesktop
}

// Re-export composables
export * from './composables/useWindow.js'
export * from './composables/useTray.js'
export * from './composables/useNotification.js'
export * from './composables/useFileSystem.js'
export * from './composables/useDatabase.js'
export * from './composables/useHttp.js'
export * from './composables/useNative.js'
