/**
 * Craft Dialog API
 * Native file pickers and alert dialogs
 * @module @craft-native/api/dialog
 */

import { getBridge } from '../bridge/core.js'
import { isWebKitHost, webkitRequest } from '../bridge/webkit-pending.js'

/**
 * Default timeout for *file-system* dialog round-trips (open/save).
 * Dialogs are user-facing and may stay open for minutes, so the cap is
 * high but still bounded — a forgotten dialog shouldn't pin the
 * pending-queue closure forever.
 */
const FILE_DIALOG_TIMEOUT_MS = 5 * 60 * 1000

/**
 * Alert/confirm/prompt dialogs have no upper bound — they sit modal until
 * the user clicks. Use a large but finite cap (1 hour) so a forgotten
 * background dialog still gets garbage-collected eventually.
 */
const MODAL_DIALOG_TIMEOUT_MS = 60 * 60 * 1000

// ============================================================================
// Types
// ============================================================================

/**
 * File filter for open/save dialogs
 */
export interface FileFilter {
  /** Filter display name (e.g., "Images") */
  name: string
  /** File extensions without dots (e.g., ["png", "jpg", "gif"]) */
  extensions: string[]
}

/**
 * Options for open file dialog
 */
export interface OpenDialogOptions {
  /** Dialog title */
  title?: string
  /** Default path to open */
  defaultPath?: string
  /** File filters */
  filters?: FileFilter[]
  /** Allow selecting multiple files */
  multiple?: boolean
  /** Allow selecting directories */
  directory?: boolean
  /** Show hidden files */
  showHiddenFiles?: boolean
}

/**
 * Options for save file dialog
 */
export interface SaveDialogOptions {
  /** Dialog title */
  title?: string
  /** Default path to save */
  defaultPath?: string
  /** Default file name */
  defaultName?: string
  /** File filters */
  filters?: FileFilter[]
  /** Show hidden files */
  showHiddenFiles?: boolean
}

/**
 * Alert dialog style
 */
export type AlertStyle = 'info' | 'warning' | 'critical'

/**
 * Options for alert dialog
 */
export interface AlertOptions {
  /** Dialog title (main message) */
  title: string
  /** Dialog message (secondary text) */
  message?: string
  /** Alert style */
  style?: AlertStyle
  /** Custom button labels */
  buttons?: string[]
}

/**
 * Options for confirm dialog
 */
export interface ConfirmOptions {
  /** Dialog title (main message) */
  title: string
  /** Dialog message (secondary text) */
  message?: string
  /** OK button label */
  okLabel?: string
  /** Cancel button label */
  cancelLabel?: string
}

/**
 * Result from open dialog
 */
export interface OpenDialogResult {
  /** Whether a file was selected (not cancelled) */
  canceled: boolean
  /** Selected file paths */
  filePaths: string[]
}

/**
 * Result from save dialog
 */
export interface SaveDialogResult {
  /** Whether save was cancelled */
  canceled: boolean
  /** Selected file path */
  filePath?: string
}

// ============================================================================
// Dialog Functions
// ============================================================================

/**
 * Show open file dialog
 * @param options Dialog options
 * @returns Selected file path(s)
 */
export async function openFile(options: OpenDialogOptions = {}): Promise<OpenDialogResult> {
  const action = options.multiple ? 'openFiles' : 'openFile'

  if (isWebKitHost()) {
    const payload = await webkitRequest<{ canceled?: boolean; filePaths?: string[] } | undefined>(
      action,
      { type: 'dialog', action, data: options },
      { timeoutMs: FILE_DIALOG_TIMEOUT_MS },
    )
    const canceled = !!(payload && payload.canceled === true)
    const filePaths = Array.isArray(payload?.filePaths) ? (payload!.filePaths as string[]) : []
    return { canceled, filePaths }
  }

  const bridge = getBridge()
  return bridge.request(`dialog.${action}`, options)
}

/**
 * Show open folder dialog
 * @param options Dialog options
 * @returns Selected folder path
 */
export async function openFolder(options: Omit<OpenDialogOptions, 'multiple' | 'directory'> = {}): Promise<OpenDialogResult> {
  if (isWebKitHost()) {
    const payload = await webkitRequest<{ canceled?: boolean; filePaths?: string[] } | undefined>(
      'openFolder',
      { type: 'dialog', action: 'openFolder', data: options },
      { timeoutMs: FILE_DIALOG_TIMEOUT_MS },
    )
    const canceled = !!(payload && payload.canceled === true)
    const filePaths = Array.isArray(payload?.filePaths) ? (payload!.filePaths as string[]) : []
    return { canceled, filePaths }
  }

  const bridge = getBridge()
  return bridge.request('dialog.openFolder', options)
}

