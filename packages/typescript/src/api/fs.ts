/**
 * @fileoverview Craft File System API
 * @description Provides native file system access through the Craft bridge.
 * Works in both browser (via native bridge) and Node.js environments.
 * @module @craft-native/api/fs
 *
 * @example
 * ```typescript
 * import { fs, readBinaryFile, stat, watch } from '@craft-native/api/fs'
 *
 * // Read a text file
 * const content = await fs.readFile('/path/to/file.txt')
 *
 * // Write to a file
 * await fs.writeFile('/path/to/output.txt', 'Hello, World!')
 *
 * // List directory contents
 * const files = await fs.readDir('/path/to/directory')
 *
 * // Watch for changes (returns a Promise<() => void>)
 * const unwatch = await watch('/path/to/watch', (event, filename) => {
 *   console.log(`${event}: ${filename}`)
 * })
 * ```
 */

import { invokeBridge } from '../bridge/invoke.js'
import type { CraftFileSystemAPI } from '../types.js'
import { base64ToUint8, uint8ToBase64 } from '../utils/base64.js'

export { base64ToUint8, uint8ToBase64 }

/**
 * Directory entry with type metadata returned by {@link readDirEntries}.
 */
export interface DirEntry {
  /** Entry filename (relative to the queried directory) */
  name: string
  /** True when the entry is a subdirectory */
  isDirectory: boolean
}

type NativeFsHandle = CraftFileSystemAPI & {
  appendFile?: (path: string, data: string) => Promise<void>
  readBinaryFile?: (path: string) => Promise<Uint8Array | string | { data?: string }>
  writeBinaryFile?: (path: string, data: Uint8Array | string) => Promise<void>
  deleteFile?: (path: string) => Promise<void>
  rmdir?: (path: string, opts?: { recursive?: boolean }) => Promise<void>
  stat?: (path: string) => Promise<{
    size?: number
    isFile?: boolean
    isDirectory?: boolean
    modifiedAt?: number
    createdAt?: number
  }>
  copy?: (from: string, to: string) => Promise<void>
  move?: (from: string, to: string) => Promise<void>
  homeDir?: () => Promise<string>
  tempDir?: () => Promise<string>
  appDataDir?: () => Promise<string>
}

/**
 * Get the host-injected file-system bridge, or null.
 */
function getCraftFs(): NativeFsHandle | null {
  if (typeof window !== 'undefined' && (window as any).craft?.fs) {
    return (window as any).craft.fs as NativeFsHandle
  }
  return null
}

/**
 * Desktop `craft-bridge.js` resolves `fs.readFile` as `{ data: string }` while
 * legacy hosts and mocks return a bare `string`. Normalize both cleanly.
 */
function unwrapReadFileResult(result: unknown): string {
  if (typeof result === 'string') return result
  if (result && typeof result === 'object') {
    const rec = result as Record<string, unknown>
    if (typeof rec.data === 'string') return rec.data
    if (typeof rec.content === 'string') return rec.content
  }
  return ''
}

/**
 * Normalize `fs.readDir` payloads from either `{ entries: DirEntry[] }`
 * (desktop `craft-bridge.js`) or `string[]` (legacy/Node).
 */
function unwrapDirEntries(result: unknown): DirEntry[] {
  const raw = Array.isArray(result)
    ? result
    : (result && typeof result === 'object' && Array.isArray((result as { entries?: unknown }).entries))
        ? (result as { entries: unknown[] }).entries
        : []

  const entries: DirEntry[] = []
  for (const item of raw) {
    if (typeof item === 'string') {
      if (item !== '.' && item !== '..')
        entries.push({ name: item, isDirectory: false })
    }
    else if (item && typeof item === 'object' && typeof (item as { name?: unknown }).name === 'string') {
      const name = (item as { name: string }).name
      if (name !== '.' && name !== '..')
        entries.push({ name, isDirectory: Boolean((item as { isDirectory?: unknown }).isDirectory) })
    }
  }
  return entries
}

/**
 * Send a request through the lightweight bridge invoker so importing
 * `craft-native/fs` does not eagerly pull in the full `NativeBridge` class.
 */
async function callBridge<T = unknown>(method: string, params?: unknown): Promise<T> {
  return invokeBridge<T>(method, params)
}

function unwrapExistsResult(res: unknown): boolean {
  return typeof res === 'boolean' ? res : Boolean((res as { exists?: boolean })?.exists)
}

