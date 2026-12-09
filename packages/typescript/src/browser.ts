import { createBrowserLifecycle } from './browser/lifecycle'
import { secureUUID } from './bridge/ids'
import { createBrowserStorage } from './browser/storage'
import { showBrowserDialog, type BrowserDialogOptions } from './browser/dialogs'
import { base64ToUint8 } from './utils/base64.js'

const MAX_RETAINED_FILES = 256
const MAX_RETAINED_MEDIA_URLS = 256
const MAX_DOWNLOAD_BYTES = 100 * 1024 * 1024
const MAX_DOWNLOAD_ERROR_BODY_CHARS = 64 * 1024

export interface BrowserPlatformOptions {
  namespace?: string
  /** The localStorage key the website keeps its sign-in token under. Default `craft.auth.token`. */
  tokenKey?: string
  /**
   * The secure-storage name screens read that token by
   * (`craft.secureStorage.getSync('auth.token')`), and the key
   * `craft.session` follows. Default `auth.token`.
   */
  sessionTokenKey?: string
  accountKeys?: string[]
  /** App metadata shared with native hosts; no device capabilities are implied. */
  appURL?: string
  locale?: string
  /** Application-owned deep-link schemes; arbitrary executable schemes are rejected. */
  urlSchemes?: string[]
}

export interface BrowserPlatform {
  craft: Record<string, unknown>
  capabilities: string[]
  /** Queued storage calls abort without writing; cancellation cannot undo an already committed synchronous write. */
  call: (module: string, method: string, args: unknown[], signal: AbortSignal) => Promise<unknown>
  navigate: (path: string, replace?: boolean) => void
  emit: (listener: (type: string, payload: unknown) => void) => () => void
  resolveMedia: (url: string) => Promise<string>
  resolveFile: (value: unknown) => unknown
  dispose: () => void
}

type Options = Record<string, unknown>
const object = (value: unknown): Options => value !== null && typeof value === 'object' ? value as Options : {}
const unsupported = (module: string, method: string): never => { throw Object.assign(new Error(`${module}.${method} is not available in this browser`), { code: 'UNSUPPORTED' }) }

/** Vibration API timings for a Haptics call, in the native hosts' weights. */
export function browserHapticPattern(method: string, style: unknown): number | number[] | null {
  if (method === 'prepare') return null
  if (method === 'selection' || style === 'selection') return 5
  const name = method === 'notification' ? String(style ?? 'success') : String(style ?? 'medium')
  if (name === 'success') return [10, 30, 10]
  if (name === 'warning') return [30, 30, 30]
  if (name === 'error') return [50, 50, 50, 50, 50]
  return ({ light: 10, medium: 20, heavy: 30, soft: 8, rigid: 25 } as Record<string, number>)[name] ?? 20
}

