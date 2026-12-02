/**
 * Craft OS Integration APIs: Shell, Drag-and-Drop, Deep Links, Auto-Launch,
 * Local OAuth Callback Server, and System Info
 *
 * @module craft-native/api/shell
 */

import { getBridge } from '../bridge/core.js'

function getCraft(): Record<string, any> | null {
  if (typeof window !== 'undefined' && (window as any).craft) {
    return (window as any).craft as Record<string, any>
  }
  return null
}

// ============================================================================
// Shell
// ============================================================================

const ALLOWED_EXTERNAL_PROTOCOLS = new Set(['http:', 'https:', 'mailto:'])

function validateExternalUrl(url: string): string {
  const trimmed = typeof url === 'string' ? url.trim() : ''
  if (!trimmed || /[\u0000-\u001F\u007F]/.test(trimmed)) {
    throw new Error(`shell.openExternal: invalid URL "${url}"`)
  }
  let parsed: URL
  try {
    parsed = new URL(trimmed)
  }
  catch {
    throw new Error(`shell.openExternal: invalid URL "${url}"`)
  }
  if (!ALLOWED_EXTERNAL_PROTOCOLS.has(parsed.protocol)) {
    throw new Error(`shell.openExternal: blocked disallowed protocol "${parsed.protocol}" (allowed: http:, https:, mailto:)`)
  }
  return trimmed
}

/**
 * Open a URL in the user's default external browser or handler app.
 * Enforces an `http:` / `https:` / `mailto:` protocol allowlist.
 * Falls back to `window.open` when running in a standard browser.
 */
export async function openExternal(url: string): Promise<void> {
  const safeUrl = validateExternalUrl(url)
  const native = getCraft()?.shell
  if (native?.openExternal) {
    await native.openExternal(safeUrl)
    return
  }
  if (getCraft()) {
    await getBridge().request('shell.openUrl', { url: safeUrl })
    return
  }
  if (typeof window !== 'undefined' && typeof window.open === 'function') {
    window.open(safeUrl, '_blank', 'noopener,noreferrer')
  }
}

/**
 * Open a file or directory using the OS default application.
 */
export async function openPath(path: string): Promise<void> {
  const native = getCraft()?.shell
  if (native?.openPath) {
    await native.openPath(path)
    return
  }
  await getBridge().request('shell.openPath', { path })
}

/**
 * Reveal a file or directory in Finder / Explorer / file manager.
 */
export async function showInFinder(path: string): Promise<void> {
  const native = getCraft()?.shell
  if (native?.showInFinder) {
    await native.showInFinder(path)
    return
  }
  await getBridge().request('shell.showInFinder', { path })
}

/**
 * Read an environment variable from the native host process.
 */
export async function getEnv(name: string): Promise<string | undefined> {
  const native = getCraft()?.shell
  if (native?.getEnv) {
    const value = await native.getEnv(name)
    return typeof value === 'string' ? value : undefined
  }
  if (getCraft()) {
    const res = await getBridge().request<{ name: string }, { value?: string }>('shell.getEnv', { name })
    return typeof res?.value === 'string' ? res.value : undefined
  }
  if (typeof process !== 'undefined' && process.env) {
    return process.env[name]
  }
  return undefined
}

/**
 * Set an environment variable in the native host process.
 */
export async function setEnv(name: string, value: string): Promise<void> {
  const native = getCraft()?.shell
  if (native?.setEnv) {
    await native.setEnv(name, value)
    return
  }
  if (getCraft()) {
    await getBridge().request('shell.setEnv', { name, value })
    return
  }
  if (typeof process !== 'undefined' && process.env) {
    process.env[name] = value
  }
}

export interface ShellAPI {
  openExternal: typeof openExternal
  openPath: typeof openPath
  showInFinder: typeof showInFinder
  getEnv: typeof getEnv
  setEnv: typeof setEnv
}

export const shell: ShellAPI = {
  openExternal,
  openPath,
  showInFinder,
  getEnv,
  setEnv,
}

// ============================================================================
// Native Drag-Out & File Drop
// ============================================================================

/**
 * Options for starting a native drag-out session.
 */
export interface DragOutOptions {
  x?: number
  y?: number
  event?: { clientX: number; clientY: number }
}

