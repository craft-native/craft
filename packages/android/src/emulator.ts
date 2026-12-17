import { appendFileSync, closeSync, existsSync, lstatSync, mkdirSync, mkdtempSync, openSync, readdirSync, readFileSync, readlinkSync, readSync, rmSync, writeFileSync } from 'node:fs'
import { createHash } from 'node:crypto'
import { availableParallelism, cpus, tmpdir, totalmem } from 'node:os'
import { basename, isAbsolute, join, relative, resolve } from 'node:path'
import { setTimeout as delay } from 'node:timers/promises'

export interface AndroidEmulatorOptions {
  sdkRoot: string
  sdkmanager: string
  avdmanager: string
  image: string
  acceleration: 'hardware' | 'software'
  artifactsDirectory: string
  temporaryDirectory?: string
  port?: number
  acceptLicenses?: boolean
  /** Defaults to 10 minutes; hardware is capped there, software cold provisioning at 20 minutes. */
  bootTimeoutMs?: number
  /** Requested guest RAM, 1536–8192 MB (Android emulator limits); defaults to 2048. */
  memoryMb?: number
  /** Requested guest CPU count, 1–8; defaults to 2. */
  virtualCpus?: number
  env?: Record<string, string | undefined>
  /** Cancels provisioning, boot and the owned session without touching other devices. */
  signal?: AbortSignal
}

export interface AndroidEmulatorSession {
  serial: string
  adb: string
  env: Record<string, string | undefined>
  /** Stops only this session's process and removes only its disposable AVD. */
  dispose: () => Promise<void>
  /** First disposal result, including cancellation. A failure stays recorded even if dispose() later retries successfully. */
  closed: Promise<void>
}

export interface DownloadedArchiveIdentity {
  path: string
  bytes: number
  sha256: string
  leadingHex: string
  looksLike: 'zip' | 'gzip' | 'markup' | 'empty' | 'unknown'
}

export interface SdkProvisioningDetails {
  selectedPackages: string[]
  downloadUrls: string[]
  repositoryUrls: string[]
  reason?: string
}

export interface SdkProvisioningAttempt extends SdkProvisioningDetails {
  packages: string[]
  attempt: number
  code: number
  staged: DownloadedArchiveIdentity[]
}

export interface ProcessGroupMember {
  pid: number
  ppid: number
  state: string
  executable: string
  elapsedSeconds: number | null
}

export interface ProcessOwnershipSnapshot {
  pid: number
  ppid: number
  pgid: number
  uid: number | null
  state: string
  executable: string
  elapsedSeconds: number | null
}

export interface SignalErrorInfo {
  code: string | null
  errno: number | null
}

export interface ProcessGroupDisposalFailure {
  recordedAt: string
  pgid: number
  childPid: number
  childExited: boolean
  childExitCode: number | null
  childSignalCode: string | null
  childExitedElapsedMs: number | null
  graceMs: number
  killWaitMs: number
  termSent: boolean
  killSent: boolean
  termElapsedMs: number
  killElapsedMs: number
  totalElapsedMs: number
  members: ProcessGroupMember[]
  /** Sanitized executable basename of the owned process/command (never args or paths, #659). */
  commandExecutable?: string
  /** Host caller PID and numeric UID when signals were attempted (#659). */
  callerPid?: number
  callerUid?: number | null
  /** Outcome of kill(-pgid, 0) before SIGTERM and after SIGKILL (#659). */
  probeBeforeTerm?: 'alive' | 'eperm' | 'esrch'
  probeAfterKill?: 'alive' | 'eperm' | 'esrch'
  /** Structured OS error code/errno when SIGTERM or SIGKILL was rejected (#659). */
  termError?: SignalErrorInfo | null
  killError?: SignalErrorInfo | null
  /** Whether the group still existed when disposal finished (#659). */
  groupRemained?: boolean
  /** Sanitized ownership snapshot taken immediately when SIGTERM or SIGKILL failed (#659). */
  signalDeniedOwnership?: ProcessOwnershipSnapshot[]
  /** Sanitized ownership snapshot taken at disposal failure (#659). */
  ownership?: ProcessOwnershipSnapshot[]
}

function executableBasename(raw: string): string {
  let cleaned = raw.trim()
  if (cleaned.endsWith(' (deleted)')) cleaned = cleaned.slice(0, -' (deleted)'.length).trim()
  if (cleaned.endsWith(' <defunct>')) cleaned = cleaned.slice(0, -' <defunct>'.length).trim()
  if (cleaned.startsWith('(') && cleaned.endsWith(')') && cleaned.length > 2)
    cleaned = cleaned.slice(1, -1).trim()
  return basename(cleaned) || 'unknown'
}

/** Parse POSIX `ps -o etime=` (`[[dd-]hh:]mm:ss`) or numeric seconds into seconds. */
export function parseElapsedTime(raw: string): number | null {
  const trimmed = raw.trim()
  if (!trimmed) return null
  const match = /^(?:(\d+)-)?(?:(\d+):)?(\d+):(\d+)$/.exec(trimmed)
  if (match) {
    const days = match[1] ? Number(match[1]) : 0
    const hours = match[2] ? Number(match[2]) : 0
    const minutes = Number(match[3])
    const seconds = Number(match[4])
    return days * 86_400 + hours * 3600 + minutes * 60 + seconds
  }
  if (/^\d+(?:\.\d+)?$/.test(trimmed)) return Number(trimmed)
  return null
}

/**
 * Parse `ps -o pid=,ppid=,pgid=,stat=,etime=,comm=` output for one process
 * group, keeping only PID, parent PID, state, executable basename and elapsed
 * time. Command lines and environment are never requested or retained (#663).
 */
export function parsePsProcessGroup(output: string, pgid: number): ProcessGroupMember[] {
  const members: ProcessGroupMember[] = []
  for (const line of output.split(/\r?\n/)) {
    const match = /^\s*(\d+)\s+(\d+)\s+(\d+)\s+(\S+)\s+(\S+)\s+(.+)$/.exec(line)
    if (!match) continue
    const pid = Number(match[1])
    const ppid = Number(match[2])
    const memberPgid = Number(match[3])
    if (memberPgid !== pgid || !Number.isSafeInteger(pid) || !Number.isSafeInteger(ppid)) continue
    members.push({
      pid,
      ppid,
      state: match[4]!,
      executable: executableBasename(match[6]!),
      elapsedSeconds: parseElapsedTime(match[5]!),
    })
  }
  return members.sort((a, b) => a.pid - b.pid)
}

