/**
 * Craft Native Application & Dock Menu API
 *
 * Configure the native OS top-level menu bar and macOS Dock context menu,
 * update items dynamically, and subscribe to item click events.
 *
 * @module craft-native/api/menu
 */

import { getBridge } from '../bridge/core.js'

/**
 * A single item in an application or dock menu.
 */
export interface AppMenuItem {
  /** Unique identifier delivered back in `onAction` events */
  id?: string
  /** Visible item label */
  label?: string
  /** Item role or visual type */
  type?: 'normal' | 'separator' | 'checkbox' | 'radio' | 'submenu'
  /** Standard OS role (e.g. `'copy'`, `'paste'`, `'quit'`, `'about'`) */
  role?: string
  /** Keyboard shortcut accelerator (e.g. `'CmdOrCtrl+S'`) */
  shortcut?: string
  /** Optional SF Symbol or icon name */
  icon?: string
  /** Insertion index when calling {@link addItem} (`-1` appends) */
  index?: number
  /** Whether the item is enabled */
  enabled?: boolean
  /** Whether a checkbox/radio item is checked */
  checked?: boolean
  /** Child submenu items */
  submenu?: AppMenuItem[]
}

/**
 * Top-level menu group (e.g. File, Edit, View).
 */
export interface AppMenu {
  id?: string
  label: string
  items: AppMenuItem[]
}

/**
 * Payload accepted by {@link setAppMenu}.
 */
export interface AppMenuOptions {
  menus: AppMenu[]
}

/**
 * Payload accepted by {@link setDockMenu}.
 */
export interface DockMenuOptions {
  items: AppMenuItem[]
}

/**
 * Event payload delivered when a menu item is clicked.
 */
export interface MenuActionEvent {
  itemId?: string
  action?: string
  id?: string
}

interface NativeMenuBridge {
  set?: (options: AppMenuOptions) => Promise<void>
  setDock?: (options: DockMenuOptions) => Promise<void>
  addItem?: (menuId: string, item: AppMenuItem) => Promise<void>
  removeItem?: (itemId: string) => Promise<void>
  enableItem?: (itemId: string) => Promise<void>
  disableItem?: (itemId: string) => Promise<void>
  checkItem?: (itemId: string) => Promise<void>
  uncheckItem?: (itemId: string) => Promise<void>
  setItemLabel?: (itemId: string, label: string) => Promise<void>
  clearDock?: () => Promise<void>
  onAction?: (cb: (event: MenuActionEvent) => void) => () => void
}

function getNativeMenu(): NativeMenuBridge | null {
  if (typeof window !== 'undefined' && (window as any).craft?.menu) {
    return (window as any).craft.menu as NativeMenuBridge
  }
  return null
}

/**
 * Replace the native application menu bar.
 */
export async function setAppMenu(options: AppMenuOptions): Promise<void> {
  const native = getNativeMenu()
  if (native?.set) {
    await native.set(options)
    return
  }
  await getBridge().request('menu.setAppMenu', options)
}

/**
 * Set the macOS Dock right-click menu.
 */
export async function setDockMenu(options: DockMenuOptions): Promise<void> {
  const native = getNativeMenu()
  if (native?.setDock) {
    await native.setDock(options)
    return
  }
  await getBridge().request('menu.setDockMenu', options)
}

/**
 * Insert or append an item to an existing menu by its `menuId`.
 */
export async function addMenuItem(menuId: string, item: AppMenuItem): Promise<void> {
  const native = getNativeMenu()
  if (native?.addItem) {
    await native.addItem(menuId, item)
    return
  }
  await getBridge().request('menu.addMenuItem', {
    menuId,
    itemId: item.id ?? '',
    label: item.label ?? '',
    index: typeof item.index === 'number' ? item.index : -1,
    ...(item.shortcut ? { shortcut: item.shortcut } : {}),
    ...(item.icon ? { icon: item.icon } : {}),
  })
}

/**
 * Remove a menu item by its `itemId`.
 */
export async function removeMenuItem(itemId: string): Promise<void> {
  const native = getNativeMenu()
  if (native?.removeItem) {
    await native.removeItem(itemId)
    return
  }
  await getBridge().request('menu.removeMenuItem', { itemId })
}

/**
 * Enable a menu item by its `itemId`.
 */
export async function enableMenuItem(itemId: string): Promise<void> {
  const native = getNativeMenu()
  if (native?.enableItem) {
    await native.enableItem(itemId)
    return
  }
  await getBridge().request('menu.enableMenuItem', { itemId })
}

/**
 * Disable a menu item by its `itemId`.
 */
export async function disableMenuItem(itemId: string): Promise<void> {
  const native = getNativeMenu()
  if (native?.disableItem) {
    await native.disableItem(itemId)
    return
  }
  await getBridge().request('menu.disableMenuItem', { itemId })
}

/**
 * Mark a checkbox/radio menu item as checked.
 */
export async function checkMenuItem(itemId: string): Promise<void> {
  const native = getNativeMenu()
  if (native?.checkItem) {
    await native.checkItem(itemId)
    return
  }
  await getBridge().request('menu.checkMenuItem', { itemId })
}

/**
 * Mark a checkbox/radio menu item as unchecked.
 */
export async function uncheckMenuItem(itemId: string): Promise<void> {
  const native = getNativeMenu()
  if (native?.uncheckItem) {
    await native.uncheckItem(itemId)
    return
  }
  await getBridge().request('menu.uncheckMenuItem', { itemId })
}

/**
 * Update the label of an existing menu item.
 */
export async function setMenuItemLabel(itemId: string, label: string): Promise<void> {
  const native = getNativeMenu()
  if (native?.setItemLabel) {
    await native.setItemLabel(itemId, label)
    return
  }
  await getBridge().request('menu.setMenuItemLabel', { itemId, label })
}

/**
 * Remove all custom items from the macOS Dock menu.
 */
export async function clearDockMenu(): Promise<void> {
  const native = getNativeMenu()
  if (native?.clearDock) {
    await native.clearDock()
    return
  }
  await getBridge().request('menu.clearDockMenu')
}

/**
 * Subscribe to native menu item click events.
 * Returns an unsubscribe function.
 */
export function onMenuAction(callback: (event: MenuActionEvent) => void): () => void {
  const native = getNativeMenu()
  if (native?.onAction) {
    return native.onAction(callback)
  }
  if (typeof window === 'undefined') {
    return () => {}
  }
  const handler = (event: Event): void => {
    const detail = (event as CustomEvent<MenuActionEvent>).detail ?? {}
    callback(detail)
  }
  window.addEventListener('craft:menu:action', handler)
  return () => window.removeEventListener('craft:menu:action', handler)
}

export interface MenuAPI {
  set: typeof setAppMenu
  setDock: typeof setDockMenu
  addItem: typeof addMenuItem
  removeItem: typeof removeMenuItem
  enableItem: typeof enableMenuItem
  disableItem: typeof disableMenuItem
  checkItem: typeof checkMenuItem
  uncheckItem: typeof uncheckMenuItem
  setItemLabel: typeof setMenuItemLabel
  clearDock: typeof clearDockMenu
  onAction: typeof onMenuAction
}

export const menu: MenuAPI = {
  set: setAppMenu,
  setDock: setDockMenu,
  addItem: addMenuItem,
  removeItem: removeMenuItem,
  enableItem: enableMenuItem,
  disableItem: disableMenuItem,
  checkItem: checkMenuItem,
  uncheckItem: uncheckMenuItem,
  setItemLabel: setMenuItemLabel,
  clearDock: clearDockMenu,
  onAction: onMenuAction,
}

export default menu