/**
 * Payload delivered when OS files are dropped onto the Craft window.
 */
export interface FileDropEvent {
  paths: string[]
}

/**
 * Start a native drag-out gesture so the user can drag local files from your
 * webview onto Finder, Slack, Desktop, or other native apps.
 */
export async function startDragOut(paths: string | string[], options?: DragOutOptions): Promise<void> {
  const list = (Array.isArray(paths) ? paths : [paths]).filter(p => typeof p === 'string' && p.length > 0)
  if (list.length === 0) {
    throw new Error('dragDrop.startDragOut: at least one file path is required')
  }
  const native = getCraft()?.dragOut
  if (native?.start) {
    await native.start(list, options)
    return
  }
  await getBridge().request('dragOut.start', {
    paths: list,
    x: typeof options?.x === 'number' ? options.x : (options?.event?.clientX ?? 0),
    y: typeof options?.y === 'number' ? options.y : (options?.event?.clientY ?? 0),
  })
}

/**
 * Subscribe to native OS file-drop events delivered to the Craft window.
 * Returns an unsubscribe function.
 */
export function onFileDrop(callback: (event: FileDropEvent) => void): () => void {
  const native = getCraft()
  if (typeof native?.onFileDrop === 'function') {
    return native.onFileDrop((detail: { paths?: string[] }) => {
      callback({ paths: Array.isArray(detail?.paths) ? detail.paths : [] })
    })
  }
  if (typeof window === 'undefined') {
    return () => {}
  }
  const handler = (event: Event): void => {
    const detail = (event as CustomEvent<{ paths?: string[] }>).detail
    callback({ paths: Array.isArray(detail?.paths) ? detail.paths : [] })
  }
  window.addEventListener('craft:fileDrop', handler)
  return () => window.removeEventListener('craft:fileDrop', handler)
}

export interface DragDropAPI {
  startDragOut: typeof startDragOut
  onFileDrop: typeof onFileDrop
}

export const dragDrop: DragDropAPI = {
  startDragOut,
  onFileDrop,
}

// ============================================================================
// Deep Links (Unified Desktop + Mobile)
// ============================================================================

/**
 * Payload delivered when the OS opens a custom URL scheme or universal link.
 */
export interface DeepLinkEvent {
  url: string
}

/**
 * Retrieve the initial deep-link URL that launched the app, if any.
 * Works across both desktop (`craft.deepLink`) and mobile (`craft.deepLinks`).
 */
export async function getInitialDeepLink(): Promise<string | null> {
  const craft = getCraft()
  if (craft?.deepLink && typeof craft.deepLink.getInitialUrl === 'function') {
    const url = await craft.deepLink.getInitialUrl()
    return typeof url === 'string' && url.length > 0 ? url : null
  }
  if (craft?.deepLinks && typeof craft.deepLinks.getInitialUrl === 'function') {
    const url = await craft.deepLinks.getInitialUrl()
    return typeof url === 'string' && url.length > 0 ? url : null
  }
  if (typeof window !== 'undefined' && typeof (window as any).__craftPendingDeepLink === 'string') {
    return (window as any).__craftPendingDeepLink
  }
  return null
}

/**
 * Subscribe to incoming deep-link URLs across desktop and mobile hosts.
 * Returns an unsubscribe function.
 */
export function onDeepLink(callback: (event: DeepLinkEvent) => void): () => void {
  const craft = getCraft()
  if (craft?.deepLink && typeof craft.deepLink.onUrl === 'function') {
    return craft.deepLink.onUrl((detail: { url?: string } | string) => {
      const url = typeof detail === 'string' ? detail : (detail?.url ?? '')
      if (url) callback({ url })
    })
  }
  if (craft?.deepLinks && typeof craft.deepLinks.onOpen === 'function') {
    return craft.deepLinks.onOpen((detail: { url?: string } | string) => {
      const url = typeof detail === 'string' ? detail : (detail?.url ?? '')
      if (url) callback({ url })
    })
  }
  if (typeof window === 'undefined') {
    return () => {}
  }
  const handler = (event: Event): void => {
    const detail = (event as CustomEvent<{ url?: string } | string>).detail
    const url = typeof detail === 'string' ? detail : (detail?.url ?? '')
    if (url) callback({ url })
  }
  window.addEventListener('craft:deepLink', handler)
  return () => window.removeEventListener('craft:deepLink', handler)
}

