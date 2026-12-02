import { useCallback, useState } from 'react'
import { tray, type MenuItem } from 'craft-native/client'
import { useCraft } from '../index.js'

export interface TrayMenuItem {
  label: string
  id: string
  enabled?: boolean
  checked?: boolean
  type?: 'normal' | 'separator' | 'checkbox'
  submenu?: TrayMenuItem[]
}

/**
 * Hook to manage system tray icon
 */
export function useTray() {
  const { craft, isReady } = useCraft()
  const [isVisible, setIsVisible] = useState(false)

  const create = useCallback(
    async (icon?: string, tooltip?: string) => {
      if (!isReady || !craft) return
      await tray.main.show()
      if (icon !== undefined) {
        await tray.setIcon(icon)
      }
      if (tooltip !== undefined) {
        await tray.setTooltip(tooltip)
      }
      setIsVisible(true)
    },
    [craft, isReady],
  )

  const destroy = useCallback(async () => {
    if (!isReady || !craft) return
    await tray.destroy('main')
    setIsVisible(false)
  }, [craft, isReady])

  const setIcon = useCallback(
    async (icon: string) => {
      if (!isReady || !craft) return
      await tray.setIcon(icon)
    },
    [craft, isReady],
  )

  const setTooltip = useCallback(
    async (tooltip: string) => {
      if (!isReady || !craft) return
      await tray.setTooltip(tooltip)
    },
    [craft, isReady],
  )

  const setMenu = useCallback(
    async (menu: TrayMenuItem[]) => {
      if (!isReady || !craft) return
      await tray.setMenu(menu as MenuItem[])
    },
    [craft, isReady],
  )

  const setTitle = useCallback(
    async (title: string) => {
      if (!isReady || !craft) return
      await tray.setTitle(title)
    },
    [craft, isReady],
  )

  return {
    isVisible,
    create,
    destroy,
    setIcon,
    setTooltip,
    setMenu,
    setTitle,
  }
}