let cachedLinuxClkTck: number | undefined
function linuxClkTck(): number {
  if (cachedLinuxClkTck !== undefined) return cachedLinuxClkTck
  try {
    const res = Bun.spawnSync(['getconf', 'CLK_TCK'], { stdout: 'pipe', stderr: 'pipe', timeout: 1000 })
    const parsed = res.exitCode === 0 ? Number(res.stdout.toString().trim()) : NaN
    cachedLinuxClkTck = Number.isFinite(parsed) && parsed > 0 ? parsed : 100
  }
  catch { cachedLinuxClkTck = 100 }
  return cachedLinuxClkTck
}

/**
 * Inspect Linux `/proc` for members of one process group without ever reading
 * `/proc/<pid>/cmdline` or `/proc/<pid>/environ` (#663).
 */
export function readLinuxProcGroup(pgid: number, options: { procRoot?: string, clkTck?: number } = {}): ProcessGroupMember[] {
  const procRoot = options.procRoot ?? '/proc'
  const clkTck = options.clkTck ?? linuxClkTck()
  let uptimeSeconds: number | null = null
  try {
    const first = Number(readFileSync(join(procRoot, 'uptime'), 'utf8').trim().split(/\s+/)[0])
    if (Number.isFinite(first) && first >= 0) uptimeSeconds = first
  }
  catch { /* Elapsed time remains null if uptime is unreadable. */ }
  let entries: string[]
  try { entries = readdirSync(procRoot) }
  catch { return [] }
  const members: ProcessGroupMember[] = []
  for (const entry of entries) {
    if (!/^\d+$/.test(entry)) continue
    let stat: string
    try { stat = readFileSync(join(procRoot, entry, 'stat'), 'utf8') }
    catch { continue }
    const open = stat.indexOf('(')
    const close = stat.lastIndexOf(')')
    if (open <= 0 || close <= open) continue
    const pid = Number(stat.slice(0, open).trim())
    const comm = stat.slice(open + 1, close)
    const fields = stat.slice(close + 1).trim().split(/\s+/)
    const state = fields[0]
    const ppid = Number(fields[1])
    const memberPgid = Number(fields[2])
    if (!state || memberPgid !== pgid || !Number.isSafeInteger(pid) || !Number.isSafeInteger(ppid)) continue
    let executable = executableBasename(comm)
    if (comm.length >= 15) {
      try {
        const exeName = executableBasename(readlinkSync(join(procRoot, entry, 'exe')))
        if (exeName.startsWith(comm)) executable = exeName
      }
      catch { /* Unreadable /proc/<pid>/exe falls back to stat comm. */ }
    }
    const startTicks = Number(fields[19])
    const elapsedSeconds = uptimeSeconds !== null && Number.isFinite(startTicks) && startTicks >= 0 && clkTck > 0
      ? Math.max(0, Math.round((uptimeSeconds - startTicks / clkTck) * 1000) / 1000)
      : null
    members.push({ pid, ppid, state, executable, elapsedSeconds })
  }
  return members.sort((a, b) => a.pid - b.pid)
}

/**
 * Parse `ps -o pid=,ppid=,pgid=,uid=,stat=,etime=,comm=` output for one process
 * group and its leader PID (even if recycled into another group), keeping only
 * numeric PID/PPID/PGID/UID, state, executable basename and elapsed time (#659).
 */
export function parsePsProcessOwnership(output: string, pgid: number, childPid: number = pgid): ProcessOwnershipSnapshot[] {
  const members: ProcessOwnershipSnapshot[] = []
  for (const line of output.split(/\r?\n/)) {
    const match = /^\s*(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\S+)\s+(\S+)\s+(.+)$/.exec(line)
    if (!match) continue
    const pid = Number(match[1])
    const ppid = Number(match[2])
    const memberPgid = Number(match[3])
    const uid = Number(match[4])
    if ((memberPgid !== pgid && pid !== childPid) || !Number.isSafeInteger(pid) || !Number.isSafeInteger(ppid)) continue
    members.push({
      pid,
      ppid,
      pgid: memberPgid,
      uid: Number.isSafeInteger(uid) ? uid : null,
      state: match[5]!,
      executable: executableBasename(match[7]!),
      elapsedSeconds: parseElapsedTime(match[6]!),
    })
  }
  return members.sort((a, b) => a.pid - b.pid)
}

/**
 * Inspect Linux `/proc` for members of one process group and its leader PID,
 * reading only `stat`, `status` (numeric `Uid:` line) and `exe` basename.
 * Never reads `/proc/<pid>/cmdline` or `/proc/<pid>/environ` (#659).
 */
export function readLinuxProcOwnership(
  pgid: number,
  options: { childPid?: number, procRoot?: string, clkTck?: number } = {},
): ProcessOwnershipSnapshot[] {
  const childPid = options.childPid ?? pgid
  const procRoot = options.procRoot ?? '/proc'
  const clkTck = options.clkTck ?? linuxClkTck()
  let uptimeSeconds: number | null = null
  try {
    const first = Number(readFileSync(join(procRoot, 'uptime'), 'utf8').trim().split(/\s+/)[0])
    if (Number.isFinite(first) && first >= 0) uptimeSeconds = first
  }
  catch { /* Elapsed time remains null if uptime is unreadable. */ }
  let entries: string[]
  try { entries = readdirSync(procRoot) }
  catch { return [] }
  const members: ProcessOwnershipSnapshot[] = []
  for (const entry of entries) {
    if (!/^\d+$/.test(entry)) continue
    let stat: string
    try { stat = readFileSync(join(procRoot, entry, 'stat'), 'utf8') }
    catch { continue }
    const open = stat.indexOf('(')
    const close = stat.lastIndexOf(')')
    if (open <= 0 || close <= open) continue
    const pid = Number(stat.slice(0, open).trim())
    const comm = stat.slice(open + 1, close)
    const fields = stat.slice(close + 1).trim().split(/\s+/)
    const state = fields[0]
    const ppid = Number(fields[1])
    const memberPgid = Number(fields[2])
    if (!state || (memberPgid !== pgid && pid !== childPid) || !Number.isSafeInteger(pid) || !Number.isSafeInteger(ppid)) continue
    let executable = executableBasename(comm)
    if (comm.length >= 15) {
      try {
        const exeName = executableBasename(readlinkSync(join(procRoot, entry, 'exe')))
        if (exeName.startsWith(comm)) executable = exeName
      }
      catch { /* Unreadable /proc/<pid>/exe falls back to stat comm. */ }
    }
    let uid: number | null = null
    try {
      const status = readFileSync(join(procRoot, entry, 'status'), 'utf8')
      const uidMatch = /^Uid:\s+(\d+)/m.exec(status)
      if (uidMatch?.[1]) {
        const parsed = Number(uidMatch[1])
        if (Number.isSafeInteger(parsed)) uid = parsed
      }
    }
    catch { /* Unreadable /proc/<pid>/status leaves uid null. */ }
    const startTicks = Number(fields[19])
    const elapsedSeconds = uptimeSeconds !== null && Number.isFinite(startTicks) && startTicks >= 0 && clkTck > 0
      ? Math.max(0, Math.round((uptimeSeconds - startTicks / clkTck) * 1000) / 1000)
      : null
    members.push({ pid, ppid, pgid: memberPgid, uid, state, executable, elapsedSeconds })
  }
  return members.sort((a, b) => a.pid - b.pid)
}

