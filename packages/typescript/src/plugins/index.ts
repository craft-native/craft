/**
 * Craft Plugin System
 * Manage, install, and run plugins for extending Craft functionality
 */

import { existsSync, mkdirSync, writeFileSync, readFileSync, rmSync, renameSync } from 'fs'
import { join, isAbsolute, normalize, resolve, sep } from 'path'
import { execFileSync } from 'child_process'
import { EventEmitter } from 'events'

const PLUGIN_NAME_RE = /^[a-z0-9][a-z0-9._-]{0,63}$/

/**
 * Validate a plugin name against a strict allowlist so it can never traverse
 * out of `.craft/plugins`, inject path separators, or collide with special
 * directories like `.` or `..`.
 */
export function validatePluginName(name: string): string {
  if (typeof name !== 'string' || !PLUGIN_NAME_RE.test(name)) {
    throw new Error(`Invalid plugin name: "${String(name)}"`)
  }
  return name
}

function resolveContainedPath(baseDir: string, targetPath: string, label: string): string {
  const resolvedBase = resolve(baseDir)
  const resolvedTarget = resolve(resolvedBase, targetPath)
  const prefix = resolvedBase.endsWith(sep) ? resolvedBase : `${resolvedBase}${sep}`
  if (!resolvedTarget.startsWith(prefix)) {
    throw new Error(`${label} escapes allowed directory: ${targetPath}`)
  }
  return resolvedTarget
}

function assertHttpsUrl(rawUrl: string, label = 'Plugin URL'): URL {
  let parsed: URL
  try {
    parsed = new URL(rawUrl)
  }
  catch {
    throw new Error(`Invalid ${label}: ${rawUrl}`)
  }
  if (parsed.protocol !== 'https:') {
    throw new Error(`${label} must use https: (got ${parsed.protocol})`)
  }
  return parsed
}

/**
 * Maximum bytes accepted for a downloaded plugin tarball. A hostile manifest
 * URL could otherwise stream gigabytes and OOM the process.
 */
const MAX_PLUGIN_BYTES = 50 * 1024 * 1024 // 50 MB

/**
 * Fetch a plugin tarball over HTTPS with a hard size cap. Rejects non-HTTPS
 * URLs (including redirect targets via `response.url`), Content-Length values
 * larger than `MAX_PLUGIN_BYTES`, and streamed bodies exceeding the cap.
 */
async function fetchPluginPackage(url: string): Promise<ArrayBuffer> {
  assertHttpsUrl(url, 'Plugin package URL')
  const response = await fetch(url)
  if (response.url) {
    assertHttpsUrl(response.url, 'Plugin package redirect URL')
  }
  if (!response.ok) {
    throw new Error(`Failed to fetch plugin package: HTTP ${response.status}`)
  }
  const contentLength = Number.parseInt(response.headers.get('content-length') || '', 10)
  if (Number.isFinite(contentLength) && contentLength > MAX_PLUGIN_BYTES) {
    throw new Error(`Plugin package too large: ${contentLength} bytes > ${MAX_PLUGIN_BYTES}`)
  }

  if (!response.body) {
    const buf = await response.arrayBuffer()
    if (buf.byteLength > MAX_PLUGIN_BYTES) {
      throw new Error(`Plugin package exceeded ${MAX_PLUGIN_BYTES} bytes`)
    }
    return buf
  }
  // Stream and tally so a missing/lying Content-Length can't smuggle past.
  const reader = response.body.getReader()
  const chunks: Uint8Array[] = []
  let total = 0
  for (;;) {
    const { value, done } = await reader.read()
    if (done) break
    if (value) {
      total += value.byteLength
      if (total > MAX_PLUGIN_BYTES) {
        try {
          await reader.cancel()
        }
        catch {
          // ignore — we're already aborting
        }
        throw new Error(`Plugin package exceeded ${MAX_PLUGIN_BYTES} bytes mid-stream`)
      }
      chunks.push(value)
    }
  }
  const out = new Uint8Array(total)
  let offset = 0
  for (const chunk of chunks) {
    out.set(chunk, offset)
    offset += chunk.byteLength
  }
  return out.buffer
}

