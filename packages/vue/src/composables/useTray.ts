import { ref } from 'vue'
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

export function useTray() {
  const { craft, isReady } = useCraft()
  const isVisible = ref(false)

  const create = async (icon?: string, tooltip?: string) => {
    if (!isReady.value || !craft.value) return
    await tray.main.show()
    if (icon !== undefined) {
      await tray.setIcon(icon)
    }
    if (tooltip !== undefined) {
      await tray.setTooltip(tooltip)
    }
    isVisible.value = true
  }

  const destroy = async () => {
    if (!isReady.value || !craft.value) return
    await tray.destroy('main')
    isVisible.value = false
  }

  const setIcon = async (icon: string) => {
    if (!isReady.value || !craft.value) return
    await tray.setIcon(icon)
  }

  const setTooltip = async (tooltip: string) => {
    if (!isReady.value || !craft.value) return
    await tray.setTooltip(tooltip)
  }

  const setMenu = async (menu: TrayMenuItem[]) => {
    if (!isReady.value || !craft.value) return
    await tray.setMenu(menu as MenuItem[])
  }

  const setTitle = async (title: string) => {
    if (!isReady.value || !craft.value) return
    await tray.setTitle(title)
  }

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
