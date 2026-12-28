/**
 * Craft Auto-Updater
 * Automatic updates with delta/differential update support
 */

import { createReadStream, createWriteStream, existsSync, mkdirSync, readFileSync, rmdirSync, statSync, unlinkSync, writeFileSync } from 'fs'
import { readFile } from 'fs/promises'
import { join, basename, dirname, delimiter, resolve } from 'path'
import { execFile, spawn } from 'child_process'
import { createHash } from 'crypto'
import { EventEmitter } from 'events'
import { promisify } from 'util'
import type { BundleTrustPolicy, BundleTrustResult } from './macos-bundle.js'
import {
  canReplaceBundle,
  clearQuarantine,
  extractBundle,
  readBundleIdentity,
  swapBundle,
  verifyBundleTrust,
} from './macos-bundle.js'
import { createTempDir, removeTempDir } from '../temp-dir.js'

const execFileAsync = promisify(execFile)

/**
 * How often download progress is reported, in milliseconds.
 *
 * Throttled by wallclock rather than per chunk: chunk size is the network's
 * business, not the UI's, and an event per chunk means a few hundred renders
 * of a bar that changes by a fraction of a percent each time.
 */
const PROGRESS_INTERVAL_MS = 100
const MANIFEST_FETCH_TIMEOUT_MS = 30_000
const DOWNLOAD_FETCH_TIMEOUT_MS = 10 * 60 * 1000
/** Hard ceiling on downloaded update archives (1 GiB). */
const MAX_DOWNLOAD_BYTES = 1024 * 1024 * 1024

// Types
export interface UpdateInfo {
  version: string
  releaseDate: string
  releaseNotes?: string
  mandatory?: boolean
  minVersion?: string
  platforms: {
    [platform: string]: PlatformUpdate
  }
}

export interface PlatformUpdate {
  url: string
  size: number
  sha256: string
  signature?: string
  delta?: DeltaUpdate[]
}

export interface DeltaUpdate {
  fromVersion: string
  url: string
  size: number
  sha256: string
}

export interface UpdaterConfig {
  /**
   * Manifest URL. Must be HTTPS in production (file:// is allowed for tests).
   * The constructor will throw on a plain `http://` URL.
   */
  updateUrl: string
  /** Normalize an alternate release feed before version checks and caching. */
  parseManifest?: (input: unknown) => UpdateInfo
  currentVersion: string
  appPath: string // Path to app bundle
  autoDownload?: boolean
  autoInstall?: boolean
  channel?: 'stable' | 'beta' | 'alpha'
  checkInterval?: number // ms
  /**
   * PEM-encoded public key (SPKI / RFC 5280) used to verify update bundle
   * signatures. Required by default unless `allowUnsignedUpdates: true` is
   * explicitly passed (intended for local tests or platforms where native OS
   * bundle trust verification handles signing exclusively).
   */
  publicKeyPem?: string
  /**
   * Explicit opt-out allowing updates without a manifest `publicKeyPem`.
   * Defaults to `false` (fail-closed).
   */
  allowUnsignedUpdates?: boolean
  /**
   * Explicit opt-in allowing `file:` URLs for manifest downloads and test
   * fixtures. Defaults to `false` (HTTPS only on download URLs).
   */
  allowFileUrls?: boolean
  /**
   * Signature scheme used to sign manifest entries. Defaults to `'ed25519'`.
   * Must match how the build pipeline produced `PlatformUpdate.signature`.
   */
  signatureAlgorithm?: 'ed25519' | 'rsa-sha256'
  /**
   * What macOS itself has to say about the bundle before it is installed.
   *
   * This is a different question from the manifest's SHA-256, and a stronger
   * one. The hash proves the download matches what the manifest asked for;
   * whoever can rewrite the manifest can rewrite the hash with it. `codesign`
   * and `spctl` ask whether Apple and *your* Developer ID account vouch for
   * these bytes, which nobody can forge by controlling a JSON file.
   *
   * Pin `teamId` to your team. An updater that only checks notarization
   * accepts a bundle from any Apple developer account in the world.
   *
   * Ignored off macOS.
   */
  /**
   * Where to keep the downloaded archive until it is installed.
   *
   * Defaults to a per-app directory under the OS temp directory. Set it to
   * keep partial downloads somewhere that survives a reboot.
   */
  downloadDir?: string
  macos?: BundleTrustPolicy
  /**
   * How to start the new copy after an install, replacing `open -n <app>`.
   *
   * Needed wherever the process running the updater is not the process the
   * user launched — an agent behind a window, a helper started by a launcher.
   * Killing that one and opening the bundle relaunches a child while the real
   * app carries on, so the host has to say what "restart" means for it.
   */
  relaunch?: (appPath: string) => void | Promise<void>
}

/** Background policy; the host keeps preferences in its own native model. */
export interface AutoCheckOptions {
  enabled?: () => boolean | Promise<boolean>
  /** Delay the first check without delaying manual checks. Defaults to zero. */
  initialDelay?: number
  /** How often to re-read enabled while a check is not due. Defaults to a minute. */
  policyInterval?: number
  /** Download in the background, independently of manual check behavior. */
  autoDownload?: boolean
}

export interface CheckForUpdatesOptions {
  autoDownload?: boolean
}

export interface UpdateProgress {
  phase: 'checking' | 'downloading' | 'extracting' | 'installing' | 'done' | 'error'
  percent: number
  bytesDownloaded?: number
  bytesTotal?: number
  speed?: number // bytes/sec
}

export type UpdaterEvent =
  | 'checking-for-update'
  | 'update-available'
  | 'update-not-available'
  | 'download-progress'
  | 'update-downloaded'
  | 'update-installed'
  | 'before-quit-for-update'
  | 'error'

/**
 * Run `find <root> -name <pattern> -type <kind> -print0` and return the
 * first match. Splitting on `\0` is required because macOS/Linux paths
 * can legally contain newlines — splitting on `\n` (the previous
 * implementation) corrupted those paths. Returns `''` when no match.
 */
// eslint-disable-next-line pickier/no-unused-vars
async function findFirstByName(root: string, namePattern: string, kind: 'd' | 'f'): Promise<string> {
  const { stdout } = await execFileAsync('find', [root, '-name', namePattern, '-type', kind, '-print0'])
  const nullByte = String.fromCharCode(0)
  const parts = stdout.split(nullByte).filter(s => s.length > 0)
  return parts[0] ?? ''
}

function validateDownloadUrl(rawUrl: string, allowFileUrls: boolean): URL {
  let parsed: URL
  try {
    parsed = new URL(rawUrl)
  }
  catch {
    throw new Error(`Updater: invalid download URL: ${JSON.stringify(rawUrl)}`)
  }
  if (parsed.protocol === 'https:') return parsed
  if (allowFileUrls && parsed.protocol === 'file:') return parsed
  throw new Error(
    `Updater: download URL must use https:// (got: ${parsed.protocol} in ${rawUrl})`,
  )
}