/** Real browser counterparts for the portable Craft services. Device-only APIs remain absent. */
export async function createBrowserPlatform(options: BrowserPlatformOptions = {}): Promise<BrowserPlatform> {
  const namespace = options.namespace ?? 'craft'
  const protocols = new Set(['https:', 'http:', 'mailto:', 'tel:', 'webcal:', ...(options.urlSchemes ?? []).filter(name => /^[a-z][a-z\d+.-]*$/i.test(name) && !/^(?:javascript|data|vbscript|file)$/i.test(name)).map(name => name + ':')])
  const listeners = new Set<(type: string, payload: unknown) => void>()
  const emit = (type: string, payload: unknown): void => { for (const listener of listeners) listener(type, payload) }
  const sessionTokenKey = options.sessionTokenKey || 'auth.token'
  const sessionListeners = new Set<(token: string | null, previous: string | null) => void>()
  const persistence = await createBrowserStorage({
    storage: localStorage, namespace, tokenKey: options.tokenKey ?? 'craft.auth.token', sessionTokenKey, accountKeys: options.accountKeys,
    hash: async value => Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(value))), byte => byte.toString(16).padStart(2, '0')).join(''),
    changed: name => emit('SNAPSHOT_CHANGED', { name }),
    // `SESSION_CHANGED { key, token, previous }`, as the iOS and Android
    // hosts send it, then `craft.session.onChange` listeners.
    sessionChanged: (token, previous) => {
      emit('SESSION_CHANGED', { key: sessionTokenKey, token, previous })
      for (const listener of [...sessionListeners]) {
        try { listener(token, previous) }
        catch (error) { console.error('craft.session.onChange listener failed', error) }
      }
    },
  })
  await persistence.craft.snapshots.set('app', { apiBase: `${location.origin}/api`, locale: options.locale ?? (navigator.language.startsWith('de') ? 'de' : 'en') })
  const files = new Map<string, File>()
  const mediaURLs = new Map<string, string>()
  const sounds = new Map<string, HTMLAudioElement>()
  const soundVolumes = new Map<HTMLAudioElement, number>()
  const soundRequests = new Map<string, object>()
  const soundCleanup = new Map<HTMLAudioElement, () => void>()
  const fades = new Map<HTMLAudioElement, { frame: number, done: (completed: boolean) => void }>()
  const cancelFade = (sound: HTMLAudioElement): void => {
    const active = fades.get(sound)
    if (active) { cancelAnimationFrame(active.frame); fades.delete(sound); active.done(false) }
  }
  const fade = (sound: HTMLAudioElement, volume: number, milliseconds: number): Promise<boolean> => {
    cancelFade(sound)
    const to = Math.max(0, Math.min(1, volume))
    if (!Number.isFinite(milliseconds) || milliseconds <= 0) { sound.volume = to; return Promise.resolve(true) }
    const from = sound.volume
    const start = performance.now()
    return new Promise((resolve) => {
      const tick = (now: number): void => {
        const progress = Math.min(1, (now - start) / milliseconds)
        sound.volume = from + (to - from) * progress
        if (progress < 1) fades.set(sound, { frame: requestAnimationFrame(tick), done: resolve })
        else { fades.delete(sound); resolve(true) }
      }
      fades.set(sound, { frame: requestAnimationFrame(tick), done: resolve })
    })
  }
  const stopSound = async (id: string, milliseconds = 0): Promise<void> => {
    const sound = sounds.get(id)
    if (!sound) return
    const completed = await fade(sound, 0, sound.paused ? 0 : milliseconds)
    if (!completed) return
    soundCleanup.get(sound)?.(); soundCleanup.delete(sound)
    soundVolumes.delete(sound)
    sound.pause(); sound.removeAttribute('src')
    if (sounds.get(id) === sound) sounds.delete(id)
  }
  const lifetime = new AbortController()
  let account = new AbortController()
  let mediaTransfers = new AbortController()
  let mediaWrites: Promise<unknown> = Promise.resolve()
  // Cache.put cannot be aborted. Clear waits for any already committing
  // download, while later downloads commit after that clear completes.
  const writeMedia = <T>(work: () => Promise<T>): Promise<T> => {
    const write = mediaWrites.then(work)
    mediaWrites = write.catch(() => {})
    return write
  }
  let mediaScope = persistence.scope()
  let wakeLock: WakeLockSentinel | null = null
  let disposed = false
  const cacheName = (): string => `${namespace}:media:${persistence.scope()}`
  const file = (body: BlobPart[], name: string, type: string): { path: string, name: string, type: string, size: number } => {
    const created = new File(body, name, { type }) as File & { path: string }
    created.path = URL.createObjectURL(created)
    if (files.has(created.path)) {
      URL.revokeObjectURL(created.path)
      files.delete(created.path)
    }
    while (files.size >= MAX_RETAINED_FILES) {
      const oldest = files.keys().next().value
      if (oldest === undefined) break
      files.delete(oldest)
      URL.revokeObjectURL(oldest)
    }
    files.set(created.path, created)
    return { path: created.path, name: created.name, type: created.type, size: created.size }
  }
  const getFile = (value: unknown): File | null => value instanceof File ? value : files.get(typeof value === 'string' ? value : String(object(value).path ?? '')) ?? null
  const requireHttpUrl = (raw: string): string => {
    const parsed = new URL(raw, location.href)
    if (parsed.protocol !== 'https:' && parsed.protocol !== 'http:') {
      throw new TypeError(`Fetch URLs must use HTTP or HTTPS (got ${parsed.protocol})`)
    }
    return parsed.href
  }
  const sanitizeDownloadName = (raw: string | undefined, fallback: string): string => {
    if (!raw) return fallback
    const cleaned = raw
      .replace(/[\u0000-\u001F\u007F]/g, '')
      .replace(/[/\\]+/g, '/')
      .split('/')
      .pop()
      ?.trim() ?? ''
    if (!cleaned || cleaned === '.' || cleaned === '..') return fallback
    return cleaned
  }
  const navigate = (path: string, replace = false): void => {
    const url = new URL(path, location.href)
    if (!protocols.has(url.protocol)) throw new TypeError('Unsupported navigation URL')
    if (url.origin === location.origin && !url.pathname.startsWith('/')) throw new TypeError('Invalid application path')
    if (replace) location.replace(url.href)
    else location.assign(url.href)
  }
  const resetAccount = async (): Promise<void> => {
    const previousCache = `${namespace}:media:${mediaScope}`
    account.abort()
    soundRequests.clear()
    account = new AbortController()
    for (const path of files.keys()) URL.revokeObjectURL(path)
    for (const path of mediaURLs.values()) URL.revokeObjectURL(path)
    files.clear(); mediaURLs.clear()
    for (const audio of sounds.values()) { soundCleanup.get(audio)?.(); cancelFade(audio); audio.pause(); audio.src = '' }
    soundCleanup.clear()
    soundVolumes.clear()
    sounds.clear()
    await persistence.accountChanged()
    mediaScope = persistence.scope()
    if ('caches' in window && previousCache !== cacheName()) await caches.delete(previousCache)
  }
  const storageEvent = (event: StorageEvent): void => {
    if (event.key === (options.tokenKey ?? 'craft.auth.token') || event.key === null)
      void resetAccount().then(() => { if (!disposed) location.reload() })
  }
  window.addEventListener('storage', storageEvent)
  const lifecycle = typeof document !== 'undefined'
    ? createBrowserLifecycle(document, window, state => emit('APP_STATE', { state }))
    : null
  const capabilityNames = ['storage', 'secureStorage', 'dialog', 'browser', 'linking', 'files', 'share', 'device']
  if (lifecycle) capabilityNames.push('lifecycle')
  if (persistence.atomicStorage) capabilityNames.push('storageCompareAndSet', 'storageSetIfAbsent')
  if (typeof globalThis.crypto?.randomUUID === 'function' || typeof globalThis.crypto?.getRandomValues === 'function') capabilityNames.push('crypto')
  if (navigator.clipboard) capabilityNames.push('clipboard')
  if ('vibrate' in navigator) capabilityNames.push('haptics')
  if ('speechSynthesis' in window) capabilityNames.push('speech')
  if ('wakeLock' in navigator) capabilityNames.push('keepAwake')
  if ('caches' in window) capabilityNames.push('media')
  if (typeof Audio === 'function') capabilityNames.push('audio')

  const platform: BrowserPlatform = {
    craft: {
      ...persistence.craft,
      ...(lifecycle ? { lifecycle: { getState: lifecycle.getState, onStateChange: lifecycle.onStateChange, onChange: lifecycle.onStateChange } } : {}),
      session: {
        key: sessionTokenKey,
        token: (): string | null => persistence.craft.secureStorage.getSync(sessionTokenKey),
        onChange(callback: (token: string | null, previous: string | null) => void): () => void {
          if (typeof callback !== 'function') throw new TypeError('craft.session.onChange needs a function')
          sessionListeners.add(callback)
          return () => { sessionListeners.delete(callback) }
        },
      },
    },
    capabilities: capabilityNames,
    navigate,
    emit(listener) { listeners.add(listener); return () => listeners.delete(listener) },
    resolveFile(value) {
      if (!value || typeof value !== 'object') return value
      const saved = getFile(value)
      if (!saved) return value
      // Clone before attaching descriptor metadata so the cached `File` in `files` is never mutated in-place.
      const clone = new File([saved], saved.name, { type: saved.type, lastModified: saved.lastModified })
      const extras = Object.fromEntries(Object.entries(value).filter(([key]) => !['name', 'size', 'type'].includes(key)))
      return Object.assign(clone, extras)
    },
    async resolveMedia(url) {
      if (!('caches' in window)) return url
      const scope = persistence.scope()
      const transfer = mediaTransfers.signal
      const existing = mediaURLs.get(url)
      if (existing) return existing
      const saved = await (await caches.open(cacheName())).match(url)
      if (!saved) return url
      const local = URL.createObjectURL(await saved.blob())
      if (disposed || transfer.aborted || scope !== persistence.scope()) { URL.revokeObjectURL(local); return url }
      const previous = mediaURLs.get(url)
      if (previous && previous !== local) {
        URL.revokeObjectURL(previous)
        mediaURLs.delete(url)
      }
      while (mediaURLs.size >= MAX_RETAINED_MEDIA_URLS) {
        const oldestKey = mediaURLs.keys().next().value
        if (oldestKey === undefined) break
        const oldestUrl = mediaURLs.get(oldestKey)
        mediaURLs.delete(oldestKey)
        if (oldestUrl) URL.revokeObjectURL(oldestUrl)
      }
      mediaURLs.set(url, local)
      return local
    },
    async call(module, method, args, signal) {
      if (disposed || signal.aborted) throw new DOMException('Aborted', 'AbortError')
      signal = AbortSignal.any([signal, lifetime.signal, account.signal])
      const first = object(args[0])
      if (module === 'Storage' || module === 'SecureStorage') {
        const before = persistence.craft.secureStorage.getSync(sessionTokenKey)
        const answer = await persistence.call(module, method, args, signal)
        if (before !== persistence.craft.secureStorage.getSync(sessionTokenKey)) await resetAccount()
        return answer
      }
      if (module === 'Crypto' && method === 'randomUUID') return secureUUID()
      if (module === 'Dialog') return showBrowserDialog(method, first as BrowserDialogOptions, signal)
      if (module === 'Device' && method === 'getInfo') return { platform: 'web', userAgent: navigator.userAgent, language: navigator.language, native: false }
      // Haptics decorate a flow, so a browser without the Vibration API (every
      // desktop browser, Safari) resolves false, "nothing played", instead of
      // rejecting the way a missing capability does.
      if (module === 'Haptics') {
        const pattern = browserHapticPattern(method, args[0])
        if (pattern === null || typeof navigator.vibrate !== 'function') return false
        try { return navigator.vibrate(pattern) === true }
        catch { return false }
      }
      const invalid = (message: string) => Object.assign(new Error(message), { code: 'INVALID_ARGUMENT' })
      if (module === 'Clipboard') {
        if (!navigator.clipboard) return unsupported(module, method)
        if (method === 'write') {
          if (typeof args[0] !== 'string') throw invalid('Clipboard.write needs text')
          await navigator.clipboard.writeText(args[0])
          return true
        }
        if (method === 'read') return navigator.clipboard.readText()
      }
      if (module === 'Linking' && (method === 'canOpenURL' || method === 'openURL')) {
        const raw = typeof args[0] === 'string' ? args[0].trim() : ''
        if (!raw) throw invalid(`Linking.${method} needs a URL it can parse`)
        let url: URL
        try { url = new URL(raw) }
        catch { throw invalid(`Linking.${method} needs a URL it can parse`) }
        const allowed = protocols.has(url.protocol)
        if (method === 'canOpenURL') return allowed
        if (allowed) { navigate(url.href); return true }
        return false
      }
      if (module === 'Browser' && method === 'open') {
        const raw = typeof args[0] === 'string' ? args[0].trim() : ''
        if (!raw) throw invalid('Browser.open needs an http or https URL')
        let url: URL
        try { url = new URL(raw) }
        catch { throw invalid('Browser.open needs an http or https URL') }
        if (url.protocol !== 'https:' && url.protocol !== 'http:') throw invalid('Browser.open needs an http or https URL')
        const popup = window.open('about:blank', '_blank')
        if (!popup) throw Object.assign(new Error('Allow popups to open this page'), { code: 'POPUP_BLOCKED' })
        popup.opener = null
        popup.location.replace(url.href)
        return { opened: true }
      }
      if (module === 'Files') {
        if (method === 'pickImage' || method === 'pickVideo') return new Promise((resolve, reject) => {
          const input = document.createElement('input'); input.type = 'file'; input.accept = method === 'pickVideo' ? 'video/*' : 'image/*'; input.style.display = 'none'; if (first.source === 'camera') input.setAttribute('capture', 'environment')
          const done = (value: unknown): void => { signal.removeEventListener('abort', abort); input.remove(); resolve(value) }
          const abort = (): void => { signal.removeEventListener('abort', abort); input.remove(); reject(signal.reason) }
          signal.addEventListener('abort', abort, { once: true }); input.addEventListener('cancel', () => done(null), { once: true }); input.onchange = () => { const chosen = input.files?.[0]; if (chosen && typeof first.maxBytes === 'number' && chosen.size > first.maxBytes) { signal.removeEventListener('abort', abort); input.remove(); reject(Object.assign(new Error('The selected video is too large'), { code: 'FILE_TOO_LARGE' })); return } done(chosen ? file([chosen], chosen.name, chosen.type) : null) }; document.body.append(input); input.click()
        })
        if (method === 'download') {
          const refuse = (message: string, code = 'INVALID_ARGUMENT') => Object.assign(new Error(message), { code })
          const rawUrl = typeof args[0] === 'string' ? args[0].trim() : ''
          if (!rawUrl) throw refuse('files.download needs an absolute http or https URL')
          let url: string
          try { url = requireHttpUrl(rawUrl) }
          catch { throw refuse('files.download needs an absolute http or https URL') }
          const settings = object(args[1])
          let maxBytes = MAX_DOWNLOAD_BYTES
          if (settings.maxBytes !== undefined && settings.maxBytes !== null) {
            if (typeof settings.maxBytes !== 'number' || !Number.isInteger(settings.maxBytes) || settings.maxBytes <= 0) {
              throw refuse('files.download maxBytes must be a positive integer')
            }
            maxBytes = Math.min(settings.maxBytes, MAX_DOWNLOAD_BYTES)
          }
          const response = await fetch(url, { headers: settings.headers as HeadersInit, signal, cache: 'no-store' })
          if (!response.ok) {
            const errorText = await response.text()
            return { ok: false, status: response.status, body: errorText.slice(0, MAX_DOWNLOAD_ERROR_BODY_CHARS) }
          }
          const declared = Number(response.headers.get('content-length') ?? '')
          if (Number.isFinite(declared) && declared > maxBytes) {
            throw refuse(`File downloads are limited to ${maxBytes} bytes`, 'RESPONSE_TOO_LARGE')
          }
          const body = await response.blob(); signal.throwIfAborted()
          if (body.size > maxBytes) {
            throw refuse(`File downloads are limited to ${maxBytes} bytes`, 'RESPONSE_TOO_LARGE')
          }
          const disposition = response.headers.get('content-disposition') ?? ''
          const encodedName = /filename\*\s*=\s*(?:UTF-8''|utf-8'')([^;\s]+)/i.exec(disposition)?.[1]
          const headerName = encodedName
            ? (() => { try { return decodeURIComponent(encodedName) } catch { return encodedName } })()
            : /filename="?([^";]+)/i.exec(disposition)?.[1]
          const pathSegment = (() => {
            const last = new URL(url).pathname.split('/').pop() ?? ''
            if (!last) return undefined
            try { return decodeURIComponent(last) } catch { return last }
          })()
          const rawName = typeof settings.name === 'string' && settings.name.trim() ? settings.name : headerName ?? pathSegment
          const name = sanitizeDownloadName(rawName, 'download')
          return Object.assign(file([body], name, body.type || 'application/octet-stream'), { ok: true, status: response.status })
        }
        if (method === 'write') {
          // The native hosts' contract: the name and the contents are
          // strings, the encoding is one of two names, and anything else is
          // refused. `String(value)` wrote "42", "null" and "[object Object]"
          // as files and called each a success.
          const settings = object(args[2]); const [name, data] = args
          const refuse = (message: string) => Object.assign(new Error(message), { code: 'INVALID_ARGUMENT' })
          if (typeof name !== 'string' || !name.trim()) throw refuse('files.write needs a file name')
          if (typeof data !== 'string') throw refuse('files.write needs its contents as a string')
          const encoding = settings.encoding ?? 'utf8'
          if (encoding !== 'utf8' && encoding !== 'base64') throw refuse('files.write encoding is \'utf8\' or \'base64\'')
          let contents: string | Uint8Array<ArrayBuffer> = data
          if (encoding === 'base64') {
            try { contents = base64ToUint8(data) as Uint8Array<ArrayBuffer> }
            catch { throw refuse('files.write base64 is invalid') }
          }
          return file([contents], name, String(settings.type ?? 'application/octet-stream'))
        }
        if (method === 'remove') { const path = typeof args[0] === 'string' ? args[0] : ''; const found = files.delete(path); if (found) URL.revokeObjectURL(path); return found }
      }
      if (module === 'Share' && method === 'share') {
        const shared = Array.isArray(first.files) ? first.files.map(getFile).filter((value): value is File => value !== null) : []
        if (typeof first.image === 'string') {
          const response = await fetch(requireHttpUrl(first.image), { signal })
          if (!response.ok) throw new Error(`Image download failed (${response.status})`)
          const image = await response.blob()
          signal.throwIfAborted()
          const fallbackName = `image.${image.type === 'image/png' ? 'png' : 'jpg'}`
          const name = sanitizeDownloadName(/filename="?([^";]+)/i.exec(response.headers.get('content-disposition') ?? '')?.[1], fallbackName)
          shared.push(new File([image], name, { type: image.type }))
        }
        const url = typeof first.url === 'string' ? first.url : undefined
        const data: ShareData = { title: typeof first.title === 'string' ? first.title : undefined, text: typeof first.text === 'string' ? first.text : undefined, ...(shared.length ? { files: shared } : {}), ...(url ? { url } : {}) }
        const native = typeof navigator.share === 'function' && (!navigator.canShare || navigator.canShare(data))
        const answer = await showBrowserDialog('actionSheet', { title: String(first.title ?? 'Share'), buttons: [...(native ? [{ id: 'share', title: 'Share…' }] : []), ...(shared.length ? [{ id: 'download', title: 'Save file' }] : []), ...(url && navigator.clipboard ? [{ id: 'copy', title: 'Copy link' }] : [])] }, signal)
        if (answer === 'share') { try { await navigator.share(data); return true } catch (error) { if (error instanceof Error && error.name === 'AbortError') return false; throw error } }
        if (answer === 'copy' && url) { await navigator.clipboard.writeText(url); return true }
        if (answer === 'download') { for (const item of shared) { const link = document.createElement('a'); const local = URL.createObjectURL(item); link.href = local; link.download = item.name; document.body.append(link); link.click(); link.remove(); setTimeout(() => URL.revokeObjectURL(local), 1000) } return true }
        return false
      }
      if (module === 'KeepAwake' && method === 'set') { if (!('wakeLock' in navigator)) return unsupported(module, method); if (args[0] !== false) { await wakeLock?.release(); wakeLock = await navigator.wakeLock.request('screen') } else { await wakeLock?.release(); wakeLock = null } return true }
      if (module === 'Speech') {
        if (!('speechSynthesis' in window)) return unsupported(module, method)
        if (method === 'stop') { speechSynthesis.cancel(); return true }
        if (method === 'speak') {
          const text = typeof args[0] === 'string' ? args[0] : ''
          if (!text.trim()) throw invalid('speech.speak needs some text to say')
          const settings = object(args[1])
          return new Promise((resolve, reject) => {
            if (settings.interrupt !== false) speechSynthesis.cancel()
            const utterance = new SpeechSynthesisUtterance(text)
            const lang = typeof settings.language === 'string' && settings.language.trim()
              ? settings.language
              : typeof settings.lang === 'string' && settings.lang.trim()
                ? settings.lang
                : options.locale ?? navigator.language
            utterance.lang = lang
            if (typeof settings.rate === 'number' && Number.isFinite(settings.rate)) utterance.rate = Math.max(0.5, Math.min(2, settings.rate))
            if (typeof settings.pitch === 'number' && Number.isFinite(settings.pitch)) utterance.pitch = Math.max(0.5, Math.min(2, settings.pitch))
            utterance.onend = () => { signal.removeEventListener('abort', abort); resolve(true) }
            utterance.onerror = event => { signal.removeEventListener('abort', abort); if (event.error === 'canceled' || event.error === 'interrupted') resolve(false); else reject(new Error(event.error)) }
            const abort = (): void => { speechSynthesis.cancel(); resolve(false) }
            signal.addEventListener('abort', abort, { once: true })
            speechSynthesis.speak(utterance)
          })
        }
      }
      if (module === 'Audio') {
        const id = typeof args[0] === 'string' ? args[0] : ''
        const sound = id ? sounds.get(id) : undefined
        if (method === 'play') {
          const refuse = (message: string) => Object.assign(new Error(message), { code: 'INVALID_ARGUMENT' })
          if (!id.trim()) throw refuse('audio.play needs an id')
          const address = args[1]
          if (typeof address !== 'string' || !address.trim()) throw refuse('audio.play needs a URL')
          const settings = object(args[2])
          const rawVolume = settings.volume
          if (rawVolume !== undefined && (typeof rawVolume !== 'number' || !Number.isFinite(rawVolume))) {
            throw refuse('audio.play volume must be a finite number between 0 and 1')
          }
          const rawFadeIn = settings.fadeIn
          if (rawFadeIn !== undefined && (typeof rawFadeIn !== 'number' || !Number.isFinite(rawFadeIn) || rawFadeIn < 0)) {
            throw refuse('audio.play fadeIn must be a non-negative finite number')
          }
          const volume = Math.max(0, Math.min(1, rawVolume ?? 1))
          const fadeIn = rawFadeIn ?? 0
          // Claim the ID before awaiting media or playback. A newer play, stop,
          // account change or disposal must also invalidate work still loading.
          const request = {}; soundRequests.set(id, request)
          const current = (): void => {
            signal.throwIfAborted()
            if (soundRequests.get(id) !== request) throw new DOMException('Playback replaced', 'AbortError')
          }
          let audio: HTMLAudioElement | undefined
          const release = (): void => {
            if (!audio) return
            signal.removeEventListener('abort', release)
            soundCleanup.delete(audio); soundVolumes.delete(audio); cancelFade(audio)
            audio.pause(); audio.removeAttribute('src')
            if (sounds.get(id) === audio) sounds.delete(id)
          }
          try {
            await stopSound(id); current()
            const url = await platform.resolveMedia(address); current()
            audio = new Audio(url)
            audio.loop = Boolean(settings.loop)
            audio.volume = fadeIn > 0 ? 0 : volume
            audio.onended = () => { release(); if (soundRequests.get(id) === request) { soundRequests.delete(id); emit('SOUND_EVENT', { id, event: 'ended' }) } }
            audio.onerror = () => { const message = audio?.error?.message; release(); if (soundRequests.get(id) === request) { soundRequests.delete(id); emit('SOUND_EVENT', { id, event: 'error', message }) } }
            sounds.set(id, audio); soundVolumes.set(audio, volume); soundCleanup.set(audio, release)
            signal.addEventListener('abort', release, { once: true })
            await audio.play(); current()
            void fade(audio, volume, fadeIn)
            return true
          }
          catch (error) { release(); if (soundRequests.get(id) === request) soundRequests.delete(id); throw error }
        }
        // A fade is a number or it is none, as the native hosts read it:
        // `Number("500")` faded where they stop at once.
        const fadeOut = (options: Record<string, unknown>): number => typeof options.fadeOut === 'number' ? options.fadeOut : 0
        if (method === 'stopAll') { soundRequests.clear(); await Promise.all([...sounds.keys()].map(key => stopSound(key, fadeOut(first)))); return true }
        if (method === 'stop') { soundRequests.delete(id); await stopSound(id, fadeOut(object(args[1]))); return Boolean(sound) }
        if (!sound) return false
        // Pause cancels any active fade where it stands; resume returns false
        // if already playing and otherwise restores the asked-for volume,
        // matching UIKit and Android (#397).
        if (method === 'pause') { cancelFade(sound); sound.pause(); return true }
        if (method === 'resume') {
          if (!sound.paused) return false
          cancelFade(sound)
          sound.volume = soundVolumes.get(sound) ?? sound.volume
          await sound.play()
          return true
        }
        if (method === 'setVolume') {
          // The native hosts answer false and leave the sound as it was for
          // a volume that is not a finite number or a fade below zero.
          // `Number(value)` made NaN of one, which an audio element refuses
          // by throwing, and a negative fade set the volume at once.
          const volume = args[1]; const asked = object(args[2]).fade; const milliseconds = typeof asked === 'number' ? asked : 0
          if (typeof volume !== 'number' || !Number.isFinite(volume) || !Number.isFinite(milliseconds) || milliseconds < 0) return false
          const target = Math.max(0, Math.min(1, volume))
          soundVolumes.set(sound, target)
          await fade(sound, target, sound.paused ? 0 : milliseconds); return true
        }
      }
      if (module === 'Media') {
        if (!('caches' in window)) return unsupported(module, method)
        if (method === 'clear') {
          mediaTransfers.abort()
          mediaTransfers = new AbortController()
          const name = cacheName()
          return writeMedia(async () => {
            const cache = await caches.open(name)
            let removed = 0
            for (const entry of await cache.keys()) {
              if (await cache.delete(entry)) removed++
              const local = mediaURLs.get(entry.url)
              if (local) URL.revokeObjectURL(local)
              mediaURLs.delete(entry.url)
            }
            return removed
          })
        }
        signal = AbortSignal.any([signal, mediaTransfers.signal])
        const cache = await caches.open(cacheName())
        if (method === 'keep') {
          const url = requireHttpUrl(String(args[0])); const settings = object(args[1]); const connection = (navigator as Navigator & { connection?: { type?: string, saveData?: boolean } }).connection
          if (settings.cellular === false && (!['wifi', 'ethernet'].includes(connection?.type ?? '') || connection?.saveData)) return { ok: false, reason: connection?.type ? 'cellular' : 'network-unknown' }
          const old = await cache.match(url)
          if (old) return { ok: true, url, path: url, size: Number(old.headers.get('x-craft-size') ?? 0) }
          const response = await fetch(url, { headers: settings.headers as HeadersInit, signal })
          if (!response.ok) return { ok: false, url, status: response.status }
          const body = await response.blob(); signal.throwIfAborted(); const headers = new Headers(response.headers); headers.set('x-craft-size', String(body.size))
          await writeMedia(async () => { signal.throwIfAborted(); await cache.put(url, new Response(body, { headers, status: response.status })); signal.throwIfAborted() })
          return { ok: true, url, path: url, size: body.size }
        }
        if (method === 'path') return (await cache.match(String(args[0]))) ? String(args[0]) : null
        if (method === 'usage') {
          const entries = await cache.keys()
          const matched = await Promise.all(entries.map(entry => cache.match(entry)))
          let bytes = 0
          for (const response of matched) bytes += Number(response?.headers.get('x-craft-size') ?? 0)
          return { files: entries.length, bytes, count: entries.length }
        }
        if (method === 'prune') { const keep = new Set(Array.isArray(args[0]) ? args[0].map(String) : []); let removed = 0; for (const entry of await cache.keys()) if (!keep.has(entry.url)) { await cache.delete(entry); const local = mediaURLs.get(entry.url); if (local) URL.revokeObjectURL(local); mediaURLs.delete(entry.url); removed++ } return removed }
      }
      return unsupported(module, method)
    },
    dispose() {
      if (disposed) return
      disposed = true
      soundRequests.clear()
      lifecycle?.dispose()
      window.removeEventListener('storage', storageEvent)
      lifetime.abort()
      account.abort()
      for (const path of files.keys()) URL.revokeObjectURL(path)
      for (const path of mediaURLs.values()) URL.revokeObjectURL(path)
      files.clear(); mediaURLs.clear()
      for (const audio of sounds.values()) { soundCleanup.get(audio)?.(); cancelFade(audio); audio.pause(); audio.src = '' }
      soundCleanup.clear()
      soundVolumes.clear()
      sounds.clear()
      void wakeLock?.release()
      listeners.clear()
      sessionListeners.clear()
      persistence.dispose?.()
    },
  }
  return platform
}