/**
 * Validate a file path to prevent directory traversal attacks.
 *
 * Rejects:
 *   - Any `..` segment (including after URL-decoding, since the host bridge may
 *     percent-decode before opening the file)
 *   - Embedded NULs (truncate filenames in C APIs)
 *   - Empty/whitespace-only paths
 *
 * When a `root` is provided, additionally asserts that the resolved absolute
 * path is contained within `root` (best-effort — symlinks are still resolved
 * by the OS at open time).
 */
/**
 * Safely decode valid `%XX` sequences while leaving literal `%` characters
 * (e.g. `100% done.txt`) untouched instead of throwing `URIError`.
 */
function safeDecodePercentOnce(value: string): string {
  return value.replace(/%[0-9a-fA-F]{2}/g, (match) => {
    const code = Number.parseInt(match.slice(1), 16)
    return String.fromCharCode(code)
  })
}

export function validatePath(path: string, root?: string): void {
  if (typeof path !== 'string' || path.length === 0) {
    throw new Error('Invalid path: must be a non-empty string')
  }

  const checkForm = (candidate: string): void => {
    // Block null bytes (can truncate paths in C APIs)
    if (candidate.includes('\0')) {
      throw new Error('Invalid path: contains null byte')
    }
    const segments = candidate.replace(/\\/g, '/').split('/')
    for (const segment of segments) {
      if (segment === '..') {
        throw new Error(`Path traversal detected: "${path}" contains a ".." segment`)
      }
    }
  }

  // Check raw, single-decoded, and double-decoded forms so literal `%`
  // filenames like `100% done.txt` work while `%2e%2e`, `%252e%252e`, and
  // `%00` / `%2500` are always rejected.
  checkForm(path)
  const decodedOnce = safeDecodePercentOnce(path)
  checkForm(decodedOnce)
  const decodedTwice = safeDecodePercentOnce(decodedOnce)
  checkForm(decodedTwice)

  if (root) {
    // Best-effort containment check (browser path-resolve is approximate).
    const baseAbs = root.endsWith('/') ? root : `${root}/`
    const resolved = decodedTwice.startsWith('/') ? decodedTwice : `${baseAbs}${decodedTwice}`
    if (!resolved.startsWith(baseAbs) && resolved !== root) {
      throw new Error(`Path escapes root: "${path}" not within "${root}"`)
    }
  }
}

/**
 * File system API implementation.
 * Uses the native Craft bridge for file operations when running in a Craft app,
 * with automatic fallback to Node.js APIs when running in a Node environment.
 *
 * @example
 * ```typescript
 * import { fs } from '@craft-native/api/fs'
 *
 * // Check if a file exists before reading
 * if (await fs.exists('/config.json')) {
 *   const config = JSON.parse(await fs.readFile('/config.json'))
 * }
 * ```
 */
export const fs: CraftFileSystemAPI = {
  async readFile(path: string): Promise<string> {
    validatePath(path)
    const native = getCraftFs()
    if (native?.readFile) return unwrapReadFileResult(await native.readFile(path))
    if (typeof window !== 'undefined' && (window as any).craft) {
      return unwrapReadFileResult(await callBridge<unknown>('fs.readFile', { path }))
    }
    const { readFile } = await import('node:fs/promises')
    return readFile(path, 'utf-8')
  },

  async writeFile(path: string, content: string): Promise<void> {
    validatePath(path)
    const native = getCraftFs()
    if (native?.writeFile) return native.writeFile(path, content)
    if (typeof window !== 'undefined' && (window as any).craft) {
      await callBridge('fs.writeFile', { path, data: content })
      return
    }
    const { writeFile } = await import('node:fs/promises')
    return writeFile(path, content, 'utf-8')
  },

  async readDir(path: string): Promise<string[]> {
    const entries = await readDirEntries(path)
    return entries.map(entry => entry.name)
  },

  async mkdir(path: string, options?: { recursive?: boolean }): Promise<void> {
    validatePath(path)
    const recursive = options?.recursive ?? true
    const native = getCraftFs()
    if (native?.mkdir) return native.mkdir(path, options)
    if (typeof window !== 'undefined' && (window as any).craft) {
      await callBridge('fs.mkdir', { path, recursive })
      return
    }
    const { mkdir } = await import('node:fs/promises')
    await mkdir(path, { recursive })
  },

  async remove(path: string): Promise<void> {
    validatePath(path)
    const native = getCraftFs()
    if (native) {
      if (typeof native.remove === 'function')
        return native.remove(path)
      if (typeof native.stat === 'function') {
        try {
          const info = await native.stat(path)
          if (info?.isDirectory && typeof native.rmdir === 'function') {
            await native.rmdir(path, { recursive: true })
            return
          }
        }
        catch {
          // Fall through to deleteFile when stat is unavailable or unsupported.
        }
      }
      if (typeof native.deleteFile === 'function') {
        await native.deleteFile(path)
        return
      }
      if (typeof native.rmdir === 'function') {
        await native.rmdir(path, { recursive: true })
        return
      }
    }
    if (typeof window !== 'undefined' && (window as any).craft) {
      await callBridge('fs.remove', { path })
      return
    }
    const { rm } = await import('node:fs/promises')
    return rm(path, { recursive: true, force: true })
  },

  async exists(path: string): Promise<boolean> {
    validatePath(path)
    const native = getCraftFs()
    if (native?.exists) return unwrapExistsResult(await native.exists(path))
    if (typeof window !== 'undefined' && (window as any).craft) {
      return unwrapExistsResult(await callBridge<boolean | { exists?: boolean }>('fs.exists', { path }))
    }
    const { access } = await import('node:fs/promises')
    try {
      await access(path)
      return true
    }
    catch {
      return false
    }
  },
}