function safeFileNameFromUrl(parsed: URL, fallback: string = 'update.bin'): string {
  let raw: string
  try {
    raw = basename(decodeURIComponent(parsed.pathname))
  }
  catch {
    raw = basename(parsed.pathname)
  }
  if (!raw || raw === '.' || raw === '..' || raw.includes('/') || raw.includes('\\') || raw.includes('\0')) {
    return fallback
  }
  return raw
}

/**
 * A file no installer here understands. Returning quietly instead would report
 * the update as done, delete it and restart the version already installed.
 */
function unsupportedUpdateFile(downloadPath: string, supported: string[]): Error {
  return new Error(`Updater: cannot install ${basename(downloadPath)}. Supported on this platform: ${supported.join(', ')}`)
}

/**
 * Inspect a `.tar.gz` archive before extraction to block Tar-Slip path
 * traversal, absolute paths, and symlinks/hardlinks escaping `targetDir`.
 */
async function assertSafeTarArchive(archivePath: string, targetDir: string): Promise<void> {
  const { stdout: listOut } = await execFileAsync('tar', ['-tzf', archivePath])
  const resolvedRoot = resolve(targetDir)
  const rootPrefix = resolvedRoot.endsWith('/') ? resolvedRoot : `${resolvedRoot}/`

  for (const rawEntry of listOut.split(/\r?\n/)) {
    if (!rawEntry) continue
    if (rawEntry.includes('\0')) {
      throw new Error(`Updater: refused tar archive entry containing NUL byte`)
    }
    const normalized = rawEntry.replace(/\\/g, '/')
    if (normalized.startsWith('/') || /^[a-zA-Z]:/.test(normalized)) {
      throw new Error(`Updater: refused tar archive with absolute path entry: ${rawEntry}`)
    }
    const segments = normalized.split('/')
    if (segments.includes('..')) {
      throw new Error(`Updater: refused tar archive with path traversal entry: ${rawEntry}`)
    }
    const resolvedEntry = resolve(resolvedRoot, normalized)
    if (resolvedEntry !== resolvedRoot && !resolvedEntry.startsWith(rootPrefix)) {
      throw new Error(`Updater: refused tar archive entry escaping destination: ${rawEntry}`)
    }
  }

  // Also check verbose listing for symlinks (`l`) or hardlinks (`h`) escaping targetDir.
  const { stdout: verboseOut } = await execFileAsync('tar', ['-tvzf', archivePath])
  for (const line of verboseOut.split(/\r?\n/)) {
    if (!line) continue
    const kind = line[0]
    if (kind === 'l' || kind === 'h') {
      const arrowIdx = line.indexOf(' -> ')
      const linkIdx = arrowIdx >= 0 ? arrowIdx + 4 : line.indexOf(' link to ') + 9
      if (arrowIdx >= 0 || line.includes(' link to ')) {
        const target = line.slice(linkIdx).trim()
        const normalizedTarget = target.replace(/\\/g, '/')
        if (
          normalizedTarget.startsWith('/')
          || /^[a-zA-Z]:/.test(normalizedTarget)
          || normalizedTarget.split('/').includes('..')
        ) {
          throw new Error(`Updater: refused tar archive with unsafe link target: ${target}`)
        }
      }
    }
  }
}

/**
 * Compare two SemVer strings (`a` vs `b`), returning `-1`, `0`, or `1`.
 * Handles optional leading `v`, build metadata (`+...`, ignored per SemVer 2.0.0),
 * and pre-release identifiers (`1.2.3-beta.1` < `1.2.3`, numeric ids compared numerically).
 */
export function compareSemver(a: string, b: string): -1 | 0 | 1 {
  const parse = (raw: string): { core: number[]; prerelease: string[] } => {
    const cleaned = raw.trim().replace(/^v/i, '').split('+', 1)[0] ?? ''
    const dashIdx = cleaned.indexOf('-')
    const coreStr = dashIdx >= 0 ? cleaned.slice(0, dashIdx) : cleaned
    const preStr = dashIdx >= 0 ? cleaned.slice(dashIdx + 1) : ''
    const core = coreStr.split('.').map(part => Number.parseInt(part, 10) || 0)
    const prerelease = preStr ? preStr.split('.') : []
    return { core, prerelease }
  }

  const parsedA = parse(a)
  const parsedB = parse(b)
  const coreLen = Math.max(parsedA.core.length, parsedB.core.length)
  for (let i = 0; i < coreLen; i++) {
    const numA = parsedA.core[i] ?? 0
    const numB = parsedB.core[i] ?? 0
    if (numA > numB) return 1
    if (numA < numB) return -1
  }

  const preA = parsedA.prerelease
  const preB = parsedB.prerelease
  if (preA.length === 0 && preB.length === 0) return 0
  // A release without pre-release identifiers has higher precedence than a pre-release.
  if (preA.length === 0) return 1
  if (preB.length === 0) return -1

  const isNumeric = (id: string): boolean => /^\d+$/.test(id)
  const preLen = Math.max(preA.length, preB.length)
  for (let i = 0; i < preLen; i++) {
    const idA = preA[i]
    const idB = preB[i]
    if (idA === undefined) return -1
    if (idB === undefined) return 1
    if (idA === idB) continue

    const numA = isNumeric(idA)
    const numB = isNumeric(idB)
    if (numA && numB) {
      const nA = Number(idA)
      const nB = Number(idB)
      if (nA !== nB) return nA > nB ? 1 : -1
    }
    else if (numA && !numB) {
      return -1
    }
    else if (!numA && numB) {
      return 1
    }
    else {
      return idA > idB ? 1 : -1
    }
  }
  return 0
}

/**
 * Inspect a `.zip` archive's Central Directory before extraction to block
 * Zip-Slip path traversal, absolute paths, drive letters, and symlinks.
 */