/**
 * Show save file dialog
 * @param options Dialog options
 * @returns Selected save path
 */
export async function saveFile(options: SaveDialogOptions = {}): Promise<SaveDialogResult> {
  if (isWebKitHost()) {
    const payload = await webkitRequest<{ canceled?: boolean; filePath?: string } | undefined>(
      'saveFile',
      { type: 'dialog', action: 'saveFile', data: options },
      { timeoutMs: FILE_DIALOG_TIMEOUT_MS },
    )
    const canceled = !!(payload && payload.canceled === true)
    const filePath = typeof payload?.filePath === 'string' ? payload.filePath : undefined
    return { canceled, filePath }
  }

  const bridge = getBridge()
  return bridge.request('dialog.saveFile', options)
}

/**
 * Show alert dialog
 * @param options Alert options or just a message string
 * @returns Button index that was clicked
 */
export async function showAlert(options: AlertOptions | string): Promise<number> {
  const opts = typeof options === 'string' ? { title: options } : options

  if (isWebKitHost()) {
    const payload = await webkitRequest<{ buttonIndex?: number } | undefined>(
      'showAlert',
      { type: 'dialog', action: 'showAlert', data: opts },
      { timeoutMs: MODAL_DIALOG_TIMEOUT_MS },
    )
    if (payload && typeof payload.buttonIndex === 'number') {
      return payload.buttonIndex
    }
    return 0
  }

  const bridge = getBridge()
  return bridge.request('dialog.showAlert', opts)
}

/**
 * Show confirm dialog with OK/Cancel buttons
 * @param options Confirm options or just a message string
 * @returns true if OK was clicked, false if cancelled
 */
export async function showConfirm(options: ConfirmOptions | string): Promise<boolean> {
  const opts = typeof options === 'string' ? { title: options } : options

  if (isWebKitHost()) {
    const payload = await webkitRequest<{ ok?: boolean } | undefined>(
      'showConfirm',
      { type: 'dialog', action: 'showConfirm', data: opts },
      { timeoutMs: MODAL_DIALOG_TIMEOUT_MS },
    )
    return !!(payload && payload.ok === true)
  }

  const bridge = getBridge()
  return bridge.request('dialog.showConfirm', opts)
}

/**
 * Show prompt dialog with text input
 * @param title Dialog title
 * @param defaultValue Default input value
 * @returns User input or null if cancelled
 */
export async function showPrompt(title: string, defaultValue?: string): Promise<string | null> {
  if (isWebKitHost()) {
    const payload = await webkitRequest<{ value?: string } | undefined>(
      'showPrompt',
      { type: 'dialog', action: 'showPrompt', data: { title, defaultValue } },
      { timeoutMs: MODAL_DIALOG_TIMEOUT_MS },
    )
    if (payload && typeof payload.value === 'string') return payload.value
    return null
  }

  const bridge = getBridge()
  return bridge.request('dialog.showPrompt', { title, defaultValue })
}

/**
 * Options for requesting persistent security-scoped folder access (macOS sandbox).
 */
export interface FolderAccessOptions {
  /** Dialog title */
  title?: string
  /** Explanatory prompt shown in the panel */
  message?: string
  /** Initial directory to open */
  defaultPath?: string
}

/**
 * Result from {@link requestFolderAccess}.
 */
export interface FolderAccessResult {
  /** Whether the user cancelled the folder picker */
  canceled: boolean
  /** Newly granted folder path (present when not canceled) */
  path?: string
  /** All currently granted folder paths */
  paths: string[]
  /** Updated managed-backend session URL, if a managed backend restarted */
  backendUrl?: string
}

/**
 * Result from {@link revokeFolderAccess}.
 */
export interface RevokeFolderAccessResult {
  /** Whether the path was previously granted and removed */
  revoked: boolean
  /** Remaining granted folder paths */
  paths: string[]
  /** Updated managed-backend session URL, if a managed backend restarted */
  backendUrl?: string
}

/**
 * Result from {@link showColorPicker}.
 */
export interface ColorPickerResult {
  /** Whether the user cancelled the picker */
  canceled: boolean
  /** Selected color as `#rrggbb` when not canceled */
  color?: string
}

/**
 * Request lasting security-scoped access to a folder chosen by the user.
 * Keeps a bookmark across launches on macOS sandboxed apps.
 */