export interface DeepLinkAPI {
  getInitialUrl: typeof getInitialDeepLink
  onUrl: typeof onDeepLink
}

export const deepLink: DeepLinkAPI = {
  getInitialUrl: getInitialDeepLink,
  onUrl: onDeepLink,
}

// ============================================================================
// Auto-Launch at Login
// ============================================================================

/**
 * Register the app to start automatically at OS login.
 */
export async function enableAutoLaunch(): Promise<boolean> {
  const native = getCraft()?.autoLaunch
  if (native?.enable) return Boolean(await native.enable())
  const res = await getBridge().request<undefined, { ok?: boolean }>('autoLaunch.enable')
  return Boolean(res?.ok)
}

/**
 * Disable starting the app automatically at OS login.
 */
export async function disableAutoLaunch(): Promise<boolean> {
  const native = getCraft()?.autoLaunch
  if (native?.disable) return Boolean(await native.disable())
  const res = await getBridge().request<undefined, { ok?: boolean }>('autoLaunch.disable')
  return Boolean(res?.ok)
}

/**
 * Check whether the app is currently configured to start at login.
 */
export async function isAutoLaunchEnabled(): Promise<boolean> {
  const native = getCraft()?.autoLaunch
  if (native?.isEnabled) return Boolean(await native.isEnabled())
  const res = await getBridge().request<undefined, { value?: boolean } | boolean>('autoLaunch.isEnabled')
  return typeof res === 'boolean' ? res : Boolean(res?.value)
}

export interface AutoLaunchAPI {
  enable: typeof enableAutoLaunch
  disable: typeof disableAutoLaunch
  isEnabled: typeof isAutoLaunchEnabled
}

export const autoLaunch: AutoLaunchAPI = {
  enable: enableAutoLaunch,
  disable: disableAutoLaunch,
  isEnabled: isAutoLaunchEnabled,
}

// ============================================================================
// Local HTTP Callback Server (OAuth Redirects)
// ============================================================================

/**
 * Result returned when starting the local HTTP listener.
 */
export interface LocalServerStartResult {
  port: number
  host?: string
  url?: string
  [key: string]: unknown
}

/**
 * Incoming HTTP request received by {@link onLocalServerRequest}.
 */
export interface LocalServerRequestEvent {
  method?: string
  path?: string
  url?: string
  query?: Record<string, string>
  headers?: Record<string, string>
  body?: string
}

/**
 * HTTP response options passed to {@link respondLocalServer}.
 */
export interface LocalServerResponseOptions {
  status?: number
  contentType?: string
  body?: string
  headers?: Record<string, string>
}

/**
 * Start a lightweight local HTTP server (commonly used for OAuth PKCE callbacks).
 * Pass `port = 0` to bind an ephemeral port.
 */
export async function startLocalServer(port: number = 0, host: string = '127.0.0.1'): Promise<LocalServerStartResult> {
  const native = getCraft()?.localServer
  if (native?.start) {
    return (await native.start(port, host)) as LocalServerStartResult
  }
  return getBridge().request<{ port: number; host: string }, LocalServerStartResult>('localServer.start', { port, host })
}

/**
 * Stop the running local HTTP callback server.
 */
export async function stopLocalServer(): Promise<void> {
  const native = getCraft()?.localServer
  if (native?.stop) {
    await native.stop()
    return
  }
  await getBridge().request('localServer.stop')
}

/**
 * Send an HTTP response to the active request on the local server.
 */
export async function respondLocalServer(options: LocalServerResponseOptions = { status: 200, body: 'OK' }): Promise<void> {
  const native = getCraft()?.localServer
  if (native?.respond) {
    await native.respond(options)
    return
  }
  await getBridge().request('localServer.respond', options)
}

/**
 * Subscribe to incoming HTTP requests on the local server.
 */
