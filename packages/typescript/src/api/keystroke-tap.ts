/**
 * Craft Global Keystroke Tap API (macOS direct-download builds)
 *
 * Opt-in, passive CoreGraphics `CGEventTap` bridge for low-latency inline
 * snippet expansion. Unavailable in App Sandbox builds and on non-macOS hosts.
 * Never logs or persists keystrokes, and redacts payloads whenever macOS
 * Secure Event Input is active.
 *
 * @module craft-native/api/keystroke-tap
 */

export interface KeystrokeModifiers {
  cmd?: boolean
  ctrl?: boolean
  alt?: boolean
  shift?: boolean
}

export interface NativeKeystrokeEvent {
  key: string
  keyCode?: number
  modifiers?: KeystrokeModifiers
  synthetic?: boolean
  secureInput?: boolean
  timestamp?: number
}

export interface KeystrokeTapStartResult {
  ok: boolean
  active?: boolean
  reason?: string
}

export interface KeystrokeTapStatus {
  active: boolean
  available?: boolean
  sandboxed?: boolean
  accessibilityGranted?: boolean
  inputMonitoringGranted?: boolean
  secureInput?: boolean
}

interface NativeKeystrokeTapBridge {
  start?: () => Promise<KeystrokeTapStartResult>
  stop?: () => Promise<void>
  status?: () => Promise<KeystrokeTapStatus>
  onKeystroke?: (cb: (event: NativeKeystrokeEvent) => void) => () => void
}

const UNAVAILABLE_REASON = 'Global keystroke tap is unavailable outside Craft macOS direct-download builds.'

function getNativeKeystrokeTap(): NativeKeystrokeTapBridge | null {
  if (typeof window !== 'undefined' && (window as unknown as { craft?: { keystrokeTap?: NativeKeystrokeTapBridge } }).craft?.keystrokeTap) {
    return (window as unknown as { craft: { keystrokeTap: NativeKeystrokeTapBridge } }).craft.keystrokeTap
  }
  return null
}

/**
 * Start the passive macOS `CGEventTap` listener.
 * Returns `{ ok: false, active: false, reason }` when sandboxed, missing
 * permissions, or running outside a Craft macOS direct-download host.
 */
export async function start(): Promise<KeystrokeTapStartResult> {
  const native = getNativeKeystrokeTap()
  if (native?.start) {
    return native.start()
  }
  return {
    ok: false,
    active: false,
    reason: UNAVAILABLE_REASON,
  }
}

/**
 * Stop the passive `CGEventTap` listener and release its CoreFoundation resources.
 * Safe to call repeatedly or when inactive.
 */
export async function stop(): Promise<void> {
  const native = getNativeKeystrokeTap()
  if (native?.stop) {
    await native.stop()
  }
}

/**
 * Query tap state, sandbox status, permission preflights, and Secure Event Input
 * status without starting or installing an event tap.
 */
export async function status(): Promise<KeystrokeTapStatus> {
  const native = getNativeKeystrokeTap()
  if (native?.status) {
    return native.status()
  }
  return {
    active: false,
    available: false,
    sandboxed: false,
    accessibilityGranted: false,
    inputMonitoringGranted: false,
    secureInput: false,
  }
}

/**
 * Subscribe to `craft:keystroke` events emitted by the native keystroke tap.
 * Returns an unsubscribe function.
 */
export function onKeystroke(callback: (event: NativeKeystrokeEvent) => void): () => void {
  const native = getNativeKeystrokeTap()
  if (native?.onKeystroke) {
    return native.onKeystroke(callback)
  }
  if (typeof window === 'undefined') {
    return () => {}
  }
  const handler = (event: Event): void => {
    const detail = (event as CustomEvent<NativeKeystrokeEvent>).detail
    if (detail) {
      callback(detail)
    }
  }
  window.addEventListener('craft:keystroke', handler)
  return () => window.removeEventListener('craft:keystroke', handler)
}

export interface KeystrokeTapAPI {
  start: typeof start
  stop: typeof stop
  status: typeof status
  onKeystroke: typeof onKeystroke
}

export const keystrokeTap: KeystrokeTapAPI = {
  start,
  stop,
  status,
  onKeystroke,
}

export default keystrokeTap