/**
 * Snapshot read-only process and group ownership for one owned process group
 * and its leader PID on signal denial or disposal failure (#659).
 */
export function inspectProcessGroupOwnership(pgid: number, childPid: number = pgid): ProcessOwnershipSnapshot[] {
  try {
    if (process.platform === 'linux' && existsSync('/proc'))
      return readLinuxProcOwnership(pgid, { childPid })
    const args = process.platform === 'linux'
      ? ['ps', '-eo', 'pid=,ppid=,pgid=,uid=,stat=,etime=,comm=']
      : ['ps', '-ax', '-o', 'pid=,ppid=,pgid=,uid=,stat=,etime=,comm=']
    const result = Bun.spawnSync(args, { stdout: 'pipe', stderr: 'pipe', timeout: 2000 })
    if (result.exitCode !== 0) return []
    return parsePsProcessOwnership(result.stdout.toString(), pgid, childPid)
  }
  catch { return [] }
}

/**
 * Snapshot surviving members of one owned process group on disposal failure.
 * Records only PIDs, parent PIDs, state, executable basenames and elapsed time.
 */
export function inspectProcessGroup(pgid: number): ProcessGroupMember[] {
  try {
    if (process.platform === 'linux' && existsSync('/proc'))
      return readLinuxProcGroup(pgid)
    const args = process.platform === 'linux'
      ? ['ps', '-eo', 'pid=,ppid=,pgid=,stat=,etime=,comm=']
      : ['ps', '-ax', '-o', 'pid=,ppid=,pgid=,stat=,etime=,comm=']
    const result = Bun.spawnSync(args, { stdout: 'pipe', stderr: 'pipe', timeout: 2000 })
    if (result.exitCode !== 0) return []
    return parsePsProcessGroup(result.stdout.toString(), pgid)
  }
  catch { return [] }
}

const SDK_ANSI = new RegExp(`${String.fromCharCode(27)}\\[[0-9;]*[A-Za-z]`, 'g')

/**
 * Identify what the vendor actually sent when SDK provisioning rejects it.
 *
 * `sdkmanager` reports `java.util.zip.ZipException: Archive is not a ZIP
 * archive` and says nothing about the bytes it read, so a truncated download,
 * an HTML error page served with a .zip name and a genuinely corrupt archive
 * are indistinguishable after the fact (#451). The leading bytes separate them
 * immediately: a ZIP opens `50 4b`, gzip `1f 8b`, and an error page `<`.
 *
 * Reads both `.temp` and `.downloadIntermediates` under the owned SDK root
 * using a bounded 64 KiB streaming buffer so large emulator or system-image
 * archives cannot OOM the diagnostic step; archive contents are never retained.
 */
export function describeDownloadedArchives(sdkRoot: string, limit = 20): DownloadedArchiveIdentity[] {
  const found: DownloadedArchiveIdentity[] = []
  const chunk = Buffer.allocUnsafe(65_536)
  const walk = (directory: string): void => {
    if (found.length >= limit || !existsSync(directory)) return
    let entries: string[]
    try { entries = readdirSync(directory).sort() }
    catch { return }
    for (const entry of entries) {
      if (found.length >= limit) return
      const path = join(directory, entry)
      let stats: ReturnType<typeof lstatSync>
      try { stats = lstatSync(path) }
      catch { continue }
      if (stats.isDirectory()) { walk(path); continue }
      if (!stats.isFile()) continue
      let fd: number | undefined
      try {
        fd = openSync(path, 'r')
        const hash = createHash('sha256')
        const lead = Buffer.alloc(8)
        let leadLength = 0
        let totalBytes = 0
        for (;;) {
          const read = readSync(fd, chunk, 0, chunk.length, null)
          if (read === 0) break
          hash.update(chunk.subarray(0, read))
          if (leadLength < 8) {
            const copy = Math.min(8 - leadLength, read)
            chunk.copy(lead, leadLength, 0, copy)
            leadLength += copy
          }
          totalBytes += read
        }
        const header = lead.subarray(0, leadLength)
        const looksLike = totalBytes === 0
          ? 'empty' as const
          : header[0] === 0x50 && header[1] === 0x4B
            ? 'zip' as const
            : header[0] === 0x1F && header[1] === 0x8B
              ? 'gzip' as const
              : [0x3C, 0x20, 0x0A, 0x0D, 0x09].includes(header[0]!)
                ? 'markup' as const
                : 'unknown' as const
        found.push({
          path: relative(sdkRoot, path),
          bytes: totalBytes,
          sha256: hash.digest('hex'),
          leadingHex: header.toString('hex'),
          looksLike,
        })
      }
      catch { /* An unreadable staging file is itself not evidence. */ }
      finally {
        if (fd !== undefined) {
          try { closeSync(fd) }
          catch {}
        }
      }
    }
  }
  walk(join(sdkRoot, '.temp'))
  walk(join(sdkRoot, '.downloadIntermediates'))
  return found
}

/**
 * The line that says sdkmanager could not read an archive it downloaded, or
 * undefined. These are the forms #451 recorded: an archive that is not a ZIP
 * at all, and one that ends early.
 */
export function truncatedSdkDownload(output: string): string | undefined {
  return output.replace(SDK_ANSI, '').split(/\r?\n|\r/).map(line => line.trim()).find(line => /Archive is not a ZIP archive|Error reading Zip content|Unexpected end of ZLIB input stream|java\.io\.EOFException/i.test(line))
}

/**
 * Extract selected package/version lines and vendor URLs from `sdkmanager`
 * output (`--verbose`, and `SDKMAN_DEBUG_CACHE=1` when enabled) so #451
 * failures keep package and URL identity even when `sdkmanager` deletes its
 * temporary staging directory before exiting.
 */