/**
 * List directory entries along with whether each entry is a directory.
 * Always filters `.` and `..` segments defensively.
 */
export async function readDirEntries(path: string): Promise<DirEntry[]> {
  validatePath(path)
  const native = getCraftFs()
  if (native?.readDir) return unwrapDirEntries(await native.readDir(path))
  if (typeof window !== 'undefined' && (window as any).craft) {
    return unwrapDirEntries(await callBridge<unknown>('fs.readDir', { path }))
  }
  const { readdir } = await import('node:fs/promises')
  const dirents = await readdir(path, { withFileTypes: true })
  return dirents
    .filter(d => d.name !== '.' && d.name !== '..')
    .map(d => ({ name: d.name, isDirectory: d.isDirectory() }))
}

/**
 * Append UTF-8 text to an existing file (or create it if missing).
 */
export async function appendFile(path: string, content: string): Promise<void> {
  validatePath(path)
  const native = getCraftFs()
  if (native?.appendFile) return native.appendFile(path, content)
  if (typeof window !== 'undefined' && (window as any).craft) {
    await callBridge('fs.appendFile', { path, data: content })
    return
  }
  const { appendFile: nodeAppendFile } = await import('node:fs/promises')
  return nodeAppendFile(path, content, 'utf-8')
}

/**
 * Remove a directory (recursively by default).
 */
export async function rmdir(path: string, options: { recursive?: boolean } = {}): Promise<void> {
  validatePath(path)
  const recursive = options.recursive ?? true
  const native = getCraftFs()
  if (native?.rmdir) return native.rmdir(path, { recursive })
  if (typeof window !== 'undefined' && (window as any).craft) {
    await callBridge('fs.rmdir', { path, recursive })
    return
  }
  const { rm } = await import('node:fs/promises')
  return rm(path, { recursive, force: true })
}

/**
 * Read and parse a JSON file.
 */
export async function readJson<T = unknown>(path: string): Promise<T> {
  const raw = await fs.readFile(path)
  return JSON.parse(raw) as T
}

/**
 * Serialize a value as JSON and write it to disk.
 */
export async function writeJson(path: string, value: unknown, options: { spaces?: number } = {}): Promise<void> {
  const spaces = options.spaces ?? 2
  await fs.writeFile(path, `${JSON.stringify(value, null, spaces)}\n`)
}

/**
 * Return the current user's home directory path.
 */
export async function homeDir(): Promise<string> {
  const native = getCraftFs()
  if (native?.homeDir) return native.homeDir()
  if (typeof window !== 'undefined' && (window as any).craft) {
    const res = await callBridge<{ path?: string } | string>('fs.getHomeDir')
    return typeof res === 'string' ? res : (res?.path ?? '')
  }
  const { homedir } = await import('node:os')
  return homedir()
}

/**
 * Return the operating system temporary directory path.
 */
export async function tempDir(): Promise<string> {
  const native = getCraftFs()
  if (native?.tempDir) return native.tempDir()
  if (typeof window !== 'undefined' && (window as any).craft) {
    const res = await callBridge<{ path?: string } | string>('fs.getTempDir')
    return typeof res === 'string' ? res : (res?.path ?? '')
  }
  const { tmpdir } = await import('node:os')
  return tmpdir()
}

