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

/**
 * An item displayed inside a native popup or context menu ({@link popupMenu}).
 */
export interface PopupMenuItem {
  id?: string
  label?: string
  title?: string
  type?: 'standard' | 'separator' | 'submenu'
  separator?: boolean
  icon?: string
  symbol?: string
  shortcut?: string
  enabled?: boolean
  disabled?: boolean
  checked?: boolean
  submenu?: PopupMenuItem[]
}

/**
 * Options for {@link popupMenu} (`craft.menu.popup(...)`).
 */
export interface PopupMenuOptions {
  items: PopupMenuItem[]
  x?: number
  y?: number
  selectedId?: string
  positioning?: 'popup' | 'context'
  minWidth?: number
  targetId?: string
  targetType?: string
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
  popup?: (options: PopupMenuOptions) => Promise<string | null>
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

function normalizePopupMenuItem(
  item: PopupMenuItem,
  positioning: 'popup' | 'context',
  selectedId?: string,
): Record<string, unknown> {
  if (!item || item.type === 'separator' || item.separator) {
    return { id: '', title: '', type: 'separator' }
  }
  const id = item.id ?? ''
  const icon = item.icon ?? item.symbol
  const hasSubmenu = Array.isArray(item.submenu) && item.submenu.length > 0
  return {
    id,
    title: item.title ?? item.label ?? id,
    type: hasSubmenu ? 'submenu' : (item.type ?? 'standard'),
    enabled: item.enabled ?? (item.disabled !== undefined ? !item.disabled : true),
    checked: item.checked ?? (positioning === 'popup' && selectedId != null && id === selectedId),
    ...(icon ? { icon } : {}),
    ...(item.shortcut ? { shortcut: item.shortcut } : {}),
    ...(hasSubmenu ? { submenu: item.submenu!.map(sub => normalizePopupMenuItem(sub, 'context')) } : {}),
  }
}

/**
 * Display a native popup or context menu anchored at viewport coordinates.
 * Resolves with the chosen item ID, or `null` if dismissed.
 */
export async function popupMenu(options: PopupMenuOptions): Promise<string | null> {
  if (!Array.isArray(options.items) || options.items.length === 0) {
    return null
  }
  const native = getNativeMenu()
  if (native?.popup) {
    return native.popup(options)
  }
  const positioning = options.positioning === 'popup' ? 'popup' : 'context'
  const hasX = typeof options.x === 'number' && Number.isFinite(options.x)
  const hasY = typeof options.y === 'number' && Number.isFinite(options.y)
  const result = await getBridge().request<Record<string, unknown>, { id?: string | null }>('nativeUI.showContextMenu', {
    targetId: options.targetId ?? '',
    targetType: options.targetType ?? positioning,
    x: hasX ? options.x : 0,
    y: hasY ? options.y : 0,
    ...(!hasX && !hasY ? { useCursorPosition: true } : {}),
    positioning,
    ...(options.selectedId != null ? { selectedId: options.selectedId } : {}),
    ...(typeof options.minWidth === 'number' && Number.isFinite(options.minWidth) && options.minWidth > 0 ? { minWidth: options.minWidth } : {}),
    items: options.items.map(item => normalizePopupMenuItem(item, positioning, options.selectedId)),
  })
  return result?.id ?? null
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
  popup: typeof popupMenu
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
  popup: popupMenu,
  onAction: onMenuAction,
}

export default menu