/**
 * Extract a tarball to `dest`, refusing entries that would write outside
 * `dest` or create unsafe filesystem objects.
 *
 * Uses `tar -tzf` to read exact raw entry paths (one per line, safe even when
 * filenames contain spaces) alongside `tar -tvzf` to verify every entry's
 * file type (allowing only regular files `-` and directories `d`, blocking
 * symlinks, hardlinks, device nodes, FIFOs, and sockets).
 */
export function safeExtractTar(tarballPath: string, dest: string): void {
  const resolvedDest = resolve(dest)
  const destPrefix = resolvedDest.endsWith(sep) ? resolvedDest : `${resolvedDest}${sep}`

  const verboseOutput = execFileSync('tar', ['-tvzf', tarballPath], {
    cwd: resolvedDest,
    encoding: 'utf8',
    timeout: 30_000,
  })
  for (const rawLine of verboseOutput.split('\n')) {
    const line = rawLine.trim()
    if (!line) continue
    const typeChar = line[0]
    // Only allow regular files (`-`) and directories (`d`).
    // Blocks symlinks (`l`), hardlinks (`h`), devices (`b`/`c`), FIFOs (`p`), etc.
    if (typeChar !== '-' && typeChar !== 'd') {
      throw new Error(`Plugin tarball contains disallowed entry type "${typeChar}" (refusing to extract): ${line}`)
    }
  }

  const rawPathsOutput = execFileSync('tar', ['-tzf', tarballPath], {
    cwd: resolvedDest,
    encoding: 'utf8',
    timeout: 30_000,
  })
  for (const rawLine of rawPathsOutput.split('\n')) {
    const entry = rawLine.replace(/\r$/, '')
    if (!entry) continue
    if (entry.includes('\0')) {
      throw new Error(`Plugin tarball contains null byte in path: ${entry}`)
    }
    if (entry.startsWith('/') || entry.startsWith('\\') || /^[a-zA-Z]:/.test(entry) || isAbsolute(entry)) {
      throw new Error(`Plugin tarball contains absolute path: ${entry}`)
    }
    const segments = entry.split(/[\\/]+/)
    if (segments.includes('..')) {
      throw new Error(`Plugin tarball contains traversal path: ${entry}`)
    }
    const normalized = normalize(entry)
    if (normalized === '..' || normalized.startsWith(`..${sep}`) || normalized.startsWith('../') || normalized.includes('/../')) {
      throw new Error(`Plugin tarball contains traversal path: ${entry}`)
    }
    const resolvedEntry = resolve(resolvedDest, entry)
    if (resolvedEntry !== resolvedDest && !resolvedEntry.startsWith(destPrefix)) {
      throw new Error(`Plugin tarball entry escapes destination: ${entry}`)
    }
  }

  // Extract with portable POSIX flags (BSD tar on macOS does not support GNU `--no-overwrite-dir`).
  execFileSync('tar', ['-xzf', tarballPath], {
    cwd: resolvedDest,
    timeout: 60_000,
  })
}

// Types
export interface Plugin {
  name: string
  version: string
  description: string
  author?: string
  repository?: string
  main: string
  permissions: PluginPermission[]
  hooks?: PluginHooks
}

export type PluginPermission =
  | 'fs:read'
  | 'fs:write'
  | 'net:fetch'
  | 'net:listen'
  | 'process:spawn'
  | 'env:read'
  | 'clipboard'

export interface PluginHooks {
  build?: string
  dev?: string
  package?: string
  deploy?: string
}

export interface PluginManifest {
  plugins: Record<string, { version: string; enabled: boolean }>
  registry: string
}

export interface PluginRegistry {
  plugins: Record<string, PluginRegistryEntry>
}