/**
 * Return the application data directory path for persistent local files.
 */
export async function appDataDir(): Promise<string> {
  const native = getCraftFs()
  if (native?.appDataDir) return native.appDataDir()
  if (typeof window !== 'undefined' && (window as any).craft) {
    const res = await callBridge<{ path?: string } | string>('fs.getAppDataDir')
    return typeof res === 'string' ? res : (res?.path ?? '')
  }
  const { homedir } = await import('node:os')
  return homedir()
}

/**
 * Read file as binary data (Uint8Array).
 * Use this for non-text files like images, PDFs, or other binary formats.
 */
export async function readBinaryFile(path: string): Promise<Uint8Array> {
  validatePath(path)
  const native = getCraftFs()
  if (typeof native?.readBinaryFile === 'function') {
    const res = await native.readBinaryFile(path)
    if (res instanceof Uint8Array) return res
    if (typeof res === 'string') return base64ToUint8(res)
    if (res && typeof res === 'object' && typeof res.data === 'string') return base64ToUint8(res.data)
    return new Uint8Array(0)
  }
  if (typeof window !== 'undefined' && (window as any).craft) {
    // Bridge response carries base64 — converts to Uint8Array on this side.
    // The previous shape `{ data: number[] }` ate ~5x the wire bytes per
    // byte and was JSON.stringify'd by the bridge envelope.
    const response = await callBridge<{ data: string } | string>('fs.readBinaryFile', { path })
    const b64 = typeof response === 'string' ? response : response.data
    return base64ToUint8(b64)
  }
  const { readFile } = await import('node:fs/promises')
  return readFile(path)
}

/**
 * Write binary data to a file.
 * Sends the bytes as base64 (with an `_binary: true` marker) so the wire
 * payload is ~33% overhead instead of the ~5x-10x overhead of JSON-encoded
 * `Array.from(uint8)`.
 */
export async function writeBinaryFile(path: string, data: Uint8Array): Promise<void> {
  validatePath(path)
  const native = getCraftFs()
  if (typeof native?.writeBinaryFile === 'function') {
    await native.writeBinaryFile(path, data)
    return
  }
  if (typeof window !== 'undefined' && (window as any).craft) {
    await callBridge('fs.writeBinaryFile', {
      path,
      _binary: true,
      data: uint8ToBase64(data),
    })
    return
  }
  const { writeFile } = await import('node:fs/promises')
  return writeFile(path, data)
}

/**
 * File statistics information.
 */
export interface FileStats {
  /** File size in bytes */
  size: number
  /** True if this is a regular file */
  isFile: boolean
  /** True if this is a directory */
  isDirectory: boolean
  /** Date when the file was last modified */
  modifiedAt: Date
  /** Date when the file was created */
  createdAt: Date
}

/**
 * Get file or directory statistics.
 */
export async function stat(path: string): Promise<FileStats> {
  validatePath(path)
  const native = getCraftFs()
  if (native?.stat) {
    const response = await native.stat(path)
    const modifiedMs = typeof response?.modifiedAt === 'number' ? response.modifiedAt : 0
    const createdMs = typeof response?.createdAt === 'number' ? response.createdAt : modifiedMs
    return {
      size: typeof response?.size === 'number' ? response.size : 0,
      isFile: Boolean(response?.isFile),
      isDirectory: Boolean(response?.isDirectory),
      modifiedAt: new Date(modifiedMs),
      createdAt: new Date(createdMs),
    }
  }
  if (typeof window !== 'undefined' && (window as any).craft) {
    const response = await callBridge<{
      size?: number
      isFile?: boolean
      isDirectory?: boolean
      modifiedAt?: number
      createdAt?: number
    }>('fs.stat', { path })
    const modifiedMs = typeof response?.modifiedAt === 'number' ? response.modifiedAt : 0
    const createdMs = typeof response?.createdAt === 'number' ? response.createdAt : modifiedMs
    return {
      size: typeof response?.size === 'number' ? response.size : 0,
      isFile: Boolean(response?.isFile),
      isDirectory: Boolean(response?.isDirectory),
      modifiedAt: new Date(modifiedMs),
      createdAt: new Date(createdMs),
    }
  }
  const { stat: nodeStat } = await import('node:fs/promises')
  const stats = await nodeStat(path)
  return {
    size: stats.size,
    isFile: stats.isFile(),
    isDirectory: stats.isDirectory(),
    modifiedAt: stats.mtime,
    createdAt: stats.birthtime,
  }
}

