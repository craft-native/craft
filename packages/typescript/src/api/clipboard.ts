/**
 * Craft Clipboard API
 * Read and write to the system clipboard
 * @module @craft-native/api/clipboard
 */

import { getCraftGlobal, invokeBridge } from '../bridge/invoke.js'
import { isWebKitHost, nextWebKitId, postWebKit, webkitRequest } from '../bridge/webkit-pending.js'

/** Default timeout for callback-style clipboard reads. */
const CLIPBOARD_READ_TIMEOUT_MS = 5000

// ============================================================================
// Types
// ============================================================================

/**
 * Clipboard content types
 */
export type ClipboardFormat = 'text' | 'html' | 'rtf' | 'image'

/**
 * Clipboard data with multiple formats
 */
export interface ClipboardData {
  /** Plain text content */
  text?: string
  /** HTML content */
  html?: string
  /** RTF content */
  rtf?: string
  /** Image as data URL or base64 */
  image?: string
}

/**
 * Clipboard history snapshot returned by {@link historySnapshot}.
 */
export interface ClipboardHistorySnapshot {
  /** Pasteboard change counter; pass back as `since` to detect new copies */
  changeCount: number
  /** Plain text content when changed and not from a protected source, else null */
  text: string | null
  /** True when the clipboard content came from a password manager or concealed type */
  blocked: boolean
  /** Declared source bundle identifier (`org.nspasteboard.source`), if present */
  sourceBundleId: string
}

function getWebClipboard(): Clipboard | null {
  if (typeof navigator !== 'undefined' && navigator.clipboard) {
    return navigator.clipboard
  }
  return null
}

function getNativeClipboard(): Record<string, any> | null {
  const craft = getCraftGlobal()
  return craft?.clipboard && typeof craft.clipboard === 'object' ? craft.clipboard : null
}

function hasCraftBridge(): boolean {
  return getCraftGlobal() !== null
}

function hasCraftInvoke(): boolean {
  return typeof getCraftGlobal()?.invoke === 'function'
}

// ============================================================================
// Clipboard Functions
// ============================================================================

/**
 * Write text to clipboard
 * @param text Text to copy
 */
export async function writeText(text: string): Promise<void> {
  const native = getNativeClipboard()
  if (typeof native?.writeText === 'function') {
    await native.writeText(text)
    return
  }

  if (hasCraftInvoke()) {
    await invokeBridge('clipboard.writeText', { text })
    return
  }

  if (isWebKitHost()) {
    postWebKit({ t: 'clipboard', a: 'writeText', d: JSON.stringify({ text }), i: nextWebKitId() })
    return
  }

  if (!hasCraftBridge()) {
    const web = getWebClipboard()
    if (web?.writeText) {
      await web.writeText(text)
      return
    }
  }

  return invokeBridge('clipboard.writeText', { text })
}

/**
 * Read text from clipboard
 * @returns Clipboard text content
 */
export async function readText(): Promise<string> {
  const native = getNativeClipboard()
  if (typeof native?.readText === 'function') {
    const res = await native.readText()
    if (typeof res === 'string') return res
    return res && typeof res.text === 'string' ? res.text : ''
  }

  if (hasCraftInvoke()) {
    const res = await invokeBridge<string | { text?: string }>('clipboard.readText')
    if (typeof res === 'string') return res
    return res && typeof res.text === 'string' ? res.text : ''
  }

  if (isWebKitHost()) {
    const payload = await webkitRequest<{ text?: string } | string | undefined>(
      'readText',
      { t: 'clipboard', a: 'readText' },
      { timeoutMs: CLIPBOARD_READ_TIMEOUT_MS },
    )
    if (typeof payload === 'string') return payload
    return payload && typeof payload.text === 'string' ? payload.text : ''
  }

  if (!hasCraftBridge()) {
    const web = getWebClipboard()
    if (web?.readText) {
      return web.readText()
    }
  }

  return invokeBridge('clipboard.readText')
}

/**
 * Write HTML to clipboard
 * @param html HTML content to copy
 */
