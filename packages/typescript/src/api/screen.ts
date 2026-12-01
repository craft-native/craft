/**
 * Craft Screen, Screen Capture & Screen Sharing API
 *
 * Inspect connected displays, capture screenshots of the screen/windows/webview,
 * and detect whether the user's screen is currently being shared or recorded.
 *
 * @module craft-native/api/screen
 */

import { getBridge } from '../bridge/core.js'
import type { DisplayInfo } from './app.js'

/**
 * Metadata for an OS window returned by {@link listCaptureWindows}.
 */
export interface CaptureWindowInfo {
  id: number
  title?: string
  ownerName?: string
  ownerPID?: number
  bounds?: { x: number; y: number; width: number; height: number }
  isOnScreen?: boolean
}

/**
 * Rectangle for {@link captureWebView}.
 */
export interface CaptureRect {
  x: number
  y: number
  width: number
  height: number
}

/**
 * Point for {@link pickEmbeddedElement}.
 */
export interface CapturePoint {
  x: number
  y: number
}

/**
 * Screen-sharing / recording state returned by {@link getScreenSharingState}.
 */
export interface ScreenSharingState {
  isSharing: boolean
  isRecording?: boolean
  sources?: string[]
  [key: string]: unknown
}

function getCraft(): Record<string, any> | null {
  if (typeof window !== 'undefined' && (window as any).craft) {
    return (window as any).craft as Record<string, any>
  }
  return null
}

// ============================================================================
// Displays
// ============================================================================

/**
 * Return information about all connected displays.
 */
export async function getDisplays(): Promise<DisplayInfo[]> {
  const native = getCraft()?.screen
  if (native?.getDisplays) {
    const list = await native.getDisplays()
    return Array.isArray(list) ? list : []
  }
  const res = await getBridge().request<undefined, { displays?: DisplayInfo[] } | DisplayInfo[]>('screen.getDisplays')
  return Array.isArray(res) ? res : (Array.isArray(res?.displays) ? res.displays : [])
}

/**
 * Return information about the primary display.
 */
export async function getPrimaryDisplay(): Promise<DisplayInfo | null> {
  const native = getCraft()?.screen
  if (native?.getPrimary) {
    return (await native.getPrimary()) ?? null
  }
  return (await getBridge().request<undefined, DisplayInfo | null>('screen.getPrimary')) ?? null
}

/**
 * Subscribe to display configuration changes (monitor connected/disconnected/resized).
 */
export function onScreenChange(callback: (detail: Record<string, unknown>) => void): () => void {
  const native = getCraft()?.screen
  if (native?.onChange) {
    return native.onChange(callback)
  }
  if (typeof window === 'undefined') {
    return () => {}
  }
  const handler = (event: Event): void => {
    callback(((event as CustomEvent).detail ?? {}) as Record<string, unknown>)
  }
  window.addEventListener('craft:screen:change', handler)
  return () => window.removeEventListener('craft:screen:change', handler)
}

export interface ScreenAPI {
  getDisplays: typeof getDisplays
  getPrimary: typeof getPrimaryDisplay
  onChange: typeof onScreenChange
}

export const screen: ScreenAPI = {
  getDisplays,
  getPrimary: getPrimaryDisplay,
  onChange: onScreenChange,
}

// ============================================================================
// Screen Capture
// ============================================================================

/**
 * Capture the main screen as a base64 PNG/data URL string (or null if unavailable).
 */
export async function captureScreen(): Promise<string | null> {
  const native = getCraft()?.screenCapture
  if (native?.captureScreen) {
    const img = await native.captureScreen()
    return typeof img === 'string' ? img : null
  }
  const res = await getBridge().request<undefined, { image?: string } | string | null>('screenCapture.captureScreen')
  if (typeof res === 'string') return res
  return typeof res?.image === 'string' ? res.image : null
}

/**
 * Capture a specific OS window by its window ID.
 */
export async function captureWindow(windowId: number): Promise<string | null> {
  const native = getCraft()?.screenCapture
  if (native?.captureWindow) {
    const img = await native.captureWindow(windowId)
    return typeof img === 'string' ? img : null
  }
  const res = await getBridge().request<{ id: number }, { image?: string } | string | null>('screenCapture.captureWindow', { id: windowId })
  if (typeof res === 'string') return res
  return typeof res?.image === 'string' ? res.image : null
}

