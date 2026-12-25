import { useState, useCallback, useEffect } from 'react'
import { windowManager } from 'craft-native/window-api'
import { useCraft } from '../index.js'

export interface UseWindowReturn {
  isFullscreen: boolean
  isMaximized: boolean
  isMinimized: boolean
  setTitle: (title: string) => Promise<void>
  setSize: (width: number, height: number) => Promise<void>
  setPosition: (x: number, y: number) => Promise<void>
  maximize: () => Promise<void>
  minimize: () => Promise<void>
  restore: () => Promise<void>
  toggleFullscreen: () => Promise<void>
  close: () => Promise<void>
  center: () => Promise<void>
  setAlwaysOnTop: (alwaysOnTop: boolean) => Promise<void>
}

/**
 * Hook to manage application window
 */
export function useWindow(): UseWindowReturn {
  const { craft, isReady } = useCraft()
  const [isFullscreen, setIsFullscreen] = useState(false)
  const [isMaximized, setIsMaximized] = useState(false)
  const [isMinimized, setIsMinimized] = useState(false)

  useEffect(() => {
    if (typeof window === 'undefined') return

    const onEnterFullscreen = () => setIsFullscreen(true)
    const onLeaveFullscreen = () => setIsFullscreen(false)
    const onMinimize = () => setIsMinimized(true)
    const onMaximize = () => {
      setIsMaximized(true)
      setIsMinimized(false)
    }
    const onUnmaximize = () => setIsMaximized(false)
    const onRestore = () => {
      setIsMinimized(false)
      setIsMaximized(false)
    }

    window.addEventListener('craft:window:enter-fullscreen', onEnterFullscreen)
    window.addEventListener('craft:window:leave-fullscreen', onLeaveFullscreen)
    window.addEventListener('craft:window:minimize', onMinimize)
    window.addEventListener('craft:window:maximize', onMaximize)
    window.addEventListener('craft:window:unmaximize', onUnmaximize)
    window.addEventListener('craft:window:restore', onRestore)

    return () => {
      window.removeEventListener('craft:window:enter-fullscreen', onEnterFullscreen)
      window.removeEventListener('craft:window:leave-fullscreen', onLeaveFullscreen)
      window.removeEventListener('craft:window:minimize', onMinimize)
      window.removeEventListener('craft:window:maximize', onMaximize)
      window.removeEventListener('craft:window:unmaximize', onUnmaximize)
      window.removeEventListener('craft:window:restore', onRestore)
    }
  }, [])

  const setTitle = useCallback(
    async (title: string) => {
      if (!isReady || !craft) return
      await windowManager.setTitle(title)
    },
    [craft, isReady],
  )

  const setSize = useCallback(
    async (width: number, height: number) => {
      if (!isReady || !craft) return
      await windowManager.setSize(width, height)
    },
    [craft, isReady],
  )

  const setPosition = useCallback(
    async (x: number, y: number) => {
      if (!isReady || !craft) return
      await windowManager.setPosition(x, y)
    },
    [craft, isReady],
  )

  const maximize = useCallback(async () => {
    if (!isReady || !craft) return
    await windowManager.maximize()
    setIsMaximized(true)
    setIsMinimized(false)
  }, [craft, isReady])

  const minimize = useCallback(async () => {
    if (!isReady || !craft) return
    await windowManager.minimize()
    setIsMinimized(true)
  }, [craft, isReady])

  const restore = useCallback(async () => {
    if (!isReady || !craft) return
    await windowManager.current.restore()
    setIsMaximized(false)
    setIsMinimized(false)
  }, [craft, isReady])

  const toggleFullscreen = useCallback(async () => {
    if (!isReady || !craft) return
    await windowManager.toggleFullscreen()
    setIsFullscreen(prev => !prev)
  }, [craft, isReady])

  const close = useCallback(async () => {
    if (!isReady || !craft) return
    await windowManager.close()
  }, [craft, isReady])

  const center = useCallback(async () => {
    if (!isReady || !craft) return
    await windowManager.center()
  }, [craft, isReady])

  const setAlwaysOnTop = useCallback(
    async (alwaysOnTop: boolean) => {
      if (!isReady || !craft) return
      await windowManager.setAlwaysOnTop(alwaysOnTop)
    },
    [craft, isReady],
  )

  return {
    isFullscreen,
    isMaximized,
    isMinimized,
    setTitle,
    setSize,
    setPosition,
    maximize,
    minimize,
    restore,
    toggleFullscreen,
    close,
    center,
    setAlwaysOnTop,
  }
}