export function parseSdkProvisioningDetails(output: string): SdkProvisioningDetails {
  const selectedPackages: string[] = []
  const downloadUrls: string[] = []
  const repositoryUrls: string[] = []
  const addUnique = (list: string[], value: string) => {
    if (value && !list.includes(value)) list.push(value)
  }
  const classifyUrl = (rawUrl: string, line: string) => {
    const url = rawUrl.replace(/[.,:;)]+$/, '')
    if (!url) return
    if (/^https?:\/\/(?:d\.android\.com|developer\.android\.com)\//i.test(url)) return
    const isDirectDownload = /:\s*Direct download\b/i.test(line)
    const isDownloadCacheLine = isDirectDownload || /:\s*(?:fetch:|Use cached file|Too fresh|file not in cache|cache disabled)/i.test(line)
    const isVerboseTransfer = /\b(?:Downloading|Fetching|Parsing)\s+https?:/i.test(line)
    const isAndroidRepoUrl = /\/android\/repository\//i.test(url)
    if (!isDownloadCacheLine && !isVerboseTransfer && !isAndroidRepoUrl) return
    const pathname = url.split(/[?#]/, 1)[0] ?? ''
    if (!isDirectDownload && (/\.xml$/i.test(pathname) || /\bParsing\s+https?:/i.test(line)))
      addUnique(repositoryUrls, url)
    else
      addUnique(downloadUrls, url)
  }
  for (const rawLine of output.replace(SDK_ANSI, '').split(/\r?\n|\r/)) {
    const line = rawLine.trim()
    if (!line) continue
    const preparing = line.match(/Preparing "([^"]+)"/)
    if (preparing) addUnique(selectedPackages, preparing[1]!.trim())
    const installing = line.match(/\bInstalling ([^"\n]+?) in \S/)
    if (installing) {
      const pkg = installing[1]!.trim()
      if (!selectedPackages.some(entry => entry.includes(pkg))) addUnique(selectedPackages, pkg)
    }
    for (const match of line.matchAll(/https?:\/\/[^\s"'<>)\]]+/g))
      classifyUrl(match[0]!, line)
  }
  const reason = truncatedSdkDownload(output)
  return reason
    ? { selectedPackages, downloadUrls, repositoryUrls, reason }
    : { selectedPackages, downloadUrls, repositoryUrls }
}

/** Provision and own a real Android emulator on a macOS or Linux SDK host. */

export async function createAndroidEmulator(options: AndroidEmulatorOptions): Promise<AndroidEmulatorSession> {
  options.signal?.throwIfAborted()
  if (!['darwin', 'linux'].includes(process.platform)) throw new Error('Android emulator sessions require macOS or Linux')
  if (!['hardware', 'software'].includes(options.acceleration)) throw new Error('Select hardware or software Android emulation explicitly')
  if (![options.sdkmanager, options.avdmanager].every(isAbsolute)) throw new Error('Select absolute Android command-line tool paths')
  const abi = process.arch === 'arm64' ? 'arm64-v8a' : process.arch === 'x64' ? 'x86_64' : undefined
  if (!abi || !/^system-images;android-\d+;[^;\s]+;[^;\s]+$/.test(options.image) || !options.image.endsWith(`;${abi}`))
    throw new Error('The Android system image must match the host architecture')
  if (options.acceleration === 'software' && process.arch !== 'x64')
    throw new Error('Android software emulation requires an x86_64 host and system image')
  const bootTimeoutMs = options.bootTimeoutMs ?? 600_000
  const requiresPlayStore = options.image.split(';')[2] === 'google_apis_playstore'
  const maximumBootTimeoutMs = options.acceleration === 'software' ? 1_200_000 : 600_000
  if (!Number.isSafeInteger(bootTimeoutMs) || bootTimeoutMs < 1000 || bootTimeoutMs > maximumBootTimeoutMs)
    throw new Error(`Android bootTimeoutMs must be an integer between 1000 and ${maximumBootTimeoutMs} milliseconds`)
  const memoryMb = options.memoryMb ?? 2048
  if (!Number.isSafeInteger(memoryMb) || memoryMb < 1536 || memoryMb > 8192)
    throw new Error('Android memoryMb must be an integer between 1536 and 8192 megabytes')
  const virtualCpus = options.virtualCpus ?? 2
  if (!Number.isSafeInteger(virtualCpus) || virtualCpus < 1 || virtualCpus > 8)
    throw new Error('Android virtualCpus must be an integer between 1 and 8')
  const port = options.port ?? 5558
  if (!Number.isInteger(port) || port < 5554 || port > 5682 || port % 2 !== 0) throw new Error('Android console ports must be even and between 5554 and 5682')
  const sdk = resolve(options.sdkRoot)
  const artifacts = resolve(options.artifactsDirectory)
  const temporary = options.temporaryDirectory ?? tmpdir()
  mkdirSync(artifacts, { recursive: true })
  mkdirSync(temporary, { recursive: true })
  const owned = mkdtempSync(join(temporary, 'craft-android-emulator-'))
  const name = basename(owned)
  const serial = `emulator-${port}`
  const env: Record<string, string | undefined> = {
    ...process.env,
    // #451: ask sdkmanager's DownloadCache to print the exact archive/repo URL
    // (`<url> : Direct download`) without changing caching or retry behavior.
    SDKMAN_DEBUG_CACHE: '1',
    ...options.env,
    ANDROID_HOME: sdk,
    ANDROID_SDK_ROOT: sdk,
    ANDROID_SDK_HOME: owned,
    ANDROID_USER_HOME: join(owned, '.android'),
    ANDROID_EMULATOR_HOME: join(owned, '.android'),
    ANDROID_AVD_HOME: join(owned, 'avd'),
    ANDROID_SERIAL: serial,
    // avdmanager uses this location to resolve --package against sdkRoot,
    // even when Pantry installed the command-line tools in a separate prefix.
    AVDMANAGER_OPTS: `'-Dcom.android.sdkmanager.toolsdir=${join(sdk, 'cmdline-tools/latest')}'`,
  }
  const adb = join(sdk, 'platform-tools/adb')
  const executable = join(sdk, 'emulator/emulator')
  let child: ReturnType<typeof Bun.spawn> | undefined
  let log: number | undefined
  let sequence = 0
  let disposal: Promise<void> | undefined
  let bootStartedAt = 0
  let cpuStart = 0
  let idleStart = 0
  let identity: Record<string, unknown> | undefined
  interface OwnedProcess {
    process: ReturnType<typeof Bun.spawn>
    graceMs: number
    executable: string
    output?: Promise<PromiseSettledResult<string>[]>
    stdout?: string
    closing?: Promise<void>
  }
  const processes = new Set<OwnedProcess>()
  let resolveClosed!: () => void
  let rejectClosed!: (error: unknown) => void
  const closed = new Promise<void>((resolve, reject) => { resolveClosed = resolve; rejectClosed = reject })
  // Cancellation can finish before a caller receives its session. Retain the
  // rejection for callers of `closed` without an unhandled background error.
  void closed.catch(() => {})
  async function recordBootResult(status: 'booted' | 'failed', endedAt = Date.now()): Promise<void> {
    if (!identity) return
    const cpuEnd = cpus()
    const totalDeltaMs = cpuEnd.reduce((total, cpu) => total + Object.values(cpu.times).reduce((sum, value) => sum + value, 0), 0) - cpuStart
    const idleDeltaMs = cpuEnd.reduce((total, cpu) => total + cpu.times.idle, 0) - idleStart
    await Bun.write(join(artifacts, 'android-emulator.json'), JSON.stringify({
      ...identity, status, [status === 'booted' ? 'bootedAt' : 'failedAt']: new Date(endedAt).toISOString(),
      bootElapsedMs: endedAt - bootStartedAt,
      hostCpuInterval: { totalDeltaMs, idleDeltaMs, busyDeltaMs: totalDeltaMs - idleDeltaMs },
    }, null, 2) + '\n')
  }
  function probeGroup(pid: number): 'alive' | 'eperm' | 'esrch' {
    try { process.kill(-pid, 0); return 'alive' }
    catch (error) {
      const code = (error as NodeJS.ErrnoException).code
      if (code === 'ESRCH') return 'esrch'
      if (code === 'EPERM') return 'eperm'
      throw error
    }
  }
  function groupExists(pid: number): boolean {
    return probeGroup(pid) !== 'esrch'
  }
  function signalGroup(pid: number, signal: NodeJS.Signals): void {
    try { process.kill(-pid, signal) }
    catch (error) { if ((error as NodeJS.ErrnoException).code !== 'ESRCH') throw error }
  }
  function toSignalErrorInfo(error: unknown): SignalErrorInfo {
    const err = error as NodeJS.ErrnoException | undefined
    return {
      code: typeof err?.code === 'string' ? err.code : null,
      errno: typeof err?.errno === 'number' ? err.errno : null,
    }
  }
  function formatOwnershipSummary(entries: ProcessOwnershipSnapshot[]): string {
    return entries
      .map(member => `pid=${member.pid} ppid=${member.ppid} pgid=${member.pgid} uid=${member.uid ?? 'unknown'} state=${member.state} exe=${member.executable} elapsed=${member.elapsedSeconds === null ? 'unknown' : `${member.elapsedSeconds}s`}`)
      .join(', ')
  }
  function recordDisposalFailure(failure: ProcessGroupDisposalFailure): void {
    try {
      const path = join(artifacts, 'android-emulator-disposal-failure.json')
      let failures: ProcessGroupDisposalFailure[] = []
      if (existsSync(path)) {
        const existing = JSON.parse(readFileSync(path, 'utf8')) as { failures?: ProcessGroupDisposalFailure[] }
        if (Array.isArray(existing.failures)) failures = existing.failures
      }
      failures.push(failure)
      writeFileSync(path, `${JSON.stringify({ failures }, null, 2)}\n`)
    }
    catch { /* Diagnostic recording must never replace the disposal failure. */ }
  }
  async function disposeGroup(record: OwnedProcess): Promise<{ errors: unknown[], diagnosticSummary?: string }> {
    const pid = record.process.pid
    const graceMs = record.graceMs
    const killWaitMs = 1000
    const errors: unknown[] = []
    const startedAt = performance.now()
    const callerUid = typeof process.getuid === 'function' ? process.getuid() : null
    let childExited = record.process.exitCode !== null || record.process.signalCode !== null
    let childExitCode: number | null = record.process.exitCode
    let childSignalCode: string | null = record.process.signalCode
    let childExitedElapsedMs: number | null = childExited ? 0 : null
    const childSettled = record.process.exited.then((code) => {
      if (!childExited) childExitedElapsedMs = Math.round(performance.now() - startedAt)
      childExited = true
      childExitCode = code
      childSignalCode = record.process.signalCode
    }, () => {})
    const waitSlice = async (): Promise<void> => {
      if (!childExited) await Promise.race([childSettled, Bun.sleep(10)])
      else await Bun.sleep(10)
    }
    const probeBeforeTerm = probeGroup(pid)
    if (probeBeforeTerm === 'esrch') return { errors }
    let termSent = false
    let termError: SignalErrorInfo | null = null
    let signalDeniedOwnership: ProcessOwnershipSnapshot[] | undefined
    try { signalGroup(pid, 'SIGTERM'); termSent = true }
    catch (error) {
      errors.push(error)
      termError = toSignalErrorInfo(error)
      // #659: snapshot read-only group/leader ownership at the instant the OS
      // rejects a signal, before a transient macOS group disappears.
      signalDeniedOwnership = inspectProcessGroupOwnership(pid, pid)
    }
    if (termSent) {
      const grace = performance.now() + graceMs
      while (groupExists(pid) && performance.now() < grace) await waitSlice()
    }
    const termElapsedMs = Math.round(performance.now() - startedAt)
    const probeBeforeKill = probeGroup(pid)
    if (probeBeforeKill === 'esrch') {
      if (errors.length) {
        const totalElapsedMs = Math.round(performance.now() - startedAt)
        const denied = signalDeniedOwnership ?? []
        recordDisposalFailure({
          recordedAt: new Date().toISOString(),
          pgid: pid,
          childPid: pid,
          childExited,
          childExitCode,
          childSignalCode,
          childExitedElapsedMs,
          graceMs,
          killWaitMs,
          termSent,
          killSent: false,
          termElapsedMs,
          killElapsedMs: 0,
          totalElapsedMs,
          members: [],
          commandExecutable: record.executable,
          callerPid: process.pid,
          callerUid,
          probeBeforeTerm,
          probeAfterKill: 'esrch',
          termError,
          killError: null,
          groupRemained: false,
          signalDeniedOwnership: denied,
          ownership: [],
        })
        const diagnosticSummary = `cmd=${record.executable} pgid=${pid} childExited=${childExited} callerUid=${callerUid ?? 'unknown'} probeBeforeTerm=${probeBeforeTerm} probeAfterKill=esrch termError=${termError?.code ?? 'none'} killError=none deniedOwnership=[${formatOwnershipSummary(denied)}]`
        return { errors, diagnosticSummary }
      }
      return { errors }
    }
    let killSent = false
    let killError: SignalErrorInfo | null = null
    const killStartedAt = performance.now()
    try { signalGroup(pid, 'SIGKILL'); killSent = true }
    catch (error) {
      errors.push(error)
      killError = toSignalErrorInfo(error)
      if (!signalDeniedOwnership || signalDeniedOwnership.length === 0)
        signalDeniedOwnership = inspectProcessGroupOwnership(pid, pid)
    }
    const deadline = killStartedAt + killWaitMs
    while (groupExists(pid) && performance.now() < deadline) await waitSlice()
    if (groupExists(pid) && !childExited) await Promise.race([childSettled, Bun.sleep(0)])
    const killElapsedMs = Math.round(performance.now() - killStartedAt)
    const totalElapsedMs = Math.round(performance.now() - startedAt)
    const probeAfterKill = probeGroup(pid)
    const groupRemained = probeAfterKill !== 'esrch'
    if (groupRemained || errors.length) {
      const members = groupRemained ? inspectProcessGroup(pid) : []
      const ownership = groupRemained ? inspectProcessGroupOwnership(pid, pid) : []
      const denied = signalDeniedOwnership ?? []
      recordDisposalFailure({
        recordedAt: new Date().toISOString(),
        pgid: pid,
        childPid: pid,
        childExited,
        childExitCode,
        childSignalCode,
        childExitedElapsedMs,
        graceMs,
        killWaitMs,
        termSent,
        killSent,
        termElapsedMs,
        killElapsedMs,
        totalElapsedMs,
        members,
        commandExecutable: record.executable,
        callerPid: process.pid,
        callerUid,
        probeBeforeTerm,
        probeAfterKill,
        termError,
        killError,
        groupRemained,
        signalDeniedOwnership: denied,
        ownership,
      })
      const diagnosticSummary = `cmd=${record.executable} pgid=${pid} childExited=${childExited} callerUid=${callerUid ?? 'unknown'} probeBeforeTerm=${probeBeforeTerm} probeAfterKill=${probeAfterKill} termError=${termError?.code ?? 'none'} killError=${killError?.code ?? 'none'} deniedOwnership=[${formatOwnershipSummary(denied)}]`
      if (groupRemained) {
        const summary = members.map(member => `pid=${member.pid} ppid=${member.ppid} state=${member.state} exe=${member.executable} elapsed=${member.elapsedSeconds === null ? 'unknown' : `${member.elapsedSeconds}s`}`).join(', ')
        throw new AggregateError(
          [...errors, new Error(`Owned Android process group ${pid} remained after disposal (childExited=${childExited}, totalElapsedMs=${totalElapsedMs}, members=[${summary}], ${diagnosticSummary})`)],
          `Android cleanup failed; private registry retained at ${owned}`,
        )
      }
      return { errors, diagnosticSummary }
    }
    return { errors }
  }
  function closeProcess(record: OwnedProcess): Promise<void> {
    if (record.closing) return record.closing
    const attempt = (async () => {
      const { errors, diagnosticSummary } = await disposeGroup(record)
      await record.process.exited
      if (record.output) {
        let timer: ReturnType<typeof setTimeout> | undefined
        try {
          const output = await Promise.race([
            record.output,
            new Promise<null>((resolve) => { timer = setTimeout(() => resolve(null), 1000) }),
          ])
          if (!output) throw new Error(`Owned Android command pipes did not close; private registry retained at ${owned}`)
          for (const stream of output) if (stream.status === 'rejected') errors.push(stream.reason)
          record.stdout = output[0]?.status === 'fulfilled' ? output[0].value : ''
        }
        finally { if (timer) clearTimeout(timer) }
      }
      processes.delete(record)
      if (errors.length) {
        const message = diagnosticSummary
          ? `Owned Android process cleanup encountered an error (${diagnosticSummary})`
          : 'Owned Android process cleanup encountered an error'
        throw new AggregateError(errors, message)
      }
    })()
    record.closing = attempt
    void attempt.catch(() => { if (record.closing === attempt) record.closing = undefined })
    return attempt
  }
  async function run(args: string[], input?: string, timeout = 900_000, allowFailure = false): Promise<{ code: number, stdout: string, stderr: string, timedOut: boolean }> {
    options.signal?.throwIfAborted()
    const startedAt = new Date().toISOString()
    const command = Bun.spawn(args, { env, detached: true, stdin: input === undefined ? 'ignore' : new TextEncoder().encode(input), stdout: 'pipe', stderr: 'pipe' })
    const record: OwnedProcess = { process: command, graceMs: 250, executable: executableBasename(args[0]!), output: Promise.allSettled([new Response(command.stdout).text(), new Response(command.stderr).text()]) }
    processes.add(record)
    let stop!: (reason: 'aborted' | 'timeout') => void
    const stopping = new Promise<'aborted' | 'timeout'>((resolve) => { stop = resolve })
    const onCommandAbort = (): void => stop('aborted')
    const timer = setTimeout(() => stop('timeout'), timeout)
    options.signal?.addEventListener('abort', onCommandAbort, { once: true })
    try {
      if (options.signal?.aborted) stop('aborted')
      const result = await Promise.race([command.exited, stopping])
      // Reap every owned descendant before waiting for pipe EOF or returning.
      await closeProcess(record)
      const code = await command.exited
      const output = await record.output!
      const stdout = record.stdout ?? ''
      const stderr = output[1]?.status === 'fulfilled' ? output[1].value : ''
      const timedOut = result === 'timeout'
      appendFileSync(join(artifacts, 'device-commands.jsonl'), JSON.stringify({ sequence: ++sequence, startedAt, finishedAt: new Date().toISOString(), args, code, stdout, stderr, timedOut, commandGroupDisposed: true }) + '\n')
      options.signal?.throwIfAborted()
      if (timedOut && !allowFailure) throw new Error(`${basename(args[0]!)} timed out; inspect ${artifacts}`)
      if (code !== 0 && !allowFailure) throw new Error(`${basename(args[0]!)} failed with exit ${code}; inspect ${artifacts}`)
      // Readiness probes retry transient timeouts within the original boot
      // deadline. Even a process handling TERM with exit zero is not ready.
      return { code: timedOut ? code || 1 : code, stdout, stderr, timedOut }
    }
    finally {
      clearTimeout(timer)
      options.signal?.removeEventListener('abort', onCommandAbort)
    }
  }
  const dispose = (): Promise<void> => {
    if (disposal) return disposal
    const attempt = (async () => {
      const results = await Promise.allSettled([...processes].map(closeProcess))
      const errors = results.filter((result): result is PromiseRejectedResult => result.status === 'rejected').map(result => result.reason)
      try {
        if (!processes.size) {
          options.signal?.removeEventListener('abort', onAbort)
          if (log !== undefined) { closeSync(log); log = undefined }
          rmSync(owned, { recursive: true, force: true })
        }
        else errors.push(new Error(`Owned Android processes remain; private registry retained at ${owned}`))
      }
      catch (error) { errors.push(error) }
      if (errors.length) throw new AggregateError(errors, `Android emulator disposal failed; inspect ${artifacts}`)
    })().then(resolveClosed, (error) => { rejectClosed(error); throw error })
    disposal = attempt
    // Share concurrent/successful disposal, but let a caller retry after the
    // OS permits signaling again. `closed` retains the first failure.
    void attempt.catch(() => { if (disposal === attempt) disposal = undefined })
    return attempt
  }
  const provisioningAttempts: SdkProvisioningAttempt[] = []
  const downloadRetries: (SdkProvisioningAttempt & { reason: string })[] = []
  /**
   * #451: dl.google.com now and then serves an SDK archive short, often to
   * several runners in the same few minutes, and sdkmanager fails before any
   * test can run. Only that failure is retried, once. The first attempt stays
   * on record (its command in device-commands.jsonl, selected package/URL and
   * staged archive identity in android-sdk-download-retry.json) and is
   * announced as a warning, so a retried download is never silent. Anything
   * else fails as before.
   */
  async function install(packages: string[]): Promise<void> {
    const args = [options.sdkmanager, `--sdk_root=${sdk}`, '--verbose', ...packages]
    const input = options.acceptLicenses ? 'y\n'.repeat(100) : undefined
    const first = await run(args, input, undefined, true)
    if (first.code === 0) return
    const firstDetails = parseSdkProvisioningDetails(`${first.stdout}\n${first.stderr}`)
    let staged: DownloadedArchiveIdentity[] = []
    try { staged = describeDownloadedArchives(sdk) }
    catch (diagnostic) { console.error(`Could not describe the first SDK download: ${diagnostic}`) }
    const firstRecord: SdkProvisioningAttempt = { packages, attempt: 1, code: first.code, ...firstDetails, staged }
    provisioningAttempts.push(firstRecord)
    if (first.timedOut) throw new Error(`sdkmanager timed out; inspect ${artifacts}`)
    const reason = firstDetails.reason
    if (!reason) throw new Error(`sdkmanager failed with exit ${first.code}; inspect ${artifacts}`)
    downloadRetries.push({ ...firstRecord, reason })
    await Bun.write(join(artifacts, 'android-sdk-download-retry.json'), `${JSON.stringify({
      packages,
      reason,
      selectedPackages: firstDetails.selectedPackages,
      downloadUrls: firstDetails.downloadUrls,
      repositoryUrls: firstDetails.repositoryUrls,
      staged,
      retries: downloadRetries,
    }, null, 2)}\n`)
    const context = [...firstDetails.selectedPackages, ...firstDetails.downloadUrls].join(', ')
    console.log(`::warning title=Android SDK download arrived truncated (#451)::sdkmanager could not read what it downloaded for ${packages.join(' ')}${context ? ` [${context}]` : ''} (${reason}); retrying once. See android-sdk-download-retry.json`)
    const second = await run(args, input, undefined, true)
    if (second.code === 0) return
    const secondDetails = parseSdkProvisioningDetails(`${second.stdout}\n${second.stderr}`)
    let secondStaged: DownloadedArchiveIdentity[] = []
    try { secondStaged = describeDownloadedArchives(sdk) }
    catch (diagnostic) { console.error(`Could not describe the retried SDK download: ${diagnostic}`) }
    provisioningAttempts.push({ packages, attempt: 2, code: second.code, ...secondDetails, staged: secondStaged })
    if (second.timedOut) throw new Error(`sdkmanager timed out; inspect ${artifacts}`)
    throw new Error(`sdkmanager failed with exit ${second.code}; inspect ${artifacts}`)
  }
  const onAbort = (): void => { void dispose().catch(() => {}) }
  options.signal?.addEventListener('abort', onAbort, { once: true })
  try {
    mkdirSync(env.ANDROID_AVD_HOME!, { recursive: true })
    mkdirSync(env.ANDROID_USER_HOME!, { recursive: true })
    if (options.acceptLicenses) await run([options.sdkmanager, `--sdk_root=${sdk}`, '--licenses'], 'y\n'.repeat(100))
    // Preserve the vendor download URL and exception details in the command
    // artifact when SDK provisioning fails before an emulator can start.
    await install(['platform-tools', 'emulator'])
    const acceleration = await run([executable, '-accel-check'], undefined, 30_000, true)
    if (options.acceleration === 'hardware' && acceleration.code !== 0)
      throw new Error(`Android hardware acceleration is unavailable; inspect ${artifacts}`)
    await install([options.image])
    const devices = (await run([adb, 'devices'], undefined, 10_000)).stdout
    if (devices.split('\n').some(line => line.startsWith(`${serial}\t`))) throw new Error(`${serial} is already in use`)
    await run([options.avdmanager, 'create', 'avd', '--name', name, '--package', options.image, '--device', 'pixel_6'], 'no\n')
    log = openSync(join(artifacts, 'emulator.log'), 'w')
    bootStartedAt = Date.now()
    const hostCpus = cpus()
    cpuStart = hostCpus.reduce((total, cpu) => total + Object.values(cpu.times).reduce((sum, value) => sum + value, 0), 0)
    idleStart = hostCpus.reduce((total, cpu) => total + cpu.times.idle, 0)
    child = Bun.spawn([executable, '-avd', name, '-port', String(port), '-no-window', '-no-snapshot', '-no-audio', '-no-boot-anim', '-gpu', 'software', '-memory', String(memoryMb), '-cores', String(virtualCpus), '-accel', options.acceleration === 'software' ? 'off' : 'on'], { env, detached: true, stdout: log, stderr: log })
    // Keep the established ten-second guest shutdown budget, and own every
    // descendant before the caller can cancel or receive the session.
    processes.add({ process: child, graceMs: 10_000, executable: executableBasename(executable) })
    if (options.signal?.aborted) onAbort()
    identity = {
      image: options.image, acceleration: options.acceleration, accelerationProbeExitCode: acceleration.code,
      bootTimeoutMs, bootStartedAt: new Date(bootStartedAt).toISOString(),
      host: { cpuModel: hostCpus[0]?.model, logicalCpus: hostCpus.length, availableParallelism: availableParallelism(), memoryBytes: totalmem() },
      virtualCpus, memoryMb, serial, avdDirectory: env.ANDROID_AVD_HOME, emulatorPid: child.pid,
    }
    await Bun.write(join(artifacts, 'android-emulator.json'), JSON.stringify(identity, null, 2) + '\n')
    const deadline = bootStartedAt + bootTimeoutMs
    const probeTimeout = (): number => Math.max(1, Math.min(10_000, deadline - Date.now()))
    let connected = false
    let lastReconnectAt = 0
    while (Date.now() < deadline && child.exitCode === null) {
      options.signal?.throwIfAborted()
      let booted = false
      // Nonzero ADB exits are expected while services initialize. Filesystem,
      // logging and process-launch errors must remain fatal and visible.
      const connection = await run([adb, 'devices'], undefined, probeTimeout(), true)
      const state = connection.stdout.split(/\r?\n/).find(line => line.startsWith(`${serial}\t`))?.split(/\s+/)[1]
      // A cold boot can restart adbd after its initial connection. Recover the
      // owned stale transport without restarting the shared server or touching
      // other devices. A never-connected guest still needs to finish booting.
      if (connection.code === 0 && state === 'offline' && connected && Date.now() - lastReconnectAt >= 30_000 && Date.now() < deadline) {
        lastReconnectAt = Date.now()
        await run([adb, '-s', serial, 'reconnect'], undefined, probeTimeout(), true)
      }
      if (connection.code === 0 && state === 'device') {
        connected = true
        const completion = await run([adb, '-s', serial, 'shell', 'getprop', 'sys.boot_completed'], undefined, probeTimeout(), true)
        if (completion.code === 0 && completion.stdout.trim() === '1') {
          // boot_completed can precede SettingsProvider and System UI readiness.
          const settings = await run([adb, '-s', serial, 'shell', 'settings', 'get', 'global', 'animator_duration_scale'], undefined, probeTimeout(), true)
          const packages = await run([adb, '-s', serial, 'shell', 'pm', 'path', 'android'], undefined, probeTimeout(), true)
          // A stock Play image can expose the framework package and HOME while
          // first-boot provisioning is still registering its bundled apps.
          const playStore = requiresPlayStore
            ? await run([adb, '-s', serial, 'shell', 'pm', 'path', 'com.android.vending'], undefined, probeTimeout(), true)
            : undefined
          const systemUi = await run([adb, '-s', serial, 'shell', 'pidof', 'com.android.systemui'], undefined, probeTimeout(), true)
          // Native acceptance must be able to observe platform crashes before
          // launching any app. boot_completed/System UI can precede logd's ADB
          // event stream. Require a complete history read so a partial transport
          // read cannot admit the device before its first health check.
          const events = await run([adb, '-s', serial, 'logcat', '-b', 'events', '-d', '-v', 'threadtime'], undefined, probeTimeout(), true)
          if (events.code === 0 && /^\S+\s+\S+\s+\d+\s+\d+\s+[A-Z]\s+am_(?:anr|crash)\s*:/m.test(events.stdout))
            throw new Error(`Android emulator reported a platform ANR or crash during boot; inspect ${artifacts}`)
          // AOSP's first boot can report all those services ready while its
          // automatic SDK setup activity still owns HOME. Launching HOME then
          // opens that transient activity; after it finishes UI automation has
          // AOSP and stock Play first boots can report those services ready
          // while their automatic SDK setup activity still owns HOME. Launching
          // HOME then opens that transient activity; after it finishes UI automation has
          // no foreground root. Wait for the real HOME destination instead of
          // modifying device setup or relaxing native acceptance.
          const home = await run([adb, '-s', serial, 'shell', 'cmd', 'package', 'resolve-activity', '--brief', '-a', 'android.intent.action.MAIN', '-c', 'android.intent.category.HOME'], undefined, probeTimeout(), true)
          const homeActivity = home.stdout.trim().split(/\r?\n/).at(-1) ?? ''
          const temporaryHome = homeActivity.startsWith('com.android.sdksetup/')
            || homeActivity.startsWith('com.google.android.googlesdksetup/')
            || /^com\.android\.settings\/(?:\.|com\.android\.settings\.)FallbackHome$/.test(homeActivity)
            || /^android\/.*(?:Resolver|Chooser)Activity$/.test(homeActivity)
          // Resolving HOME can precede its first input window during cold
          // provisioning. Hand off only once the launcher actually has focus.
          const windows = await run([adb, '-s', serial, 'shell', 'dumpsys', 'window'], undefined, probeTimeout(), true)
          const focusedPackage = windows.stdout.match(/^\s*mCurrentFocus\s*=\s*Window\{[^}\r\n]*\bu\d+\s+([\w.]+)\//m)?.[1]
          booted = settings.code === 0 && packages.code === 0 && systemUi.code === 0 && events.code === 0
            && /^package:\/\S+/m.test(packages.stdout) && /^\d+(?:\s+\d+)*$/.test(systemUi.stdout.trim())
            && (!requiresPlayStore || (playStore?.code === 0 && /^package:\/\S+/m.test(playStore.stdout)))
            && home.code === 0 && /^[\w.]+\/[\w.$]+$/.test(homeActivity) && !temporaryHome
            && windows.code === 0 && focusedPackage === homeActivity.split('/')[0]
        }
      }
      const checkedAt = Date.now()
      if (booted && checkedAt <= deadline) {
        await recordBootResult('booted', checkedAt)
        options.signal?.throwIfAborted()
        return { serial, adb, env, dispose, closed }
      }
      await delay(Math.min(2000, Math.max(0, deadline - Date.now())), undefined, { signal: options.signal })
    }
    options.signal?.throwIfAborted()
    if (child.exitCode !== null) throw new Error(`The owned Android emulator exited with code ${child.exitCode} before boot; inspect ${join(artifacts, 'emulator.log')}`)
    throw new Error(`The owned Android emulator did not boot within ${bootTimeoutMs}ms; inspect ${artifacts}`)
  }
  catch (error) {
    // Node's abortable timer wraps signal.reason in AbortError.cause. Keep
    // the caller's exact reason for ordinary cancellation at every phase.
    const timerAborted = options.signal?.aborted && error instanceof Error && error.name === 'AbortError' && error.cause === options.signal.reason
    const failure = timerAborted ? options.signal!.reason : options.signal?.aborted && error !== options.signal.reason
      ? new AggregateError([options.signal.reason, error], `Android emulator setup failed: ${String(options.signal.reason)}`)
      : error
    // Provisioning fails before any emulator exists, so this runs first and
    // unconditionally: retain staged download identity (when files remain) and
    // parsed package/version/URL details even when sdkmanager cleaned `.temp`.
    try {
      const archives = describeDownloadedArchives(sdk)
      if (archives.length) await Bun.write(join(artifacts, 'android-sdk-downloads.json'), `${JSON.stringify(archives, null, 2)}\n`)
      if (provisioningAttempts.length || archives.length) {
        await Bun.write(join(artifacts, 'android-sdk-provisioning.json'), `${JSON.stringify({
          recordedAt: new Date().toISOString(),
          attempts: provisioningAttempts,
          stagedAtFailure: archives,
        }, null, 2)}\n`)
      }
    }
    catch (diagnostic) { console.error(`Could not retain SDK download identity: ${diagnostic}`) }
    if (child) {
      try { await recordBootResult('failed') }
      catch (diagnostic) { console.error(`Could not retain emulator boot timing: ${diagnostic}`) }
      for (const args of [['logcat', '-d', '-b', 'all'], ['shell', 'getprop'], ['shell', 'dumpsys', 'activity', 'processes']]) {
        try { await run([adb, '-s', serial, ...args], undefined, 10_000, true) }
        catch { /* The emulator log remains available if ADB has disconnected. */ }
      }
    }
    try { await dispose() }
    // Name the setup failure in the message, as the abort branch above does.
    // A cleanup error is the second thing that went wrong, never the reason
    // the caller asked for: reporting only "setup and cleanup failed" buried
    // a cancellation under whatever the dispose happened to hit, which is how
    // a loaded runner turned `Boot cancelled` into an unrelated message.
    catch (cleanup) { throw new AggregateError([failure, cleanup], `Android emulator setup and cleanup failed: ${String(failure)}`) }
    throw failure
  }
}