/**
 * List capturable OS windows visible on the desktop.
 */
export async function listCaptureWindows(): Promise<CaptureWindowInfo[]> {
  const native = getCraft()?.screenCapture
  if (native?.listWindows) {
    const list = await native.listWindows()
    return Array.isArray(list) ? list : []
  }
  const res = await getBridge().request<undefined, { windows?: CaptureWindowInfo[] } | CaptureWindowInfo[]>('screenCapture.listWindows')
  return Array.isArray(res) ? res : (Array.isArray(res?.windows) ? res.windows : [])
}

/**
 * Capture a region of the current WKWebView (when supported by host).
 */
export async function captureWebView(rect?: CaptureRect): Promise<unknown> {
  const native = getCraft()?.screenCapture
  if (native?.captureWebView) {
    return native.captureWebView(rect)
  }
  return null
}

/**
 * Hit-test an embedded native element at `(x, y)` (when supported by host).
 */
export async function pickEmbeddedElement(point: CapturePoint): Promise<unknown> {
  const native = getCraft()?.screenCapture
  if (native?.pickEmbeddedElement) {
    return native.pickEmbeddedElement(point)
  }
  return null
}

export interface ScreenCaptureAPI {
  captureScreen: typeof captureScreen
  captureWindow: typeof captureWindow
  listWindows: typeof listCaptureWindows
  captureWebView: typeof captureWebView
  pickEmbeddedElement: typeof pickEmbeddedElement
}

export const screenCapture: ScreenCaptureAPI = {
  captureScreen,
  captureWindow,
  listWindows: listCaptureWindows,
  captureWebView,
  pickEmbeddedElement,
}

// ============================================================================
// Screen Sharing / Recording Detection
// ============================================================================

/**
 * Query whether the screen is currently being shared or recorded.
 */
export async function getScreenSharingState(): Promise<ScreenSharingState> {
  const native = getCraft()?.screenSharing
  if (native?.getState) {
    const res = await native.getState()
    return { isSharing: Boolean(res?.isSharing), ...(res ?? {}) }
  }
  const res = await getBridge().request<undefined, Partial<ScreenSharingState>>('screenSharing.getState')
  return { isSharing: Boolean(res?.isSharing), ...(res ?? {}) }
}

/**
 * Start polling/watching screen-sharing state changes on the native side.
 */
export async function watchScreenSharing(intervalMs: number = 2000): Promise<void> {
  const native = getCraft()?.screenSharing
  if (native?.watch) {
    await native.watch(intervalMs)
    return
  }
  await getBridge().request('screenSharing.watch', { intervalMs })
}

/**
 * Stop watching screen-sharing state changes.
 */
export async function unwatchScreenSharing(): Promise<void> {
  const native = getCraft()?.screenSharing
  if (native?.unwatch) {
    await native.unwatch()
    return
  }
  await getBridge().request('screenSharing.unwatch')
}

/**
 * Subscribe to screen-sharing state change events.
 */
export function onScreenSharingChange(callback: (state: ScreenSharingState) => void): () => void {
  const native = getCraft()?.screenSharing
  if (native?.onChange) {
    return native.onChange(callback)
  }
  if (typeof window === 'undefined') {
    return () => {}
  }
  const handler = (event: Event): void => {
    const detail = ((event as CustomEvent).detail ?? {}) as Partial<ScreenSharingState>
    callback({ isSharing: Boolean(detail.isSharing), ...detail })
  }
  window.addEventListener('craft:screenSharing:change', handler)
  return () => window.removeEventListener('craft:screenSharing:change', handler)
}

export interface ScreenSharingAPI {
  getState: typeof getScreenSharingState
  watch: typeof watchScreenSharing
  unwatch: typeof unwatchScreenSharing
  onChange: typeof onScreenSharingChange
}

export const screenSharing: ScreenSharingAPI = {
  getState: getScreenSharingState,
  watch: watchScreenSharing,
  unwatch: unwatchScreenSharing,
  onChange: onScreenSharingChange,
}

export default screen