export interface PluginRegistryEntry {
  name: string
  description: string
  versions: Record<string, { url: string; checksum: string }>
  latest: string
}

/**
 * Events emitted by `PluginManager`.
 *
 *   `plugin:error` — `{ name, hookName, error }` — a plugin's hook crashed.
 *                    Subscribe to surface failures in your own UI / logs.
 */
export interface PluginEvents {
  'plugin:error': { name: string; hookName: string; error: unknown }
}

// Plugin Manager
export class PluginManager extends EventEmitter {
  private pluginsDir: string
  private manifestPath: string
  private manifest: PluginManifest

  constructor(projectRoot: string) {
    super()
    this.pluginsDir = join(projectRoot, '.craft', 'plugins')
    this.manifestPath = join(projectRoot, '.craft', 'plugins.json')

    if (!existsSync(this.pluginsDir)) {
      mkdirSync(this.pluginsDir, { recursive: true })
    }

    this.manifest = this.loadManifest()
  }

  private loadManifest(): PluginManifest {
    if (existsSync(this.manifestPath)) {
      return JSON.parse(readFileSync(this.manifestPath, 'utf-8'))
    }
    return {
      plugins: {},
      registry: 'https://plugins.craft.dev',
    }
  }

  private saveManifest(): void {
    writeFileSync(this.manifestPath, JSON.stringify(this.manifest, null, 2))
  }

  private resolvePluginDir(name: string): string {
    validatePluginName(name)
    return resolveContainedPath(this.pluginsDir, name, 'Plugin directory')
  }

  /**
   * Install a plugin from the registry or a URL
   */
  async install(nameOrUrl: string, version?: string): Promise<void> {
    console.log(`Installing plugin: ${nameOrUrl}${version ? `@${version}` : ''}`)

    let plugin: Plugin

    if (nameOrUrl.startsWith('http://') || nameOrUrl.startsWith('https://')) {
      // Install from URL
      plugin = await this.installFromUrl(nameOrUrl)
    }
    else if (nameOrUrl.startsWith('git://') || nameOrUrl.includes('github.com')) {
      // Install from Git
      plugin = await this.installFromGit(nameOrUrl)
    }
    else {
      // Install from registry
      plugin = await this.installFromRegistry(nameOrUrl, version)
    }

    const pluginDir = this.resolvePluginDir(plugin.name)

    // Verify plugin
    await this.verifyPlugin(plugin, pluginDir)

    // Update manifest
    this.manifest.plugins[plugin.name] = {
      version: plugin.version,
      enabled: true,
    }
    this.saveManifest()

    console.log(`✓ Installed ${plugin.name}@${plugin.version}`)
  }

  private async installFromRegistry(name: string, version?: string): Promise<Plugin> {
    validatePluginName(name)

    // Fetch plugin info from registry
    const registryUrl = `${this.manifest.registry}/plugins/${encodeURIComponent(name)}`
    assertHttpsUrl(registryUrl, 'Plugin registry URL')
    const response = await fetch(registryUrl)
    if (response.url) {
      assertHttpsUrl(response.url, 'Plugin registry redirect URL')
    }

    if (!response.ok) {
      throw new Error(`Plugin not found: ${name}`)
    }

    const entry: PluginRegistryEntry = await response.json()
    const targetVersion = version || entry.latest
    const versionInfo = entry.versions[targetVersion]

    if (!versionInfo) {
      throw new Error(`Version ${targetVersion} not found for plugin ${name}`)
    }

    // Download plugin
    const pluginDir = this.resolvePluginDir(name)
    mkdirSync(pluginDir, { recursive: true })

    const packageData = await fetchPluginPackage(versionInfo.url)

    // Verify checksum
    const checksum = await this.computeChecksum(packageData)
    if (checksum !== versionInfo.checksum) {
      throw new Error('Plugin checksum mismatch - download may be corrupted')
    }

    // Extract package (validates archive entries first so a hostile tar
    // can't write outside pluginDir).
    const tarPath = join(pluginDir, 'package.tgz')
    writeFileSync(tarPath, Buffer.from(packageData))
    try {
      safeExtractTar(tarPath, pluginDir)
    }
    finally {
      if (existsSync(tarPath)) {
        rmSync(tarPath, { force: true })
      }
    }

    // Load plugin manifest
    const pluginManifest: Plugin = JSON.parse(
      readFileSync(join(pluginDir, 'craft-plugin.json'), 'utf-8')
    )
    validatePluginName(pluginManifest.name)

    return pluginManifest
  }

