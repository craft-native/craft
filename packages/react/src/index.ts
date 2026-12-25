import { useEffect, useState, useCallback, useRef, useMemo } from 'react'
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
  craft: CraftAPI | null
  isReady: boolean
}

/**
 * Hook to access the Craft API
 * @returns The Craft API object or null if not available
 */
export function useCraft(): UseCraftReturn {
  const [craft, setCraft] = useState<CraftAPI | null>(null)
  const [isReady, setIsReady] = useState(false)

  useEffect(() => {
    if (typeof window === 'undefined') return

    const attach = (): boolean => {
      const api = getCraftGlobal()
      if (api) {
        setCraft(api)
        setIsReady(true)
        return true
      }
      return false
    }

    if (attach()) return

    let unsubscribe: (() => void) | null = null
    unsubscribe = subscribeCraftReady(() => {
      if (attach()) {
        unsubscribe?.()
        unsubscribe = null
      }
    })

    return () => {
      unsubscribe?.()
      unsubscribe = null
    }
  }, [])

  return { craft, isReady }
}

export interface UsePlatformReturn {
  platform: PlatformInfo | null
  loading: boolean
  error: Error | null
}

/**
 * Hook to get platform information
 * @returns Platform information and loading state
 */
export function usePlatform(): UsePlatformReturn {
  const { craft, isReady } = useCraft()
  const [platform, setPlatform] = useState<PlatformInfo | null>(null)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<Error | null>(null)

  useEffect(() => {
    if (!isReady || !craft) return

    const cached = getCachedPlatform(craft)
    if (cached) {
      setPlatform(cached)
      setLoading(false)
      return
    }

    let active = true
    setLoading(true)
    fetchPlatformInfo(craft)
      .then((info) => {
        if (active) setPlatform(info)
      })
      .catch((err) => {
        if (active) setError(err as Error)
      })
      .finally(() => {
        if (active) setLoading(false)
      })

    return () => {
      active = false
    }
  }, [craft, isReady])

  return { platform, loading, error }
}

export interface UseDeviceInfoReturn {
  deviceInfo: DeviceInfoResult | null
  loading: boolean
  error: Error | null
}

/**
 * Hook to get device information
 * @returns Device information and loading state
 */
export function useDeviceInfo(): UseDeviceInfoReturn {
  const { craft, isReady } = useCraft()
  const [deviceInfo, setDeviceInfo] = useState<DeviceInfoResult | null>(null)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<Error | null>(null)

  useEffect(() => {
    if (!isReady || !craft) return

    const cached = getCachedDeviceInfo(craft)
    if (cached) {
      setDeviceInfo(cached)
      setLoading(false)
      return
    }

    let active = true
    setLoading(true)
    fetchDeviceInfo(craft)
      .then((info) => {
        if (active) setDeviceInfo(info)
      })
      .catch((err) => {
        if (active) setError(err as Error)
      })
      .finally(() => {
        if (active) setLoading(false)
      })

    return () => {
      active = false
    }
  }, [craft, isReady])

  return { deviceInfo, loading, error }
}

export interface UseToastReturn {
  showToast: (message: string, duration?: 'short' | 'long') => Promise<void>
}

/**
 * Hook to show toast notifications
 * @returns Function to show toast
 */
export function useToast(): UseToastReturn {
  const { craft, isReady } = useCraft()

  const showToast = useCallback(
    async (message: string, duration: 'short' | 'long' = 'short') => {
      if (!isReady || !craft) {
        console.warn('Craft not ready')
        return
      }
      await showCraftToast(craft, message, duration)
    },
    [craft, isReady],
  )

  return { showToast }
}

export interface UseHapticReturn {
  haptic: (type?: string) => Promise<void>
}

/**
 * Hook to trigger haptic feedback
 * @returns Function to trigger haptic
 */
export function useHaptic(): UseHapticReturn {
  const { craft, isReady } = useCraft()

  const haptic = useCallback(
    async (type: string = 'selection') => {
      if (!isReady || !craft) {
        console.warn('Craft not ready')
        return
      }
      await triggerCraftHaptic(craft, type)
    },
    [craft, isReady],
  )

  return { haptic }
}

export interface UsePermissionReturn {
  granted: boolean | null
  request: () => Promise<void>
  loading: boolean
  error: Error | null
}

/**
 * Hook to request permissions
 * @returns Function to request permission and permission state
 */
export function usePermission(permission: string): UsePermissionReturn {
  const { craft, isReady } = useCraft()
  const [granted, setGranted] = useState<boolean | null>(null)
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState<Error | null>(null)

  const request = useCallback(async () => {
    if (!isReady || !craft) {
      console.warn('Craft not ready')
      return
    }

    setLoading(true)
    setError(null)
    try {
      const result = await requestCraftPermission(craft, permission)
      setGranted(result.granted)
    }
    catch (err) {
      setError(err as Error)
    }
    finally {
      setLoading(false)
    }
  }, [craft, isReady, permission])

  return { granted, request, loading, error }
}

/**
 * Hook to listen to Craft events
 * @param event Event name to listen to
 * @param callback Callback function
 */
export function useCraftEvent(event: string, callback: (...args: any[]) => void): void {
  const { craft, isReady } = useCraft()
  const callbackRef = useRef(callback)

  useEffect(() => {
    callbackRef.current = callback
  }, [callback])

  useEffect(() => {
    if (!isReady || !craft) return

    const handler = (...args: any[]) => callbackRef.current(...args)
    return subscribeCraftEvent(craft, event, handler)
  }, [craft, isReady, event])
}

export interface UseCraftInvokeReturn {
  invoke: (method: string, params?: any) => Promise<unknown>
  isReady: boolean
}

/**
 * Hook to invoke Craft methods
 * @returns Function to invoke methods
 */
export function useCraftInvoke(): UseCraftInvokeReturn {
  const { craft, isReady } = useCraft()

  const invoke = useCallback(
    async (method: string, params?: any) => {
      if (!isReady || !craft) {
        throw new Error('Craft not ready')
      }
      return await runtime.invoke(method, params)
    },
    [craft, isReady],
  )

  return { invoke, isReady }
}

/**
 * Hook to check if running on mobile
 * @returns Whether running on mobile platform
 */
export function useIsMobile(): boolean {
  const { platform } = usePlatform()

  return useMemo(() => {
    if (!platform) return false
    return platform.platform === 'ios' || platform.platform === 'android'
  }, [platform])
}

/**
 * Hook to check if running on desktop
 * @returns Whether running on desktop platform
 */
export function useIsDesktop(): boolean {
  const { platform } = usePlatform()

  return useMemo(() => {
    if (!platform) return false
    return platform.platform === 'macos' || platform.platform === 'windows' || platform.platform === 'linux'
  }, [platform])
}

// Re-export everything
export * from './hooks/useWindow.js'
export * from './hooks/useTray.js'
export * from './hooks/useNotification.js'
export * from './hooks/useFileSystem.js'
export * from './hooks/useDatabase.js'
export * from './hooks/useHttp.js'
export * from './hooks/useNative.js'