export async function assertSafeZipArchive(archivePath: string, targetDir: string): Promise<void> {
  const buf = await readFile(archivePath)
  const minEocdSize = 22
  if (buf.length < minEocdSize) {
    throw new Error('Updater: refused invalid or truncated zip archive')
  }

  // Locate End of Central Directory record (signature 0x06054b50) within the last 65557 bytes.
  // Verify that the EOCD comment length accounts for the exact remainder of the file so a
  // forged EOCD signature embedded inside a ZIP comment cannot spoof the central directory.
  const searchStart = Math.max(0, buf.length - 65557)
  const view = new DataView(buf.buffer, buf.byteOffset, buf.byteLength)
  let eocdOffset = -1
  for (let i = buf.length - minEocdSize; i >= searchStart; i--) {
    if (view.getUint32(i, true) === 0x06054B50) {
      const commentLen = view.getUint16(i + 20, true)
      if (i + minEocdSize + commentLen === buf.length) {
        eocdOffset = i
        break
      }
    }
  }
  if (eocdOffset === -1 || eocdOffset + minEocdSize + view.getUint16(eocdOffset + 20, true) !== buf.length) {
    throw new Error('Updater: refused zip archive missing valid central directory')
  }

  const totalEntries = buf.readUInt16LE(eocdOffset + 10)
  const cdSize = buf.readUInt32LE(eocdOffset + 12)
  const cdOffset = buf.readUInt32LE(eocdOffset + 16)
  if (cdOffset + cdSize > buf.length) {
    throw new Error('Updater: refused zip archive with out-of-bounds central directory')
  }

  const resolvedRoot = resolve(targetDir)
  const rootPrefix = resolvedRoot.endsWith('/') || resolvedRoot.endsWith('\\')
    ? resolvedRoot
    : `${resolvedRoot}${process.platform === 'win32' ? '\\' : '/'}`

  let offset = cdOffset
  for (let idx = 0; idx < totalEntries; idx++) {
    if (offset + 46 > buf.length || buf.readUInt32LE(offset) !== 0x02014B50) {
      throw new Error('Updater: refused zip archive with corrupt central directory entry')
    }
    const versionMadeBy = buf.readUInt16LE(offset + 4)
    const nameLen = buf.readUInt16LE(offset + 28)
    const extraLen = buf.readUInt16LE(offset + 30)
    const commentLen = buf.readUInt16LE(offset + 32)
    const extAttrs = buf.readUInt32LE(offset + 38)
    const nameStart = offset + 46
    const nameEnd = nameStart + nameLen
    if (nameEnd > buf.length) {
      throw new Error('Updater: refused zip archive with truncated entry name')
    }

    const rawEntry = buf.subarray(nameStart, nameEnd).toString('utf8')
    // Unix symlinks store S_IFLNK (0o120000) in the upper 16 bits of external attributes.
    const madeByUnix = (versionMadeBy >>> 8) === 3
    const unixMode = (extAttrs >>> 16) & 0o170000
    if (madeByUnix && unixMode === 0o120000) {
      throw new Error(`Updater: refused zip archive containing symlink entry: ${rawEntry}`)
    }

    if (rawEntry.includes('\0')) {
      throw new Error('Updater: refused zip archive entry containing NUL byte')
    }
    const normalized = rawEntry.replace(/\\/g, '/')
    if (normalized.startsWith('/') || /^[a-zA-Z]:/.test(normalized)) {
      throw new Error(`Updater: refused zip archive with absolute path entry: ${rawEntry}`)
    }
    if (normalized.split('/').includes('..')) {
      throw new Error(`Updater: refused zip archive with path traversal entry: ${rawEntry}`)
    }
    const resolvedEntry = resolve(resolvedRoot, normalized)
    if (resolvedEntry !== resolvedRoot && !resolvedEntry.startsWith(rootPrefix)) {
      throw new Error(`Updater: refused zip archive entry escaping destination: ${rawEntry}`)
    }

    offset = nameEnd + extraLen + commentLen
  }
}

// Auto Updater
export class AutoUpdater extends EventEmitter {
  private config: UpdaterConfig
  private updateInfo: UpdateInfo | null = null
  private downloadPath: string | null = null
  private verifiedDownloadPath: string | null = null
  private managedDownloadDir: string | null = null
  private checkTimer: ReturnType<typeof setTimeout> | null = null
  private autoCheckGeneration = 0
  private autoCheckRunning = false
  private checking: Promise<UpdateInfo | null> | null = null
  private downloading: Promise<string | null> | null = null
  // Conditional-GET cache so repeat checks against the manifest server
  // return 304 instead of a full body. Cleared when the URL changes.
  private cachedEtag: string | null = null
  private cachedLastModified: string | null = null
  private cachedManifest: UpdateInfo | null = null
  private lastError: Error | null = null

  private emitError(error: unknown): void {
    this.lastError = error instanceof Error ? error : new Error(String(error))
    if (this.listenerCount('error') > 0) this.emit('error', error)
    else console.error('[Updater]', error)
  }

  /**
   * Where the downloaded archive is kept until it is installed.
   *
   * The OS temp directory, not a hidden folder beside the app. The original
   * `<appPath>/../.craft-updates` put a 40 MB disk image inside the user's
   * Applications folder, and left the directory behind afterwards; it bought
   * nothing, because the bundle is unpacked to a staging directory before the
   * swap anyway, so the download never has to be on the destination volume.
   */
  private downloadDir(): string {
    if (this.config.downloadDir)
      return this.config.downloadDir
    if (!this.managedDownloadDir) {
      this.managedDownloadDir = createTempDir('craft-update-')
    }
    return this.managedDownloadDir
  }

  /**
   * The failure from the most recent check or download, or null.
   *
   * `checkForUpdates` returns null for two very different outcomes — there is
   * no newer version, and we could not find out. A caller that cannot tell
   * them apart reports "you are up to date" to a user whose network is down,
   * which is the one wrong answer an update check can give: it is confident,
   * it is false, and it stops them looking further.
   *
   * Cleared at the start of each attempt, so it always describes the last one.
   */
  getLastError(): Error | null {
    return this.lastError
  }

  constructor(config: UpdaterConfig) {
    super()

    // Refuse insecure manifest URLs at construction time so a typo can't
    // ship an HTTP-fetched manifest (which would defeat the signature
    // scheme by letting MITM rewrite it). file:// is allowed for tests.
    const url = config.updateUrl
    if (typeof url !== 'string' || url.length === 0) {
      throw new Error('Updater: updateUrl is required')
    }
    if (!/^(?:https:|file:)\/\//i.test(url)) {
      throw new Error(`Updater: updateUrl must use https:// (got: ${url})`)
    }
    if (!config.publicKeyPem && config.allowUnsignedUpdates !== true) {
      throw new Error(
        'Updater: publicKeyPem is required to verify update signatures. '
        + 'Provide a PEM public key or explicitly opt out with `allowUnsignedUpdates: true`.',
      )
    }

    this.config = {
      autoDownload: true,
      autoInstall: false,
      channel: 'stable',
      checkInterval: 60 * 60 * 1000, // 1 hour
      ...config,
    }
  }