  private async installFromUrl(url: string): Promise<Plugin> {
    const packageData = await fetchPluginPackage(url)
    const tempDir = join(this.pluginsDir, `_temp_${Date.now()}_${Math.random().toString(36).slice(2, 8)}`)
    mkdirSync(tempDir, { recursive: true })

    const tarPath = join(tempDir, 'package.tgz')
    try {
      writeFileSync(tarPath, Buffer.from(packageData))
      try {
        safeExtractTar(tarPath, tempDir)
      }
      finally {
        if (existsSync(tarPath)) {
          rmSync(tarPath, { force: true })
        }
      }

      const pluginManifest: Plugin = JSON.parse(
        readFileSync(join(tempDir, 'craft-plugin.json'), 'utf-8')
      )

      // Validate name and ensure target directory stays strictly within pluginsDir
      const pluginDir = this.resolvePluginDir(pluginManifest.name)
      if (existsSync(pluginDir)) {
        rmSync(pluginDir, { recursive: true })
      }
      renameSync(tempDir, pluginDir)

      return pluginManifest
    }
    catch (error) {
      if (existsSync(tempDir)) {
        rmSync(tempDir, { recursive: true, force: true })
      }
      throw error
    }
  }

  private async installFromGit(url: string): Promise<Plugin> {
    const tempDir = join(this.pluginsDir, `_git_temp_${Date.now()}_${Math.random().toString(36).slice(2, 8)}`)

    // Validate URL scheme to prevent git option injection (e.g. --upload-pack)
    if (!/^(?:https?|git|ssh):\/\//i.test(url)) {
      throw new Error(`Unsupported git URL scheme for plugin install: ${url}`)
    }

    try {
      execFileSync('git', ['clone', '--depth', '1', '--', url, tempDir])

      const pluginManifest: Plugin = JSON.parse(
        readFileSync(join(tempDir, 'craft-plugin.json'), 'utf-8')
      )

      // Validate name and ensure target directory stays strictly within pluginsDir
      const pluginDir = this.resolvePluginDir(pluginManifest.name)

      // Remove .git directory
      const gitDir = join(tempDir, '.git')
      if (existsSync(gitDir)) {
        rmSync(gitDir, { recursive: true, force: true })
      }

      // Move to proper location
      if (existsSync(pluginDir)) {
        rmSync(pluginDir, { recursive: true })
      }
      renameSync(tempDir, pluginDir)

      return pluginManifest
    }
    catch (error) {
      if (existsSync(tempDir)) {
        rmSync(tempDir, { recursive: true, force: true })
      }
      throw error
    }
  }

  private async computeChecksum(data: ArrayBuffer): Promise<string> {
    const hashBuffer = await crypto.subtle.digest('SHA-256', data)
    const hashArray = Array.from(new Uint8Array(hashBuffer))
    return hashArray.map((b) => b.toString(16).padStart(2, '0')).join('')
  }

