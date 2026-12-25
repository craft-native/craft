import { onMounted, onUnmounted, ref, type Ref } from 'vue'
import { windowManager } from 'craft-native/window-api'
import { useCraft } from '../index.js'

export interface UseWindowReturn {
  isFullscreen: Ref<boolean>
  isMaximized: Ref<boolean>
  isMinimized: Ref<boolean>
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

export function useWindow(): UseWindowReturn {
  const { craft, isReady } = useCraft()
  const isFullscreen = ref(false)
  const isMaximized = ref(false)
  const isMinimized = ref(false)

  const onEnterFullscreen = () => {
    isFullscreen.value = true
  }
  const onLeaveFullscreen = () => {
    isFullscreen.value = false
  }
  const onMinimize = () => {
    isMinimized.value = true
  }
  const onMaximize = () => {
    isMaximized.value = true
    isMinimized.value = false
  }
  const onUnmaximize = () => {
    isMaximized.value = false
  }
  const onRestore = () => {
    isMinimized.value = false
    isMaximized.value = false
  }

  onMounted(() => {
    if (typeof window === 'undefined') return
    window.addEventListener('craft:window:enter-fullscreen', onEnterFullscreen)
    window.addEventListener('craft:window:leave-fullscreen', onLeaveFullscreen)
    window.addEventListener('craft:window:minimize', onMinimize)
    window.addEventListener('craft:window:maximize', onMaximize)
    window.addEventListener('craft:window:unmaximize', onUnmaximize)
    window.addEventListener('craft:window:restore', onRestore)
  })

  onUnmounted(() => {
    if (typeof window === 'undefined') return
    window.removeEventListener('craft:window:enter-fullscreen', onEnterFullscreen)
    window.removeEventListener('craft:window:leave-fullscreen', onLeaveFullscreen)
    window.removeEventListener('craft:window:minimize', onMinimize)
    window.removeEventListener('craft:window:maximize', onMaximize)
    window.removeEventListener('craft:window:unmaximize', onUnmaximize)
    window.removeEventListener('craft:window:restore', onRestore)
  })

  const setTitle = async (title: string) => {
    if (!isReady.value || !craft.value) return
    await windowManager.setTitle(title)
  }

  const setSize = async (width: number, height: number) => {
    if (!isReady.value || !craft.value) return
    await windowManager.setSize(width, height)
  }

  const setPosition = async (x: number, y: number) => {
    if (!isReady.value || !craft.value) return
    await windowManager.setPosition(x, y)
  }

  const maximize = async () => {
    if (!isReady.value || !craft.value) return
    await windowManager.maximize()
    isMaximized.value = true
    isMinimized.value = false
  }

  const minimize = async () => {
    if (!isReady.value || !craft.value) return
    await windowManager.minimize()
    isMinimized.value = true
  }

  const restore = async () => {
    if (!isReady.value || !craft.value) return
    await windowManager.current.restore()
    isMaximized.value = false
    isMinimized.value = false
  }

  const toggleFullscreen = async () => {
    if (!isReady.value || !craft.value) return
    await windowManager.toggleFullscreen()
    isFullscreen.value = !isFullscreen.value
  }

  const close = async () => {
    if (!isReady.value || !craft.value) return
    await windowManager.close()
  }

  const center = async () => {
    if (!isReady.value || !craft.value) return
    await windowManager.center()
  }

  const setAlwaysOnTop = async (alwaysOnTop: boolean) => {
    if (!isReady.value || !craft.value) return
    await windowManager.setAlwaysOnTop(alwaysOnTop)
  }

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