  /** Start one background lifecycle. Repeated starts are idempotent. Never installs by default. */
  startAutoCheck(options: AutoCheckOptions = {}): void {
    if (this.autoCheckRunning) return
    const initialDelay = options.initialDelay ?? 0
    const policyInterval = options.policyInterval ?? 60_000
    const interval = this.config.checkInterval ?? 3_600_000
    if (!Number.isFinite(initialDelay) || initialDelay < 0
      || !Number.isFinite(policyInterval) || policyInterval <= 0
      || !Number.isFinite(interval) || interval < 0)
      throw new Error('Updater: automatic check intervals must be finite and non-negative, with a positive policyInterval')
    this.autoCheckRunning = true
    const generation = ++this.autoCheckGeneration
    const active = () => this.autoCheckRunning && generation === this.autoCheckGeneration
    const enabled = async () => active() && (await options.enabled?.() ?? true) && active()
    let nextCheck = Date.now() + initialDelay
    const schedule = (delay: number) => {
      if (!active()) return
      this.checkTimer = setTimeout(() => { void tick() }, delay)
      this.checkTimer.unref?.()
    }
    const tick = async () => {
      try {
        if (await enabled() && Date.now() >= nextCheck && !(this.verifiedDownloadPath && existsSync(this.verifiedDownloadPath)) && !this.checking && !this.downloading) {
          // Schedule from the attempt, including failures, to avoid retry storms.
          nextCheck = interval === 0 ? Infinity : Date.now() + interval
          const update = await this.checkForUpdates({ autoDownload: false })
          if (update && !this.lastError && (options.autoDownload ?? this.config.autoDownload) && await enabled())
            await this.downloadUpdate()
        }
      }
      catch (error) { if (active()) this.emitError(error) }
      finally {
        if (active() && (interval !== 0 || nextCheck !== Infinity))
          schedule(Math.min(policyInterval, nextCheck > Date.now() ? nextCheck - Date.now() : policyInterval))
      }
    }
    schedule(initialDelay)
  }

  /** Stop timers and invalidate policy reads already in flight. Downloads already started may finish. */
  stopAutoCheck(): void {
    this.autoCheckRunning = false
    this.autoCheckGeneration++
    if (this.checkTimer) clearTimeout(this.checkTimer)
    this.checkTimer = null
  }

  /** Concurrent manual and background callers share one manifest request. */
  checkForUpdates(options: CheckForUpdatesOptions = {}): Promise<UpdateInfo | null> {
    if (!this.checking && this.downloading) return this.downloading.then(() => this.checkForUpdates(options))
    if (!this.checking) {
      this.checking = this.performCheck(options.autoDownload ?? this.config.autoDownload ?? true)
        .finally(() => { this.checking = null })
    }
    return this.checking
  }

  private async performCheck(autoDownload: boolean): Promise<UpdateInfo | null> {
    this.emit('checking-for-update')
    this.lastError = null

    try {
      const platform = this.getPlatform()
      const checkUrl = new URL(this.config.updateUrl)
      checkUrl.searchParams.set('v', this.config.currentVersion)
      if (this.config.channel) checkUrl.searchParams.set('channel', this.config.channel)
      checkUrl.searchParams.set('platform', platform)
      const url = checkUrl.href

      const headers: Record<string, string> = {}
      if (this.cachedEtag) headers['If-None-Match'] = this.cachedEtag
      if (this.cachedLastModified) headers['If-Modified-Since'] = this.cachedLastModified

      const response = await fetch(url, {
        headers,
        signal: AbortSignal.timeout(MANIFEST_FETCH_TIMEOUT_MS),
      })

      if (response.redirected && response.url) {
        const allowFileForCheck = this.config.allowFileUrls === true || checkUrl.protocol === 'file:'
        validateDownloadUrl(response.url, allowFileForCheck)
      }

      // 304 Not Modified — reuse the prior manifest. If the cached entry
      // already announces a newer version that the user hasn't acted on
      // yet (e.g. they dismissed the banner), re-emit `update-available`
      // so dismissed-but-still-relevant updates resurface on the next
      // poll instead of becoming silently invisible after the first 200.
      if (response.status === 304 && this.cachedManifest) {
        if (this.isNewerVersion(this.cachedManifest.version, this.config.currentVersion)) {
          this.updateInfo = this.cachedManifest
          this.emit('update-available', this.cachedManifest)
          // A cached manifest says nothing about whether its archive arrived.
          // Retry the normal download path after a failed or interrupted fetch.
          if (autoDownload) {
            await this.downloadUpdate()
          }
          return this.cachedManifest
        }
        this.emit('update-not-available')
        return null
      }

      if (!response.ok) {
        throw new Error(`HTTP ${response.status}`)
      }

      const input: unknown = await response.json()
      const updateInfo = this.config.parseManifest ? this.config.parseManifest(input) : input as UpdateInfo
      // Capture validators for the next check. response.headers.get is
      // case-insensitive per the Fetch spec.
      this.cachedEtag = response.headers.get('etag') || null
      this.cachedLastModified = response.headers.get('last-modified') || null
      this.cachedManifest = updateInfo

      if (this.isNewerVersion(updateInfo.version, this.config.currentVersion)) {
        // Check minimum version requirement
        if (updateInfo.minVersion && this.isNewerVersion(updateInfo.minVersion, this.config.currentVersion)) {
          console.log(`Update requires minimum version ${updateInfo.minVersion}`)
        }

        if (this.updateInfo?.version !== updateInfo.version) {
          this.downloadPath = null
          this.verifiedDownloadPath = null
        }
        this.updateInfo = updateInfo
        this.emit('update-available', updateInfo)

        if (autoDownload) {
          await this.downloadUpdate()
        }

        return updateInfo
      }
else {
        this.emit('update-not-available')
        return null
      }
    }
catch (error) {
      this.emitError(error)
      return null
    }
  }

  /**
   * Download the update
   */
  downloadUpdate(): Promise<string | null> {
    if (this.downloading) return this.downloading
    if (this.verifiedDownloadPath && existsSync(this.verifiedDownloadPath)) return Promise.resolve(this.verifiedDownloadPath)
    if (!this.downloading) {
      this.downloading = this.performDownload().finally(() => { this.downloading = null })
    }
    return this.downloading
  }