export async function requestFolderAccess(options: FolderAccessOptions = {}): Promise<FolderAccessResult> {
  const native = typeof window !== 'undefined' ? (window as any).craft?.dialog : null
  if (native?.requestFolderAccess) {
    const payload = await native.requestFolderAccess(options)
    return {
      canceled: Boolean(payload?.canceled),
      path: typeof payload?.path === 'string' ? payload.path : undefined,
      paths: Array.isArray(payload?.paths) ? payload.paths : [],
      ...(typeof payload?.backendUrl === 'string' ? { backendUrl: payload.backendUrl } : {}),
    }
  }

  if (isWebKitHost()) {
    const payload = await webkitRequest<Partial<FolderAccessResult> | undefined>(
      'requestFolderAccess',
      { type: 'dialog', action: 'requestFolderAccess', data: options },
      { timeoutMs: FILE_DIALOG_TIMEOUT_MS },
    )
    return {
      canceled: Boolean(payload?.canceled),
      path: typeof payload?.path === 'string' ? payload.path : undefined,
      paths: Array.isArray(payload?.paths) ? payload.paths : [],
      ...(typeof payload?.backendUrl === 'string' ? { backendUrl: payload.backendUrl } : {}),
    }
  }

  const bridge = getBridge()
  return bridge.request('dialog.requestFolderAccess', options)
}

/**
 * List folders this app currently holds persistent security-scoped access to.
 */
export async function grantedFolders(): Promise<string[]> {
  const native = typeof window !== 'undefined' ? (window as any).craft?.dialog : null
  if (native?.grantedFolders) {
    const payload = await native.grantedFolders()
    if (Array.isArray(payload)) return payload
    return Array.isArray(payload?.paths) ? payload.paths : []
  }

  if (isWebKitHost()) {
    const payload = await webkitRequest<{ paths?: string[] } | undefined>(
      'grantedFolders',
      { type: 'dialog', action: 'grantedFolders' },
    )
    return Array.isArray(payload?.paths) ? payload.paths : []
  }

  const bridge = getBridge()
  const res = await bridge.request<undefined, { paths?: string[] } | string[]>('dialog.grantedFolders')
  return Array.isArray(res) ? res : (Array.isArray(res?.paths) ? res.paths : [])
}

/**
 * Revoke persistent access to a previously granted folder.
 */
export async function revokeFolderAccess(path: string): Promise<RevokeFolderAccessResult> {
  const native = typeof window !== 'undefined' ? (window as any).craft?.dialog : null
  if (native?.revokeFolderAccess) {
    const payload = await native.revokeFolderAccess(path)
    return {
      revoked: Boolean(payload?.revoked),
      paths: Array.isArray(payload?.paths) ? payload.paths : [],
      ...(typeof payload?.backendUrl === 'string' ? { backendUrl: payload.backendUrl } : {}),
    }
  }

  if (isWebKitHost()) {
    const payload = await webkitRequest<Partial<RevokeFolderAccessResult> | undefined>(
      'revokeFolderAccess',
      { type: 'dialog', action: 'revokeFolderAccess', data: { path } },
    )
    return {
      revoked: Boolean(payload?.revoked),
      paths: Array.isArray(payload?.paths) ? payload.paths : [],
      ...(typeof payload?.backendUrl === 'string' ? { backendUrl: payload.backendUrl } : {}),
    }
  }

  const bridge = getBridge()
  return bridge.request('dialog.revokeFolderAccess', { path })
}

/**
 * Show the native system color picker (NSColorPanel on macOS).
 * @param initialColor Optional initial hex color such as `#ff6600`
 */
export async function showColorPicker(initialColor?: string): Promise<ColorPickerResult> {
  const data = initialColor ? { color: initialColor } : {}
  if (isWebKitHost()) {
    const payload = await webkitRequest<{ canceled?: boolean; color?: string } | undefined>(
      'showColorPicker',
      { type: 'dialog', action: 'showColorPicker', data },
      { timeoutMs: MODAL_DIALOG_TIMEOUT_MS },
    )
    return {
      canceled: payload?.canceled !== false && !payload?.color,
      color: typeof payload?.color === 'string' ? payload.color : undefined,
    }
  }

  const bridge = getBridge()
  return bridge.request('dialog.showColorPicker', data)
}

// ============================================================================
// Convenience exports
// ============================================================================

export const dialog: {
  openFile: typeof openFile
  openFolder: typeof openFolder
  saveFile: typeof saveFile
  showAlert: typeof showAlert
  showConfirm: typeof showConfirm
  showPrompt: typeof showPrompt
  requestFolderAccess: typeof requestFolderAccess
  grantedFolders: typeof grantedFolders
  revokeFolderAccess: typeof revokeFolderAccess
  showColorPicker: typeof showColorPicker
} = {
  openFile,
  openFolder,
  saveFile,
  showAlert,
  showConfirm,
  showPrompt,
  requestFolderAccess,
  grantedFolders,
  revokeFolderAccess,
  showColorPicker,
}

export default dialog