  private async verifyPlugin(plugin: Plugin, pluginDir: string): Promise<void> {
    validatePluginName(plugin.name)

    // Check main file stays inside pluginDir and exists
    const mainPath = resolveContainedPath(pluginDir, plugin.main, 'Plugin main file')
    if (!existsSync(mainPath)) {
      throw new Error(`Plugin main file not found: ${plugin.main}`)
    }

    // Validate hook paths stay strictly inside pluginDir
    if (plugin.hooks) {
      for (const [hookName, hookRel] of Object.entries(plugin.hooks)) {
        if (hookRel !== undefined) {
          resolveContainedPath(pluginDir, hookRel, `Plugin hook "${hookName}"`)
        }
      }
    }

    // Validate permissions are allowed
    const allowedPermissions: PluginPermission[] = [
      'fs:read',
      'fs:write',
      'net:fetch',
      'net:listen',
      'process:spawn',
      'env:read',
      'clipboard',
    ]

    for (const permission of plugin.permissions) {
      if (!allowedPermissions.includes(permission)) {
        throw new Error(`Unknown permission requested: ${permission}`)
      }
    }

    console.log(`Plugin ${plugin.name} requests permissions: ${plugin.permissions.join(', ')}`)
  }

  /**
   * Uninstall a plugin
   */
  async uninstall(name: string): Promise<void> {
    const pluginDir = this.resolvePluginDir(name)
    if (!this.manifest.plugins[name]) {
      throw new Error(`Plugin not installed: ${name}`)
    }

    if (existsSync(pluginDir)) {
      rmSync(pluginDir, { recursive: true })
    }

    delete this.manifest.plugins[name]
    this.saveManifest()

    console.log(`✓ Uninstalled ${name}`)
  }

  /**
   * Enable a plugin
   */
  enable(name: string): void {
    this.resolvePluginDir(name)
    if (!this.manifest.plugins[name]) {
      throw new Error(`Plugin not installed: ${name}`)
    }

    this.manifest.plugins[name].enabled = true
    this.saveManifest()
    console.log(`✓ Enabled ${name}`)
  }

  /**
   * Disable a plugin
   */
  disable(name: string): void {
    this.resolvePluginDir(name)
    if (!this.manifest.plugins[name]) {
      throw new Error(`Plugin not installed: ${name}`)
    }

    this.manifest.plugins[name].enabled = false
    this.saveManifest()
    console.log(`✓ Disabled ${name}`)
  }

  /**
   * List installed plugins
   */
  list(): Array<{ name: string; version: string; enabled: boolean }> {
    return Object.entries(this.manifest.plugins).map(([name, info]) => ({
      name,
      version: info.version,
      enabled: info.enabled,
    }))
  }

  /**
   * Update a plugin to the latest version
   */
  async update(name: string): Promise<void> {
    validatePluginName(name)
    if (!this.manifest.plugins[name]) {
      throw new Error(`Plugin not installed: ${name}`)
    }

    await this.install(name) // Will fetch latest
    console.log(`✓ Updated ${name}`)
  }

  /**
   * Update all plugins
   */
  async updateAll(): Promise<void> {
    const plugins = Object.keys(this.manifest.plugins)
    for (const name of plugins) {
      await this.update(name)
    }
  }

  /**
   * Run a plugin hook
   */
  async runHook(hookName: keyof PluginHooks, context: Record<string, unknown>): Promise<void> {
    for (const [name, info] of Object.entries(this.manifest.plugins)) {
      if (!info.enabled) continue

      let pluginDir: string
      try {
        pluginDir = this.resolvePluginDir(name)
      }
      catch (error) {
        this.emit('plugin:error', { name, hookName, error })
        continue
      }
      const manifestPath = join(pluginDir, 'craft-plugin.json')

      if (!existsSync(manifestPath)) continue

      const plugin: Plugin = JSON.parse(readFileSync(manifestPath, 'utf-8'))

      if (plugin.hooks?.[hookName]) {
        const hookPath = resolveContainedPath(pluginDir, plugin.hooks[hookName]!, `Plugin hook "${hookName}"`)
        if (existsSync(hookPath)) {
          console.log(`Running ${name} ${hookName} hook...`)
          try {
            const hook = await import(hookPath)
            if (typeof hook.default === 'function') {
              await hook.default(context)
            }
          }
          catch (error) {
            console.error(`Error running ${name} ${hookName} hook:`, error)
            // Surface the failure so subscribers can react (e.g. show a UI
            // toast or fail the build) — previously a crashing plugin only
            // logged and continued silently.
            this.emit('plugin:error', { name, hookName, error })
          }
        }
      }
    }
  }