  private async performDownload(): Promise<string | null> {
    if (!this.updateInfo) {
      throw new Error('No update available')
    }

    this.lastError = null

    const platform = this.getPlatform()
    const platformUpdate = this.updateInfo.platforms[platform]

    if (!platformUpdate) {
      throw new Error(`No update available for platform: ${platform}`)
    }

    // Check for delta update.
    //
    // Only if the machine can actually apply one. `bspatch` and `xdelta3` are
    // neither installed on macOS nor present on a stock Linux, so a manifest
    // that offers a delta used to send the app down a path that downloaded a
    // patch, failed to apply it, and reported an update failure — when the
    // full bundle it should have fetched was sitting in the same manifest.
    const deltaUpdate = DeltaGenerator.isSupported()
      ? platformUpdate.delta?.find(d => d.fromVersion === this.config.currentVersion)
      : undefined

    const allowFileUrls = this.config.allowFileUrls === true
    const parsedPlatformUrl = validateDownloadUrl(platformUpdate.url, allowFileUrls)
    const parsedDownloadUrl = deltaUpdate
      ? validateDownloadUrl(deltaUpdate.url, allowFileUrls)
      : parsedPlatformUrl
    const url = parsedDownloadUrl.href
    const expectedSize = deltaUpdate?.size || platformUpdate.size
    const expectedHash = deltaUpdate?.sha256 || platformUpdate.sha256

    const downloadDir = this.downloadDir()
    mkdirSync(downloadDir, { recursive: true, mode: 0o700 })

    const fileName = safeFileNameFromUrl(parsedDownloadUrl)
    this.downloadPath = join(downloadDir, fileName)

    // Download with progress, timeout, and strict byte ceiling.
    const maxAllowedBytes = expectedSize > 0
      ? Math.min(expectedSize, MAX_DOWNLOAD_BYTES)
      : MAX_DOWNLOAD_BYTES

    try {
      const response = await fetch(url, {
        signal: AbortSignal.timeout(DOWNLOAD_FETCH_TIMEOUT_MS),
      })
      if (response.redirected && response.url) {
        try {
          validateDownloadUrl(response.url, allowFileUrls)
        }
        catch (err) {
          await response.body?.cancel?.().catch(() => {})
          throw err
        }
      }
      if (!response.ok) {
        throw new Error(`Download failed: HTTP ${response.status}`)
      }

      const contentLength = parseInt(response.headers.get('content-length') || '0', 10)
      if (contentLength > maxAllowedBytes) {
        await response.body?.cancel?.().catch(() => {})
        throw new Error(`Download exceeds maximum allowed size (${contentLength} > ${maxAllowedBytes} bytes)`)
      }
      const total = contentLength || expectedSize

      let downloaded = 0
      const startTime = Date.now()

      const fileStream = createWriteStream(this.downloadPath)
      const reader = response.body?.getReader()

      if (!reader) {
        fileStream.destroy()
        throw new Error('Failed to get response reader')
      }

      // Hash as the bytes go past, rather than reading the file back
      // afterwards. On a 40 MB bundle the second pass is another 40 MB off
      // disk to learn something every byte already went through this process
      // to tell us.
      const digest = createHash('sha256')
      let lastProgressAt = 0

      try {
        while (true) {
          const { done, value } = await reader.read()

          if (done) break

          downloaded += value.length
          if (downloaded > maxAllowedBytes) {
            await reader.cancel().catch(() => {})
            throw new Error(`Download exceeded maximum allowed size (${downloaded} > ${maxAllowedBytes} bytes)`)
          }

          digest.update(value)

          // `write` returning false means the kernel buffer is full and Node is
          // queueing in memory. Ignoring it holds the whole download in RAM on
          // any connection faster than the disk — which is most of them.
          if (!fileStream.write(value)) {
            await new Promise<void>((resolve, reject) => {
              const onDrain = (): void => { fileStream.off('error', onError); resolve() }
              const onError = (error: Error): void => { fileStream.off('drain', onDrain); reject(error) }
              fileStream.once('drain', onDrain)
              fileStream.once('error', onError)
            })
          }

          // Throttled by wallclock: a 40 MB download arrives in ~600 chunks,
          // and an event per chunk is 600 renders of a progress bar nobody can
          // read that fast.
          const now = Date.now()
          if (now - lastProgressAt >= PROGRESS_INTERVAL_MS || downloaded === total) {
            lastProgressAt = now
            const elapsed = (now - startTime) / 1000
            const speed = elapsed > 0 ? downloaded / elapsed : 0

            const progress: UpdateProgress = {
              phase: 'downloading',
              percent: total > 0 ? Math.round((downloaded / total) * 100) : 0,
              bytesDownloaded: downloaded,
              bytesTotal: total,
              speed,
            }

            this.emit('download-progress', progress)
          }
        }
      }
      catch (streamErr) {
        fileStream.destroy()
        try { unlinkSync(this.downloadPath) } catch { /* best effort */ }
        throw streamErr
      }

      fileStream.end()
      await new Promise<void>((resolve, reject) => {
        fileStream.once('finish', resolve)
        fileStream.once('error', reject)
      })

      // Verify hash
      const hash = digest.digest('hex')
      if (hash !== expectedHash) {
        unlinkSync(this.downloadPath)
        throw new Error('Download verification failed: hash mismatch')
      }

      // A delta is a patch, not an installable bundle. Reconstruct the full
      // update first, then verify it against the full manifest entry.
      if (deltaUpdate) {
        if (!statSync(this.config.appPath).isFile()) {
          throw new Error('Delta updates require appPath to point to the installed bundle file')
        }
        const patchPath = this.downloadPath
        const reconstructedPath = join(downloadDir, `reconstructed-${safeFileNameFromUrl(parsedPlatformUrl)}`)
        await DeltaGenerator.apply(this.config.appPath, patchPath, reconstructedPath)
        const reconstructedHash = await this.computeFileHash(reconstructedPath)
        if (reconstructedHash !== platformUpdate.sha256) {
          try { unlinkSync(reconstructedPath) } catch { /* best effort */ }
          throw new Error('Delta reconstruction failed: full bundle hash mismatch')
        }
        unlinkSync(patchPath)
        this.downloadPath = reconstructedPath
      }

      // When a public key is configured, every update MUST carry a
      // signature — otherwise an attacker who controlled the manifest could
      // publish unsigned updates and bypass verification entirely.
      if (this.config.publicKeyPem && !platformUpdate.signature) {
        unlinkSync(this.downloadPath)
        throw new Error(
          'Updater: publicKeyPem is configured but the manifest entry has no signature. '
          + 'Refusing to install unsigned update.',
        )
      }

      // Verify signature if available
      if (platformUpdate.signature) {
        const valid = await this.verifySignature(this.downloadPath, platformUpdate.signature)
        if (!valid) {
          unlinkSync(this.downloadPath)
          throw new Error('Download verification failed: invalid signature')
        }
      }

      this.verifiedDownloadPath = this.downloadPath
      this.emit('update-downloaded', {
        path: this.downloadPath,
        version: this.updateInfo.version,
        isDelta: !!deltaUpdate,
      })

      if (this.config.autoInstall) {
        await this.installUpdate()
      }

      return this.downloadPath
    }
catch (error) {
      this.emitError(error)
      return null
    }
  }