export function onLocalServerRequest(callback: (event: LocalServerRequestEvent) => void): () => void {
  const native = getCraft()?.localServer
  if (native?.onRequest) {
    return native.onRequest(callback)
  }
  if (typeof window === 'undefined') {
    return () => {}
  }
  const handler = (event: Event): void => {
    callback(((event as CustomEvent).detail ?? {}) as LocalServerRequestEvent)
  }
  window.addEventListener('craft:localServer:request', handler)
  return () => window.removeEventListener('craft:localServer:request', handler)
}

export interface LocalServerAPI {
  start: typeof startLocalServer
  stop: typeof stopLocalServer
  respond: typeof respondLocalServer
  onRequest: typeof onLocalServerRequest
}

export const localServer: LocalServerAPI = {
  start: startLocalServer,
  stop: stopLocalServer,
  respond: respondLocalServer,
  onRequest: onLocalServerRequest,
}

// ============================================================================
// System Info & Accessibility Flags
// ============================================================================

function unwrapSystemValue<T>(res: unknown): T {
  if (res && typeof res === 'object' && !Array.isArray(res)) {
    const rec = res as Record<string, unknown>
    if ('color' in rec) return rec.color as T
    if ('value' in rec) return rec.value as T
  }
  return res as T
}

async function callSystem<T>(nativeMethod: string, action: string, fallback: () => T): Promise<T> {
  const native = getCraft()?.system
  if (native && typeof native[nativeMethod] === 'function') {
    return unwrapSystemValue<T>(await native[nativeMethod]())
  }
  if (getCraft()) {
    return unwrapSystemValue<T>(await getBridge().request<undefined, unknown>(`system.${action}`))
  }
  return fallback()
}

export interface SystemAPI {
  accentColor: () => Promise<string>
  highlightColor: () => Promise<string>
  language: () => Promise<string>
  locale: () => Promise<string>
  timezone: () => Promise<string>
  is24HourTime: () => Promise<boolean>
  reduceMotion: () => Promise<boolean>
  reduceTransparency: () => Promise<boolean>
  increaseContrast: () => Promise<boolean>
  systemVersion: () => Promise<string>
  hostname: () => Promise<string>
  username: () => Promise<string>
  openPreferences: () => Promise<void>
}

export const system: SystemAPI = {
  accentColor: () => callSystem<string>('accentColor', 'getAccentColor', () => ''),
  highlightColor: () => callSystem<string>('highlightColor', 'getHighlightColor', () => ''),
  language: () => callSystem<string>('language', 'getLanguage', () => (typeof navigator !== 'undefined' ? navigator.language : 'en')),
  locale: () => callSystem<string>('locale', 'getLocale', () => (typeof navigator !== 'undefined' ? navigator.language : 'en-US')),
  timezone: () => callSystem<string>('timezone', 'getTimezone', () => Intl.DateTimeFormat().resolvedOptions().timeZone || 'UTC'),
  is24HourTime: () => callSystem<boolean>('is24HourTime', 'is24HourTime', () => false),
  reduceMotion: () => callSystem<boolean>('reduceMotion', 'getReduceMotion', () => (
    typeof window !== 'undefined' && typeof window.matchMedia === 'function'
      ? window.matchMedia('(prefers-reduced-motion: reduce)').matches
      : false
  )),
  reduceTransparency: () => callSystem<boolean>('reduceTransparency', 'getReduceTransparency', () => (
    typeof window !== 'undefined' && typeof window.matchMedia === 'function'
      ? window.matchMedia('(prefers-reduced-transparency: reduce)').matches
      : false
  )),
  increaseContrast: () => callSystem<boolean>('increaseContrast', 'getIncreaseContrast', () => (
    typeof window !== 'undefined' && typeof window.matchMedia === 'function'
      ? window.matchMedia('(prefers-contrast: more)').matches
      : false
  )),
  systemVersion: () => callSystem<string>('systemVersion', 'getSystemVersion', () => ''),
  hostname: () => callSystem<string>('hostname', 'getHostname', () => (typeof location !== 'undefined' ? location.hostname : '')),
  username: () => callSystem<string>('username', 'getUsername', () => ''),
  openPreferences: async () => {
    const native = getCraft()?.system
    if (native?.openPreferences) {
      await native.openPreferences()
      return
    }
    if (getCraft()) {
      await getBridge().request('system.openSystemPreferences')
    }
  },
}

export default shell