  /**
   * Search plugins in registry
   */
  async search(query: string): Promise<PluginRegistryEntry[]> {
    const response = await fetch(`${this.manifest.registry}/search?q=${encodeURIComponent(query)}`)
    if (!response.ok) {
      throw new Error('Failed to search plugin registry')
    }

    const results: { plugins: PluginRegistryEntry[] } = await response.json()
    return results.plugins
  }

  /**
   * Get plugin info
   */
  async info(name: string): Promise<PluginRegistryEntry> {
    validatePluginName(name)
    const response = await fetch(`${this.manifest.registry}/plugins/${encodeURIComponent(name)}`)
    if (!response.ok) {
      throw new Error(`Plugin not found: ${name}`)
    }

    return response.json()
  }
}

// CLI Commands
export async function pluginCommand(args: string[]): Promise<void> {
  const [subcommand, ...rest] = args
  const manager = new PluginManager(process.cwd())

  switch (subcommand) {
    case 'add':
    case 'install':
      if (!rest[0]) {
        console.error('Usage: craft plugin add <name|url> [version]')
        process.exit(1)
      }
      await manager.install(rest[0], rest[1])
      break

    case 'remove':
    case 'uninstall':
      if (!rest[0]) {
        console.error('Usage: craft plugin remove <name>')
        process.exit(1)
      }
      await manager.uninstall(rest[0])
      break

    case 'enable':
      if (!rest[0]) {
        console.error('Usage: craft plugin enable <name>')
        process.exit(1)
      }
      manager.enable(rest[0])
      break

    case 'disable':
      if (!rest[0]) {
        console.error('Usage: craft plugin disable <name>')
        process.exit(1)
      }
      manager.disable(rest[0])
      break

    case 'list':
    case 'ls':
      const plugins = manager.list()
      if (plugins.length === 0) {
        console.log('No plugins installed')
      }
else {
        console.log('Installed plugins:')
        for (const plugin of plugins) {
          const status = plugin.enabled ? '✓' : '○'
          console.log(`  ${status} ${plugin.name}@${plugin.version}`)
        }
      }
      break

    case 'update':
      if (rest[0]) {
        await manager.update(rest[0])
      }
else {
        await manager.updateAll()
      }
      break

    case 'search':
      if (!rest[0]) {
        console.error('Usage: craft plugin search <query>')
        process.exit(1)
      }
      const results = await manager.search(rest.join(' '))
      if (results.length === 0) {
        console.log('No plugins found')
      }
else {
        console.log('Search results:')
        for (const plugin of results) {
          console.log(`  ${plugin.name} - ${plugin.description}`)
        }
      }
      break

    case 'info':
      if (!rest[0]) {
        console.error('Usage: craft plugin info <name>')
        process.exit(1)
      }
      const info = await manager.info(rest[0])
      console.log(`Name: ${info.name}`)
      console.log(`Description: ${info.description}`)
      console.log(`Latest: ${info.latest}`)
      console.log(`Versions: ${Object.keys(info.versions).join(', ')}`)
      break

    default:
      console.log(`
Craft Plugin Manager

Usage: craft plugin <command> [args]

Commands:
  add <name|url> [version]  Install a plugin
  remove <name>             Uninstall a plugin
  enable <name>             Enable a plugin
  disable <name>            Disable a plugin
  list                      List installed plugins
  update [name]             Update plugin(s)
  search <query>            Search plugin registry
  info <name>               Show plugin info
`)
  }
}

export default PluginManager