  /**
   * Install the downloaded update.
   *
   * Re-verifies SHA-256 (and signature, if a public key is configured)
   * against the manifest entry immediately before invoking the privileged
   * installer. This is belt-and-suspenders insurance: `download()` already
   * verifies, but `installUpdate()` is a public method, the file lives on
   * disk between download and install, and a privileged installer
   * touching attacker-tampered bytes is the kind of mistake that turns
   * into a CVE.
   */
  async installUpdate(restartAfter = true): Promise<void> {
    if (!this.downloadPath || !existsSync(this.downloadPath)) {
      throw new Error('No update downloaded')
    }

    if (this.updateInfo) {
      const platform = this.getPlatform()
      const platformUpdate = this.updateInfo.platforms[platform]
      if (platformUpdate) {
        const hash = await this.computeFileHash(this.downloadPath)
        if (hash !== platformUpdate.sha256) {
          // Treat the local copy as compromised — drop it so a retry
          // forces a fresh download from the manifest URL.
          try { unlinkSync(this.downloadPath) } catch { /* best effort */ }
          throw new Error(
            `Updater.installUpdate: pre-install hash mismatch on ${this.downloadPath}. `
            + 'The downloaded bundle changed between download and install — refusing to run installer.',
          )
        }
        if (this.config.publicKeyPem && !platformUpdate.signature) {
          throw new Error(
            'Updater.installUpdate: publicKeyPem is configured but manifest has no signature. '
            + 'Refusing to install unsigned update.',
          )
        }
        if (platformUpdate.signature) {
          const valid = await this.verifySignature(this.downloadPath, platformUpdate.signature)
          if (!valid) {
            try { unlinkSync(this.downloadPath) } catch { /* best effort */ }
            throw new Error('Updater.installUpdate: invalid signature on downloaded bundle')
          }
        }
      }
    }

    this.emit('before-quit-for-update')

    const platform = this.getPlatform()

    // Extract/install update
    const progress: UpdateProgress = { phase: 'installing', percent: 0 }
    this.emit('download-progress', progress)

    try {
      let detachedInstaller = false
      switch (platform) {
        case 'darwin':
          await this.installMacOSUpdate()
          break
        case 'win32':
          detachedInstaller = await this.installWindowsUpdate()
          break
        case 'linux':
          await this.installLinuxUpdate()
          break
      }

      // Detached Windows installers (.exe / .msi) read the downloaded file
      // asynchronously after we return; deleting it immediately causes a race
      // where the installer fails to open or corrupts the installation.
      if (!detachedInstaller) {
        // Clean up download
        if (this.downloadPath && existsSync(this.downloadPath)) {
          unlinkSync(this.downloadPath)
        }

        // …and the directory it was in, so a successful update leaves no trace.
        if (this.managedDownloadDir) {
          removeTempDir(this.managedDownloadDir)
          this.managedDownloadDir = null
        }
        else if (this.config.downloadDir) {
          // `rmdirSync` rather than a recursive remove, deliberately: it fails on a
          // non-empty directory, so a caller who pointed `downloadDir` at somewhere
          // of their own keeps whatever else they had in it.
          try { rmdirSync(this.config.downloadDir) }
          catch { /* not empty, or not ours to remove */ }
        }
      }

      progress.phase = 'done'
      progress.percent = 100
      this.emit('download-progress', progress)

      if (restartAfter) {
        await this.restartApp()
      }
    }
catch (error) {
      progress.phase = 'error'
      this.emitError(error)
      throw error
    }
  }

  /**
   * Replace the installed bundle on macOS.
   *
   * The order is the point. Unpack to a staging directory, ask macOS whether
   * it trusts what came out, and only then touch the app the user launches —
   * so a bundle that fails verification costs a download and nothing else.
   *
   * The previous implementation deleted the installed app and then copied the
   * new one over its path with `fs.cpSync`. That is two separate faults: an
   * interruption anywhere in the copy leaves no app at all, and `cpSync` does
   * not preserve the extended attributes a code signature covers, so even a
   * clean run produced a bundle that failed `codesign --verify`.
   */
  private async installMacOSUpdate(): Promise<void> {
    const downloadPath = this.downloadPath!
    const appPath = this.config.appPath

    // A `.pkg` is an installer, not a bundle: it decides where its payload
    // goes and needs root to put it there. Nothing below applies to it.
    if (downloadPath.endsWith('.pkg')) {
      await this.installMacOSPackage(downloadPath)
      return
    }

    if (!canReplaceBundle(appPath)) {
      throw new Error(
        `Cannot replace ${appPath}: ${dirname(appPath)} is not writable by this user. `
        + 'Install the update manually, or move the app somewhere you own.',
      )
    }

    const staged = await extractBundle(downloadPath)

    try {
      const trust = await this.assertBundleTrusted(staged.appPath)

      // Only now, with the signature and Gatekeeper both satisfied, is it
      // right to drop the flag that would have made macOS ask the user the
      // same question on first launch.
      await clearQuarantine(staged.appPath)

      const { previousPath } = await swapBundle(staged.appPath, appPath)
      this.emit('update-installed', {
        path: appPath,
        version: this.updateInfo?.version,
        identity: trust.identity,
        leftoverPath: previousPath,
      })
    }
    finally {
      // `swapBundle` renames the staged bundle out of here on success, so this
      // is either cleaning up a failure or removing an empty directory.
      // Never throws: a temp directory we could not remove is not worth
      // failing an update over.
      removeTempDir(staged.stagingDir)
    }
  }

  /**
   * Verify a staged bundle against the configured macOS trust policy.
   *
   * Throws rather than returning a verdict: every caller's only sensible
   * response to "macOS does not trust this" is to stop, and a boolean invites
   * a caller that forgets to check it.
   */
  private async assertBundleTrusted(bundlePath: string): Promise<BundleTrustResult> {
    const policy: BundleTrustPolicy = { ...(this.config.macos ?? {}) }
    if (!policy.teamId || !policy.bundleIdentifier) {
      const currentIdentity = await readBundleIdentity(this.config.appPath)
      if (!policy.teamId && currentIdentity.teamId) {
        policy.teamId = currentIdentity.teamId
      }
      if (!policy.bundleIdentifier && currentIdentity.identifier) {
        policy.bundleIdentifier = currentIdentity.identifier
      }
    }
    const trust = await verifyBundleTrust(bundlePath, policy)

    if (!trust.ok) {
      throw new Error(
        `Refusing to install ${bundlePath}: ${trust.reason} (${trust.detail ?? 'no detail'}). `
        + 'The downloaded bundle is not one macOS will run as this application.',
      )
    }

    return trust
  }

  private async installMacOSPackage(downloadPath: string): Promise<void> {
    // Verify the .pkg's embedded signing chain BEFORE handing it to root.
    // `pkgutil --check-signature` exits non-zero on an unsigned or revoked
    // package; a clean exit means the chain is trusted by the system. This is
    // independent of the SDK's own sha256/manifest-signature check (which
    // already ran in `installUpdate`) — both layers must hold for us to call
    // sudo.
    try {
      await execFileAsync('pkgutil', ['--check-signature', downloadPath])
    }
    catch (e) {
      throw new Error(
        `Refusing to install ${downloadPath}: pkgutil --check-signature failed. `
        + 'The .pkg is not signed by a trusted Apple certificate chain. '
        + `Underlying error: ${(e as Error).message}`,
      )
    }
    // `installer` requires root, which we delegate to sudo — this will prompt
    // the user via their sudo configuration (TouchID on macOS).
    await execFileAsync('sudo', ['installer', '-pkg', downloadPath, '-target', '/'])
  }