/**
 * Copy a file or directory to a new location.
 */
export async function copy(src: string, dest: string): Promise<void> {
  validatePath(src)
  validatePath(dest)
  const native = getCraftFs()
  if (native?.copy) {
    await native.copy(src, dest)
    return
  }
  if (typeof window !== 'undefined' && (window as any).craft) {
    await callBridge('fs.copy', { from: src, to: dest })
    return
  }
  // Node.js fallback. dereference: false stops a symlink under `src` from
  // tricking cp into writing files outside `dest`. verbatimSymlinks: true
  // keeps the link itself intact instead of resolving it relative to `dest`.
  const { cp } = await import('node:fs/promises')
  return cp(src, dest, {
    recursive: true,
    dereference: false,
    verbatimSymlinks: true,
  })
}

/**
 * Move or rename a file or directory.
 */
export async function move(src: string, dest: string): Promise<void> {
  validatePath(src)
  validatePath(dest)
  const native = getCraftFs()
  if (native?.move) {
    await native.move(src, dest)
    return
  }
  if (typeof window !== 'undefined' && (window as any).craft) {
    await callBridge('fs.move', { from: src, to: dest })
    return
  }
  const { rename } = await import('node:fs/promises')
  return rename(src, dest)
}

/**
 * Watch options. `recursive` recurses into subdirectories — supported by
 * the Craft bridge always, by Node.js's `fs.watch` only on macOS/Windows.
 * Linux falls back to a non-recursive watch and logs a one-time warning.
 */
export interface WatchOptions {
  recursive?: boolean
}

let _watchRecursiveWarned = false

/**
 * Test-only: clear the once-per-process recursive-watch warning flag so
 * tests that exercise the warning path can do so deterministically.
 */
export function _resetWatchWarningForTests(): void {
  _watchRecursiveWarned = false
}

/**
 * Watch a file or directory for changes.
 *
 * Returns a Promise that resolves with an unwatch function once the watcher
 * is fully initialized.
 *
 * Important: the returned unwatch function MUST be called when the watcher
 * is no longer needed. Forgotten watchers leak both the underlying OS handle
 * and the JS-side event listener.
 */
export async function watch(
  path: string,
  callback: (event: string, filename: string) => void,
  options: WatchOptions = {},
): Promise<() => void> {
  validatePath(path)
  const recursive = options.recursive ?? true

  // The desktop bridge's own watch: it names the watch, routes this watch's
  // `craft:fs:change` events to the callback, and unwatches by the same id.
  const native = getCraftFs()
  if (native?.watch) {
    const handle = await native.watch(path, event => callback(event.type, event.path), { recursive })
    return () => {
      void handle.unwatch()
    }
  }

  if (typeof window !== 'undefined' && (window as any).craft) {
    const watchId = typeof globalThis.crypto !== 'undefined' && 'randomUUID' in globalThis.crypto
      ? (globalThis.crypto as Crypto).randomUUID()
      : `${Date.now()}_${performance.now()}`
    await callBridge('fs.watch', { path, watchId, recursive })

    const handler = (event: CustomEvent) => {
      if (event.detail.watchId === watchId) {
        callback(event.detail.eventType, event.detail.filename)
      }
    }
    window.addEventListener('craft:fs:watch' as any, handler)

    return () => {
      window.removeEventListener('craft:fs:watch' as any, handler)
      void callBridge('fs.unwatch', { watchId })
    }
  }

  const nodeFs = await import('node:fs')
  const platform = typeof process !== 'undefined' ? process.platform : ''
  // node:fs.watch supports `recursive` on darwin/win32; on linux it's
  // ignored. Surface a single warning so callers aren't surprised.
  if (recursive && platform === 'linux' && !_watchRecursiveWarned) {
    _watchRecursiveWarned = true
    console.warn(
      '[Craft fs.watch] recursive watching is not supported by node:fs.watch on linux; '
      + 'only direct children of the path will fire events. Use the Craft bridge for true recursion.',
    )
  }
  const watcher = nodeFs.watch(
    path,
    { recursive: recursive && platform !== 'linux' },
    (event: string, filename: string | null) => {
      if (filename) callback(event, filename)
    },
  )
  return () => watcher.close()
}

export default fs