export async function writeHTML(html: string): Promise<void> {
  const native = getNativeClipboard()
  if (typeof native?.writeHTML === 'function') {
    await native.writeHTML(html)
    return
  }

  if (hasCraftInvoke()) {
    await invokeBridge('clipboard.writeHTML', { html })
    return
  }

  if (isWebKitHost()) {
    postWebKit({ t: 'clipboard', a: 'writeHTML', d: JSON.stringify({ html }), i: nextWebKitId() })
    return
  }

  return invokeBridge('clipboard.writeHTML', { html })
}

/**
 * Read HTML from clipboard
 * @returns Clipboard HTML content
 */
export async function readHTML(): Promise<string> {
  const native = getNativeClipboard()
  if (typeof native?.readHTML === 'function') {
    const res = await native.readHTML()
    if (typeof res === 'string') return res
    return res && typeof res.html === 'string' ? res.html : ''
  }

  if (hasCraftInvoke()) {
    const res = await invokeBridge<string | { html?: string }>('clipboard.readHTML')
    if (typeof res === 'string') return res
    return res && typeof res.html === 'string' ? res.html : ''
  }

  if (isWebKitHost()) {
    const payload = await webkitRequest<{ html?: string } | string | undefined>(
      'readHTML',
      { t: 'clipboard', a: 'readHTML' },
      { timeoutMs: CLIPBOARD_READ_TIMEOUT_MS },
    )
    if (typeof payload === 'string') return payload
    return payload && typeof payload.html === 'string' ? payload.html : ''
  }

  return invokeBridge('clipboard.readHTML')
}

/**
 * Clear clipboard contents
 */
export async function clear(): Promise<void> {
  const native = getNativeClipboard()
  if (typeof native?.clear === 'function') {
    await native.clear()
    return
  }

  if (hasCraftInvoke()) {
    await invokeBridge('clipboard.clear')
    return
  }

  if (isWebKitHost()) {
    postWebKit({ t: 'clipboard', a: 'clear', i: nextWebKitId() })
    return
  }

  return invokeBridge('clipboard.clear')
}

/**
 * Check if clipboard has text content
 * @returns true if clipboard contains text
 */
export async function hasText(): Promise<boolean> {
  const native = getNativeClipboard()
  if (typeof native?.hasText === 'function') {
    const res = await native.hasText()
    return typeof res === 'boolean' ? res : !!(res && res.value === true)
  }

  if (hasCraftInvoke()) {
    const res = await invokeBridge<boolean | { value?: boolean }>('clipboard.hasText')
    return typeof res === 'boolean' ? res : !!(res && res.value === true)
  }

  if (isWebKitHost()) {
    const payload = await webkitRequest<{ value?: boolean } | boolean | undefined>(
      'hasText',
      { t: 'clipboard', a: 'hasText' },
      { timeoutMs: CLIPBOARD_READ_TIMEOUT_MS },
    )
    if (typeof payload === 'boolean') return payload
    return !!(payload && payload.value === true)
  }

  return invokeBridge('clipboard.hasText')
}

/**
 * Check if clipboard has HTML content
 * @returns true if clipboard contains HTML
 */
export async function hasHTML(): Promise<boolean> {
  const native = getNativeClipboard()
  if (typeof native?.hasHTML === 'function') {
    const res = await native.hasHTML()
    return typeof res === 'boolean' ? res : !!(res && res.value === true)
  }

  if (hasCraftInvoke()) {
    const res = await invokeBridge<boolean | { value?: boolean }>('clipboard.hasHTML')
    return typeof res === 'boolean' ? res : !!(res && res.value === true)
  }

  if (isWebKitHost()) {
    const payload = await webkitRequest<{ value?: boolean } | boolean | undefined>(
      'hasHTML',
      { t: 'clipboard', a: 'hasHTML' },
      { timeoutMs: CLIPBOARD_READ_TIMEOUT_MS },
    )
    if (typeof payload === 'boolean') return payload
    return !!(payload && payload.value === true)
  }

  return invokeBridge('clipboard.hasHTML')
}

/**
 * Check if clipboard has image content
 * @returns true if clipboard contains image
 */