  /**
   * Returns `true` when a detached background installer was spawned (so the
   * caller must NOT delete `downloadPath` immediately).
   */
  private async installWindowsUpdate(): Promise<boolean> {
    const downloadPath = this.downloadPath!

    if (downloadPath.endsWith('.exe')) {
      // Run installer silently in a detached process; keep the installer file on disk until next run.
      const child = spawn(downloadPath, ['/S', '/SILENT', '/VERYSILENT'], {
        detached: true,
        stdio: 'ignore',
      })
      child.unref?.()
      return true
    }
    else if (downloadPath.endsWith('.msi')) {
      // Run MSI installer detached; msiexec reads the .msi asynchronously.
      const child = spawn('msiexec', ['/i', downloadPath, '/quiet', '/norestart'], {
        detached: true,
        stdio: 'ignore',
      })
      child.unref?.()
      return true
    }
    else if (downloadPath.endsWith('.zip')) {
      // Validate every zip entry against Zip-Slip before invoking Expand-Archive.
      const appDir = dirname(this.config.appPath)
      await assertSafeZipArchive(downloadPath, appDir)
      await execFileAsync('powershell', [
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        'Expand-Archive -Force -Path $env:CRAFT_UPDATE_SRC -DestinationPath $env:CRAFT_UPDATE_DST',
      ], {
        env: { ...process.env, CRAFT_UPDATE_SRC: downloadPath, CRAFT_UPDATE_DST: appDir },
      })
      return false
    }
    throw unsupportedUpdateFile(downloadPath, ['.exe', '.msi', '.zip'])
  }

  private async installLinuxUpdate(): Promise<void> {
    const downloadPath = this.downloadPath!

    if (downloadPath.endsWith('.AppImage')) {
      // Replace AppImage atomically; handle EXDEV when temp dir & appPath live on different filesystems.
      const { chmod, copyFile, rename, unlink } = await import('node:fs/promises')
      await chmod(downloadPath, 0o755)
      try {
        await rename(downloadPath, this.config.appPath)
      }
      catch (err: any) {
        if (err?.code !== 'EXDEV') throw err
        const tmpDest = join(dirname(this.config.appPath), `.${basename(this.config.appPath)}.update-${process.pid}-${Date.now()}`)
        try {
          await copyFile(downloadPath, tmpDest)
          await chmod(tmpDest, 0o755)
          await rename(tmpDest, this.config.appPath)
        }
        catch (copyErr) {
          await unlink(tmpDest).catch(() => {})
          throw copyErr
        }
      }
    }
    else if (downloadPath.endsWith('.deb')) {
      await execFileAsync('sudo', ['dpkg', '-i', downloadPath])
    }
    else if (downloadPath.endsWith('.rpm')) {
      await execFileAsync('sudo', ['rpm', '-U', downloadPath])
    }
    else if (downloadPath.endsWith('.tar.gz')) {
      const appDir = dirname(this.config.appPath)
      await assertSafeTarArchive(downloadPath, appDir)
      await execFileAsync('tar', ['-xzf', downloadPath, '-C', appDir])
    }
    else {
      throw unsupportedUpdateFile(downloadPath, ['.AppImage', '.deb', '.rpm', '.tar.gz'])
    }
  }

  /**
   * Start the updated copy and stand down.
   *
   * `config.relaunch`, when given, replaces both halves — the spawn and the
   * exit. That matters for any app whose updater does not run in the process
   * the user launched: an agent behind a webview that calls `process.exit(0)`
   * takes down a child, leaves the window open on a dead server, and never
   * relaunches anything.
   */
  private async restartApp(): Promise<void> {
    const appPath = this.config.appPath

    if (this.config.relaunch) {
      await this.config.relaunch(appPath)
      return
    }

    switch (this.getPlatform()) {
      case 'darwin':
        spawn('open', ['-n', appPath], { detached: true, stdio: 'ignore' })
        break
      case 'win32':
      case 'linux':
        spawn(appPath, [], { detached: true, stdio: 'ignore' })
        break
    }

    process.exit(0)
  }

  private getPlatform(): string {
    switch (process.platform) {
      case 'darwin':
        return 'darwin'
      case 'win32':
        return 'win32'
      default:
        return 'linux'
    }
  }

  private isNewerVersion(a: string, b: string): boolean {
    return compareSemver(a, b) > 0
  }

  private async computeFileHash(filePath: string): Promise<string> {
    return new Promise((resolve, reject) => {
      const hash = createHash('sha256')
      const stream = createReadStream(filePath)

      stream.on('data', (chunk) => hash.update(chunk))
      stream.on('end', () => resolve(hash.digest('hex')))
      stream.on('error', reject)
    })
  }

  /**
   * Verify a downloaded bundle against the signature published in the
   * manifest. Returns false if the signature doesn't validate; throws when
   * the updater is misconfigured (no key or bad PEM) so misconfiguration
   * cannot silently pass as "valid".
   */
  private async verifySignature(filePath: string, signature: string): Promise<boolean> {
    const pem = this.config.publicKeyPem
    if (!pem) {
      throw new Error(
        'Updater.verifySignature: publicKeyPem is not configured. '
        + 'Refusing to install signed update without a verification key.'
      )
    }

    const algo = this.config.signatureAlgorithm ?? 'ed25519'
    const { createPublicKey, verify, createVerify } = await import('node:crypto')

    let publicKey: ReturnType<typeof createPublicKey>
    try {
      publicKey = createPublicKey({ key: pem, format: 'pem' })
    }
    catch (e) {
      throw new Error(`Updater.verifySignature: invalid publicKeyPem: ${(e as Error).message}`)
    }

    // Signature is base64-encoded in the manifest.
    let sigBytes: Buffer
    try {
      sigBytes = Buffer.from(signature, 'base64')
    }
    catch {
      return false
    }

    if (algo === 'ed25519') {
      // ed25519 uses the one-shot `verify` (no createVerify hashing step).
      const data = await readFile(filePath)
      return verify(null, data, publicKey, sigBytes)
    }

    // rsa-sha256: stream the file so large bundles don't block the event loop or double RAM usage.
    const verifier = createVerify('SHA256')
    await new Promise<void>((resolveStream, rejectStream) => {
      const stream = createReadStream(filePath)
      stream.on('data', chunk => verifier.update(chunk))
      stream.on('end', () => resolveStream())
      stream.on('error', rejectStream)
    })
    verifier.end()
    return verifier.verify(publicKey, sigBytes)
  }

  /**
   * Get current update info
   */
  getUpdateInfo(): UpdateInfo | null {
    return this.updateInfo
  }

  /**
   * Get download path
   */
  getDownloadPath(): string | null {
    return this.downloadPath
  }
}

// Delta Update Generator
export class DeltaGenerator {
  /** Cached because it shells out and the answer cannot change mid-process. */
  private static supported: boolean | null = null

