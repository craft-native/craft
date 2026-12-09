import { lookup } from 'node:dns/promises'
import { existsSync, readFileSync } from 'node:fs'

export const DEFAULT_ANDROID_MAP_HOSTS = ['tile.openstreetmap.org', 'time.android.com'] as const

export interface HostLookupResult {
  host: string
  reachable: boolean
  addresses: string[]
  error?: string
}

export interface CommandCapture {
  name: string
  args: string[]
  status: number | null
  stdout: string
  stderr: string
  error?: string
}

export interface GuestHostProbe {
  host: string
  resolved: boolean
  address: string | null
  status: number | null
  output: string
  error?: string
}

export interface AndroidNetworkDiagnostics {
  capturedAt: string
  serial: string
  hosts: string[]
  hostResolvers: string[]
  hostLookups: HostLookupResult[]
  guestProbes: GuestHostProbe[]
  guestCommands: CommandCapture[]
  classification: 'healthy' | 'guest-dns-failure' | 'host-dns-failure' | 'mixed-failure'
  summary: string
}

export interface CollectNetworkDiagnosticsOptions {
  adb: string
  serial: string
  env?: Record<string, string | undefined>
  hosts?: readonly string[]
  timeoutMs?: number
  resolvConfPath?: string
  resolveHost?: (host: string) => Promise<string[]>
  runCommand?: (args: string[], timeoutMs: number) => Promise<{ status: number | null, stdout: string, stderr: string }>
}