export async function hasImage(): Promise<boolean> {
  const native = getNativeClipboard()
  if (typeof native?.hasImage === 'function') {
    const res = await native.hasImage()
    return typeof res === 'boolean' ? res : !!(res && res.value === true)
  }

  if (hasCraftInvoke()) {
    const res = await invokeBridge<boolean | { value?: boolean }>('clipboard.hasImage')
    return typeof res === 'boolean' ? res : !!(res && res.value === true)
  }

  if (isWebKitHost()) {
    const payload = await webkitRequest<{ value?: boolean } | boolean | undefined>(
      'hasImage',
      { t: 'clipboard', a: 'hasImage' },
      { timeoutMs: CLIPBOARD_READ_TIMEOUT_MS },
    )
    if (typeof payload === 'boolean') return payload
    return !!(payload && payload.value === true)
  }

  return invokeBridge('clipboard.hasImage')
}

/**
 * Write multiple formats to clipboard at once
 * @param data Clipboard data with multiple formats
 */
export async function write(data: ClipboardData): Promise<void> {
  const promises: Promise<void>[] = []

  if (data.text) {
    promises.push(writeText(data.text))
  }
  if (data.html) {
    promises.push(writeHTML(data.html))
  }

  await Promise.all(promises)
}

/**
 * Read all available formats from clipboard
 * @returns Clipboard data with all available formats
 */
export async function read(): Promise<ClipboardData> {
  const [text, html] = await Promise.all([
    readText().catch((err) => {
      console.debug('[Craft Clipboard] readText failed:', err)
      return undefined
    }),
    readHTML().catch((err) => {
      console.debug('[Craft Clipboard] readHTML failed:', err)
      return undefined
    }),
  ])

  return {
    text: text || undefined,
    html: html || undefined,
  }
}

/**
 * Inspect the current clipboard generation and optionally read new text since
 * `since` (macOS pasteboard changeCount), automatically redacting concealed
 * items from password managers.
 */
export async function historySnapshot(since?: number): Promise<ClipboardHistorySnapshot> {
  const native = getNativeClipboard()
  const cursor = typeof since === 'number' && Number.isSafeInteger(since) ? since : -1
  if (typeof native?.historySnapshot === 'function') {
    const res = await native.historySnapshot(cursor)
    return {
      changeCount: typeof res?.changeCount === 'number' ? res.changeCount : 0,
      text: typeof res?.text === 'string' ? res.text : null,
      blocked: Boolean(res?.blocked),
      sourceBundleId: typeof res?.sourceBundleId === 'string' ? res.sourceBundleId : '',
    }
  }

  if (hasCraftInvoke()) {
    const res = await invokeBridge<Partial<ClipboardHistorySnapshot> | undefined>('clipboard.historySnapshot', { since: cursor })
    return {
      changeCount: typeof res?.changeCount === 'number' ? res.changeCount : 0,
      text: typeof res?.text === 'string' ? res.text : null,
      blocked: Boolean(res?.blocked),
      sourceBundleId: typeof res?.sourceBundleId === 'string' ? res.sourceBundleId : '',
    }
  }

  if (isWebKitHost()) {
    const res = await webkitRequest<Partial<ClipboardHistorySnapshot> | undefined>(
      'historySnapshot',
      { t: 'clipboard', a: 'historySnapshot', d: JSON.stringify({ since: cursor }) },
      { timeoutMs: CLIPBOARD_READ_TIMEOUT_MS },
    )
    return {
      changeCount: typeof res?.changeCount === 'number' ? res.changeCount : 0,
      text: typeof res?.text === 'string' ? res.text : null,
      blocked: Boolean(res?.blocked),
      sourceBundleId: typeof res?.sourceBundleId === 'string' ? res.sourceBundleId : '',
    }
  }

  return invokeBridge('clipboard.historySnapshot', { since: cursor })
}

// ============================================================================
// Convenience exports
// ============================================================================

export const clipboard: {
  writeText: typeof writeText
  readText: typeof readText
  writeHTML: typeof writeHTML
  readHTML: typeof readHTML
  clear: typeof clear
  hasText: typeof hasText
  hasHTML: typeof hasHTML
  hasImage: typeof hasImage
  write: typeof write
  read: typeof read
  historySnapshot: typeof historySnapshot
} = {
  writeText,
  readText,
  writeHTML,
  readHTML,
  clear,
  hasText,
  hasHTML,
  hasImage,
  write,
  read,
  historySnapshot,
}

export default clipboard