  /**
   * Whether this machine has a binary-diff tool to apply a patch with.
   *
   * Deltas are an optimisation, and an optimisation that throws is worse than
   * no optimisation. Neither `bspatch` nor `xdelta3` ships with macOS or a
   * default Linux install, so the honest default is "no" and the full bundle.
   */
  static isSupported(): boolean {
    if (DeltaGenerator.supported !== null)
      return DeltaGenerator.supported

    const pathDirs = (process.env.PATH ?? '').split(delimiter).filter(Boolean)
    const exts = process.platform === 'win32' ? ['.exe', '.cmd', '.bat', ''] : ['']
    DeltaGenerator.supported = ['bspatch', 'xdelta3'].some(tool =>
      pathDirs.some(dir => exts.some(ext => existsSync(join(dir, `${tool}${ext}`)))),
    )

    return DeltaGenerator.supported
  }

  /**
   * Generate a delta/patch file between two versions
   */
  static async generate(
    oldPath: string,
    newPath: string,
    outputPath: string
  ): Promise<{ size: number; sha256: string }> {
    // Use bsdiff for binary delta
    try {
      await execFileAsync('bsdiff', [oldPath, newPath, outputPath])

      const stats = statSync(outputPath)
      const hash = await DeltaGenerator.computeHash(outputPath)

      return {
        size: stats.size,
        sha256: hash,
      }
    }
    catch {
      // Fall back to xdelta3
      await execFileAsync('xdelta3', ['-e', '-s', oldPath, newPath, outputPath])

      const stats = statSync(outputPath)
      const hash = await DeltaGenerator.computeHash(outputPath)

      return {
        size: stats.size,
        sha256: hash,
      }
    }
  }

  /**
   * Apply a delta/patch to create new version
   */
  static async apply(basePath: string, deltaPath: string, outputPath: string): Promise<void> {
    try {
      await execFileAsync('bspatch', [basePath, outputPath, deltaPath])
    }
    catch {
      await execFileAsync('xdelta3', ['-d', '-s', basePath, deltaPath, outputPath])
    }
  }

  private static async computeHash(filePath: string): Promise<string> {
    return new Promise((resolve, reject) => {
      const hash = createHash('sha256')
      const stream = createReadStream(filePath)

      stream.on('data', (chunk) => hash.update(chunk))
      stream.on('end', () => resolve(hash.digest('hex')))
      stream.on('error', reject)
    })
  }
}

// Update Server Generator
export function generateUpdateManifest(options: {
  version: string
  releaseNotes?: string
  platforms: {
    darwin?: { path: string; url: string }
    win32?: { path: string; url: string }
    linux?: { path: string; url: string }
  }
  deltas?: {
    platform: string
    fromVersion: string
    path: string
    url: string
  }[]
}): UpdateInfo {
  const manifest: UpdateInfo = {
    version: options.version,
    releaseDate: new Date().toISOString(),
    releaseNotes: options.releaseNotes,
    platforms: {},
  }

  for (const [platform, info] of Object.entries(options.platforms)) {
    if (!info) continue

    // Hash and stat from the same buffer so a writer can't swap the file
    // between the size lookup and the digest. `readFileSync` opens with
    // O_RDONLY, but on POSIX another process can still rename underneath
    // us — copying the bytes once and deriving both metrics from that
    // snapshot is the cheapest way to make the manifest entry consistent.
    const bytes = readFileSync(info.path)
    const hash = createHash('sha256').update(bytes).digest('hex')

    manifest.platforms[platform] = {
      url: info.url,
      size: bytes.length,
      sha256: hash,
      delta: [],
    }

    const platformDeltas = options.deltas?.filter((d) => d.platform === platform) || []
    for (const delta of platformDeltas) {
      const deltaBytes = readFileSync(delta.path)
      const deltaHash = createHash('sha256').update(deltaBytes).digest('hex')

      manifest.platforms[platform].delta!.push({
        fromVersion: delta.fromVersion,
        url: delta.url,
        size: deltaBytes.length,
        sha256: deltaHash,
      })
    }
  }

  return manifest
}

// CLI Command
export async function updaterCommand(args: string[]): Promise<void> {
  const [subcommand, ...rest] = args

  switch (subcommand) {
    case 'check': {
      const url = rest[0]
      const version = rest[1] || '0.0.0'

      if (!url) {
        console.error('Usage: craft updater check <update-url> [current-version]')
        process.exit(1)
      }

      const updater = new AutoUpdater({
        updateUrl: url,
        currentVersion: version,
        appPath: process.cwd(),
        autoDownload: false,
        allowUnsignedUpdates: true,
      })

      const update = await updater.checkForUpdates()

      if (update) {
        console.log(`Update available: ${update.version}`)
        console.log(`Release date: ${update.releaseDate}`)
        if (update.releaseNotes) {
          console.log(`\nRelease notes:\n${update.releaseNotes}`)
        }
      }
else {
        console.log('No updates available')
      }
      break
    }

    case 'generate-delta': {
      const oldPath = rest[0]
      const newPath = rest[1]
      const outputPath = rest[2]

      if (!oldPath || !newPath || !outputPath) {
        console.error('Usage: craft updater generate-delta <old-file> <new-file> <output>')
        process.exit(1)
      }

      console.log('Generating delta update...')
      const result = await DeltaGenerator.generate(oldPath, newPath, outputPath)

      console.log(`Delta generated: ${outputPath}`)
      console.log(`Size: ${result.size} bytes`)
      console.log(`SHA256: ${result.sha256}`)
      break
    }

    case 'generate-manifest': {
      const version = rest[0]
      const outputPath = rest[1] || 'update.json'

      if (!version) {
        console.error('Usage: craft updater generate-manifest <version> [output]')
        process.exit(1)
      }

      const manifest: UpdateInfo = {
        version,
        releaseDate: new Date().toISOString(),
        platforms: {},
      }

      writeFileSync(outputPath, JSON.stringify(manifest, null, 2))
      console.log(`Manifest generated: ${outputPath}`)
      console.log('Edit the file to add platform-specific update URLs')
      break
    }

    default:
      console.log(`
Craft Auto-Updater

Usage: craft updater <command> [options]

Commands:
  check <url> [version]                    Check for updates
  generate-delta <old> <new> <output>      Generate delta update
  generate-manifest <version> [output]     Generate update manifest

Examples:
  craft updater check https://api.example.com/updates 1.0.0
  craft updater generate-delta app-1.0.0.zip app-1.1.0.zip delta-1.0.0-1.1.0.patch
  craft updater generate-manifest 1.1.0 update.json
`)
  }
}

/**
 * macOS bundle mechanics, re-exported so an app can verify or swap a bundle
 * without also adopting the whole update pipeline — installers, CI checks and
 * "am I running the build I think I am?" all want the same primitives.
 */
export {
  canReplaceBundle,
  clearQuarantine,
  dittoBundle,
  extractBundle,
  extractBundleFromDmg,
  extractBundleFromZip,
  isMacOS,
  readBundleIdentity,
  swapBundle,
  verifyBundleTrust,
} from './macos-bundle.js'
export type {
  BundleIdentity,
  BundleTrustFailure,
  BundleTrustPolicy,
  BundleTrustResult,
  StagedBundle,
  SwapResult,
} from './macos-bundle.js'

export default AutoUpdater