export function extractNameservers(resolvConf: string): string[] {
  const servers: string[] = []
  for (const rawLine of resolvConf.split(/\r?\n/)) {
    const line = rawLine.replace(/[#;].*$/, '').trim()
    const match = /^nameserver\s+(\S+)/.exec(line)
    if (match?.[1]) servers.push(match[1])
  }
  return servers
}

/** Parse Android ping output to tell whether hostname resolution succeeded even if ICMP was blocked. */
export function parseGuestPingResolution(output: string): { resolved: boolean, address: string | null } {
  if (/bad address|unknown host|name or service not known|temporary failure in name resolution/i.test(output)) {
    return { resolved: false, address: null }
  }
  const header = /PING\s+\S+\s+\(([^)]+)\)/i.exec(output)
  if (header?.[1]) return { resolved: true, address: header[1] }
  return { resolved: false, address: null }
}

export function classifyNetworkDiagnostics(
  hostLookups: readonly HostLookupResult[],
  guestProbes: readonly GuestHostProbe[],
): Pick<AndroidNetworkDiagnostics, 'classification' | 'summary'> {
  const hostFailed = hostLookups.filter(item => !item.reachable).map(item => item.host)
  const guestFailed = guestProbes.filter(item => !item.resolved).map(item => item.host)

  if (guestFailed.length === 0 && hostFailed.length === 0) {
    return {
      classification: 'healthy',
      summary: `Host and emulator resolved all checked map/system hosts (${hostLookups.map(item => item.host).join(', ')})`,
    }
  }
  if (guestFailed.length > 0 && hostFailed.length === 0) {
    return {
      classification: 'guest-dns-failure',
      summary: `Emulator failed to resolve ${guestFailed.join(', ')} while the host runner resolved them (#603)`,
    }
  }
  if (hostFailed.length > 0 && guestFailed.length === 0) {
    return {
      classification: 'host-dns-failure',
      summary: `Host runner failed to resolve ${hostFailed.join(', ')} while emulator resolved them`,
    }
  }
  return {
    classification: 'mixed-failure',
    summary: `DNS resolution failed on both host (${hostFailed.join(', ')}) and emulator (${guestFailed.join(', ')})`,
  }
}

async function defaultResolveHost(host: string, timeoutMs: number): Promise<string[]> {
  let timer: ReturnType<typeof setTimeout> | undefined
  try {
    const records = await Promise.race([
      lookup(host, { all: true }),
      new Promise<never>((_, reject) => {
        timer = setTimeout(() => reject(new Error(`host DNS lookup timed out after ${timeoutMs}ms`)), timeoutMs)
      }),
    ])
    return records.map(record => record.address)
  }
  finally {
    if (timer) clearTimeout(timer)
  }
}

async function defaultRunCommand(
  args: string[],
  timeoutMs: number,
  env?: Record<string, string | undefined>,
): Promise<{ status: number | null, stdout: string, stderr: string }> {
  const proc = Bun.spawn(args, {
    env: env ?? process.env,
    stdin: 'ignore',
    stdout: 'pipe',
    stderr: 'pipe',
    signal: AbortSignal.timeout(timeoutMs),
  })
  const [status, stdout, stderr] = await Promise.all([
    proc.exited,
    new Response(proc.stdout).text(),
    new Response(proc.stderr).text(),
  ])
  return { status, stdout, stderr }
}

/**
 * Capture host reachability and Android emulator resolver state when native
 * map acceptance fails (#603). Every probe is bounded and never throws so the
 * original acceptance failure remains intact.
 */
export async function collectAndroidNetworkDiagnostics(
  options: CollectNetworkDiagnosticsOptions,
): Promise<AndroidNetworkDiagnostics> {
  const hosts = [...(options.hosts ?? DEFAULT_ANDROID_MAP_HOSTS)]
  const timeoutMs = options.timeoutMs ?? 10_000
  const resolvConfPath = options.resolvConfPath ?? '/etc/resolv.conf'
  const resolveHost = options.resolveHost ?? (host => defaultResolveHost(host, timeoutMs))
  const runCommand = options.runCommand ?? ((args, limit) => defaultRunCommand(args, limit, options.env))

  let hostResolvers: string[] = []
  try {
    if (existsSync(resolvConfPath)) {
      hostResolvers = extractNameservers(readFileSync(resolvConfPath, 'utf8'))
    }
  }
  catch {
    hostResolvers = []
  }

  const hostLookups: HostLookupResult[] = []
  for (const host of hosts) {
    try {
      const addresses = await resolveHost(host)
      hostLookups.push({ host, reachable: addresses.length > 0, addresses })
    }
    catch (error) {
      hostLookups.push({ host, reachable: false, addresses: [], error: String(error) })
    }
  }

  const guestProbes: GuestHostProbe[] = []
  for (const host of hosts) {
    const args = [options.adb, '-s', options.serial, 'shell', 'ping', '-c', '1', '-W', '3', host]
    try {
      const res = await runCommand(args, timeoutMs)
      const combined = `${res.stdout}\n${res.stderr}`.trim()
      const parsed = parseGuestPingResolution(combined)
      guestProbes.push({
        host,
        resolved: parsed.resolved,
        address: parsed.address,
        status: res.status,
        output: combined.slice(0, 2000),
      })
    }
    catch (error) {
      guestProbes.push({
        host,
        resolved: false,
        address: null,
        status: null,
        output: '',
        error: String(error),
      })
    }
  }

  const guestCommands: CommandCapture[] = []
  for (const [name, adbArgs] of [
    ['dnsresolver', ['shell', 'dumpsys', 'dnsresolver']],
    ['connectivity', ['shell', 'dumpsys', 'connectivity']],
    ['dns-props', ['shell', 'sh', '-c', 'getprop net.dns1; getprop net.dns2; settings get global private_dns_mode; settings get global private_dns_specifier']],
  ] as const) {
    const args = [options.adb, '-s', options.serial, ...adbArgs]
    try {
      const res = await runCommand(args, timeoutMs)
      guestCommands.push({
        name,
        args,
        status: res.status,
        stdout: res.stdout.slice(0, 64_000),
        stderr: res.stderr.slice(0, 8_000),
      })
    }
    catch (error) {
      guestCommands.push({
        name,
        args,
        status: null,
        stdout: '',
        stderr: '',
        error: String(error),
      })
    }
  }

  const { classification, summary } = classifyNetworkDiagnostics(hostLookups, guestProbes)
  return {
    capturedAt: new Date().toISOString(),
    serial: options.serial,
    hosts,
    hostResolvers,
    hostLookups,
    guestProbes,
    guestCommands,
    classification,
    summary,
  }
}
