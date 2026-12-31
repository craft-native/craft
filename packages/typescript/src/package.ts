/**
 * Craft Packaging API
 *
 * Enables users to create installers for their Craft applications
 * across all platforms (macOS, Windows, Linux)
 */

import { writeInstallerLayout } from './installer-layout.js'
import { getInstallerBackground, installerBackgroundFile } from './installer-background.js'
import type { WindowOptions } from './types.js'
import { spawn, spawnSync } from 'child_process'
import { createHash } from 'crypto'
import {
  chmodSync,
  closeSync,
  copyFileSync,
  cpSync,
  existsSync,
  lstatSync,
  mkdirSync,
  openSync,
  readFileSync,
  readSync,
  readdirSync,
  rmSync,
  symlinkSync,
  writeFileSync,
} from 'fs'
import { basename, dirname, join, resolve } from 'path'
import * as zlib from 'zlib'
import { createTempDir, removeTempDir } from './temp-dir.js'

/** Runtime packages required by the default Linux DEB, including notify-send. */
export const DEFAULT_DEB_DEPENDENCIES = ['libgtk-3-0', 'libwebkit2gtk-4.1-0', 'libnotify-bin'] as const

const SAFE_LINUX_PACKAGE_NAME_RE = /^[a-z0-9._+-]+$/

/**
 * Derive a valid Debian / RPM / AppImage package and executable slug from a
 * display name (e.g. `"The Settlers III Remake"` -> `"the-settlers-iii-remake"`).
 * When an explicit `packageName` is provided it is validated strictly without
 * rewriting so typos or unsafe characters fail loudly.
 */
export function linuxPackageSlug(name: string, explicitPackageName?: string): string {
  if (explicitPackageName !== undefined) {
    validatePackageName(explicitPackageName, 'Linux package name')
    const normalized = explicitPackageName.toLowerCase()
    if (!SAFE_LINUX_PACKAGE_NAME_RE.test(normalized)) {
      throw new Error(`Linux package name must match ${SAFE_LINUX_PACKAGE_NAME_RE} (got: ${normalized})`)
    }
    return normalized
  }
  validatePackageName(name, 'Linux package name')
  const slug = name
    .trim()
    .toLowerCase()
    .replace(/[^a-z0-9._+-]+/g, '-')
    .replace(/-+/g, '-')
    .replace(/^-+|-+$/g, '')
  if (!slug || !SAFE_LINUX_PACKAGE_NAME_RE.test(slug)) {
    throw new Error(`Linux package name must produce a valid slug matching ${SAFE_LINUX_PACKAGE_NAME_RE} (got: ${JSON.stringify(name)})`)
  }
  return slug
}

const PACKAGE_NAME_FORBIDDEN_RE = /[/\\\u0000\r\n"'$`]/

/**
 * Validate a package, bundle, or binary name against path traversal,
 * directory separators, control characters, quotes, and shell expansion
 * metacharacters before interpolating it into paths or installer scripts.
 */
export function validatePackageName(name: string, label: string = 'Package name'): void {
  if (typeof name !== 'string' || name.trim().length === 0) {
    throw new Error(`${label} must be a non-empty string`)
  }
  if (name === '.' || name === '..' || name.includes('..')) {
    throw new Error(`${label} must not contain path traversal (".."): ${JSON.stringify(name)}`)
  }
  if (PACKAGE_NAME_FORBIDDEN_RE.test(name)) {
    throw new Error(
      `${label} contains disallowed characters (/, \\, NUL, CR, LF, quotes, $, or backtick): ${JSON.stringify(name)}`,
    )
  }
}

// Dependency-free ZIP writer. Craft used to pull `archiver` (→ archiver-utils →
// lazystream → readable-stream) solely to zip a single Windows binary; that
// transitive tree is heavy and broke downstream installs (lazystream requires
// the removed `readable-stream/passthrough` subpath). Bun/Node ship raw DEFLATE
// via node:zlib, so we assemble the ZIP container ourselves.
let crc32Table: Uint32Array | null = null

function getCrc32Table(): Uint32Array {
  if (crc32Table) return crc32Table
  const table = new Uint32Array(256)
  for (let n = 0; n < 256; n++) {
    let c = n
    for (let k = 0; k < 8; k++)
      c = c & 1 ? 0xEDB88320 ^ (c >>> 1) : c >>> 1
    table[n] = c >>> 0
  }
  crc32Table = table
  return table
}

function crc32(data: Uint8Array): number {
  const nativeCrc32 = (zlib as unknown as { crc32?: (input: Uint8Array) => number }).crc32
  if (typeof nativeCrc32 === 'function') {
    return nativeCrc32(data) >>> 0
  }
  const table = getCrc32Table()
  let c = 0xFFFFFFFF
  for (let i = 0; i < data.length; i++)
    c = table[(c ^ data[i]) & 0xFF] ^ (c >>> 8)
  return (c ^ 0xFFFFFFFF) >>> 0
}

/** DOS-format date/time for ZIP local/central headers. */
function dosDateTime(d: Date): { time: number; date: number } {
  const time = (d.getHours() << 11) | (d.getMinutes() << 5) | (d.getSeconds() >> 1)
  const date = ((d.getFullYear() - 1980) << 9) | ((d.getMonth() + 1) << 5) | d.getDate()
  return { time: time & 0xFFFF, date: date & 0xFFFF }
}

/**
 * Build a ZIP archive (DEFLATE, level 9) from in-memory entries. Emits the
 * standard container: one local-file-header + data record per entry, a central
 * directory, and the end-of-central-directory record. No external dependencies.
 */
function buildZip(entries: Array<{ name: string; data: Uint8Array }>): Buffer {
  const { time, date } = dosDateTime(new Date())
  const locals: Buffer[] = []
  const central: Buffer[] = []
  let offset = 0

  for (const entry of entries) {
    const nameBytes = Buffer.from(entry.name, 'utf8')
    const compressed = zlib.deflateRawSync(entry.data, { level: 9 })
    const crc = crc32(entry.data)

    const lfh = Buffer.alloc(30)
    lfh.writeUInt32LE(0x04034B50, 0) // local file header signature
    lfh.writeUInt16LE(20, 4) // version needed to extract
    lfh.writeUInt16LE(0x0800, 6) // general-purpose bit flag (bit 11: UTF-8 filename)
    lfh.writeUInt16LE(8, 8) // compression method: deflate
    lfh.writeUInt16LE(time, 10)
    lfh.writeUInt16LE(date, 12)
    lfh.writeUInt32LE(crc, 14)
    lfh.writeUInt32LE(compressed.length, 18)
    lfh.writeUInt32LE(entry.data.length, 22)
    lfh.writeUInt16LE(nameBytes.length, 26)
    lfh.writeUInt16LE(0, 28) // extra field length
    locals.push(lfh, nameBytes, compressed)

    const cdh = Buffer.alloc(46)
    cdh.writeUInt32LE(0x02014B50, 0) // central directory header signature
    cdh.writeUInt16LE(20, 4) // version made by
    cdh.writeUInt16LE(20, 6) // version needed to extract
    cdh.writeUInt16LE(0x0800, 8) // general-purpose bit flag (bit 11: UTF-8 filename)
    cdh.writeUInt16LE(8, 10) // compression method
    cdh.writeUInt16LE(time, 12)
    cdh.writeUInt16LE(date, 14)
    cdh.writeUInt32LE(crc, 16)
    cdh.writeUInt32LE(compressed.length, 20)
    cdh.writeUInt32LE(entry.data.length, 24)
    cdh.writeUInt16LE(nameBytes.length, 28)
    cdh.writeUInt16LE(0, 30) // extra field length
    cdh.writeUInt16LE(0, 32) // file comment length
    cdh.writeUInt16LE(0, 34) // disk number start
    cdh.writeUInt16LE(0, 36) // internal file attributes
    cdh.writeUInt32LE(0, 38) // external file attributes
    cdh.writeUInt32LE(offset, 42) // relative offset of local header
    central.push(cdh, nameBytes)

    offset += lfh.length + nameBytes.length + compressed.length
  }

  const centralBuf = Buffer.concat(central)
  const eocd = Buffer.alloc(22)
  eocd.writeUInt32LE(0x06054B50, 0) // end of central directory signature
  eocd.writeUInt16LE(0, 4) // number of this disk
  eocd.writeUInt16LE(0, 6) // disk where central directory starts
  eocd.writeUInt16LE(entries.length, 8) // central directory records on this disk
  eocd.writeUInt16LE(entries.length, 10) // total central directory records
  eocd.writeUInt32LE(centralBuf.length, 12) // size of central directory
  eocd.writeUInt32LE(offset, 16) // offset of central directory
  eocd.writeUInt16LE(0, 20) // comment length
  return Buffer.concat([...locals, centralBuf, eocd])
}

export interface PackageConfig {
  /** Application name */
  name: string

  /** Application version (semver) */
  version: string

  /** Application description */
  description?: string

  /** Author/Maintainer */
  author?: string

  /** Homepage URL */
  homepage?: string

  /** Path to application binary */
  binaryPath: string

  /** Path to application icon (platform-specific formats) */
  iconPath?: string

  /** Output directory for installers */
  outDir?: string

  /** Bundle identifier (macOS/iOS) */
  bundleId?: string

  /** Platforms to build for */
  platforms?: Array<'macos' | 'windows' | 'linux'>

  /** macOS-specific options */
  macos?: {
    /** Preserve a prebuilt .app, including its resources and Info.plist. */
    appBundlePath?: string

    /** Use existing notarytool credentials stored in the macOS keychain. */
    notaryKeychainProfile?: string

    /** App Store Connect API-key authentication for notarization. */
    notaryApiKey?: { path: string; keyId: string; issuer: string }

    /** Create DMG installer */
    dmg?: boolean

    /** Create PKG installer */
    pkg?: boolean

    /**
     * Build the PKG as a Mac App Store submission with `productbuild` instead
     * of a plain `pkgbuild` installer. Requires `installerIdentity`, and the
     * app itself must be signed with a `3rd Party Mac Developer Application`
     * identity plus a `.provisionprofile`.
     */
    appStore?: boolean

    /** Application code signing identity, e.g. "Developer ID Application: Acme (TEAMID)" */
    signIdentity?: string

    /** Installer code signing identity, e.g. "3rd Party Mac Developer Installer: Acme (TEAMID)" */
    installerIdentity?: string

    /** Path to the entitlements plist applied when signing the app */
    entitlements?: string

    /** Entitlements for bundled helper executables, separate from the main app. */
    helperEntitlements?: string

    /** Keychain containing the application and installer signing identities. */
    signingKeychain?: string

    /** Privacy manifest copied to `Contents/Resources/PrivacyInfo.xcprivacy`. */
    privacyManifest?: string

    /** Path to a `.provisionprofile` embedded as `Contents/embedded.provisionprofile` */
    provisioningProfile?: string

    /** Build number (`CFBundleVersion`). Defaults to `version`. */
    buildNumber?: string

    /** `LSApplicationCategoryType`, e.g. "public.app-category.utilities" — required by the App Store */
    category?: string

    /** `LSMinimumSystemVersion`, e.g. "13.0" */
    minimumSystemVersion?: string

    /**
     * Menu bar app: sets `LSUIElement` so the app has no Dock icon and never
     * appears in the app switcher.
     */
    menuBarOnly?: boolean

    /** Notarize the app. Direct distribution only — App Store builds are notarized by Apple. */
    notarize?: boolean

    /** Apple ID for notarization */
    appleId?: string

    /** App-specific password */
    applePassword?: string

    /** Team ID for notarization. Required by `notarytool` alongside `appleId`. */
    teamId?: string

    /**
     * Native Craft provider for a server-backed app. Embeds a separately
     * identified agent app so AppKit, Accessibility and MenuBarAgent resolve
     * the GUI process to its own CFBundleExecutable.
     */
    nativeRuntimePath?: string

    /** Window settings for Craft's sandboxed App Store UI host. The compiled
     * binary becomes its inherited backend and implements the bundle protocol.
     */
    nativeWindow?: Pick<WindowOptions,
      'width' | 'height' | 'x' | 'y' | 'headless' | 'systemTray' | 'keepRunning'
      | 'hideDockIcon' | 'titlebarHidden' | 'frameless' | 'transparent'
      | 'alwaysOnTop' | 'resizable' | 'darkMode' | 'trayPopover'>

    /**
     * Extra executables copied into `Contents/MacOS/` beside the app binary.
     *
     * Use nativeRuntimePath for the GUI provider. This option is for non-GUI
     * command line helpers, resolved beside process.execPath.
     */
    additionalExecutables?: string[]

    /**
     * URL schemes the app registers as a handler for — `['myapp']` makes
     * `myapp://…` open it.
     *
     * Emitted as `CFBundleURLTypes`. Without this key macOS never dispatches
     * a URL to the app at all, so Craft's receive path (the `kAEGetURL`
     * AppleEvent handler behind `craft.deepLink`) can be fully working and
     * still never hear anything.
     *
     * Schemes are matched case-insensitively by LaunchServices and are
     * global to the machine: pick something specific to the app, not `app`
     * or `open`.
     */
    urlSchemes?: string[]
  }

  /** Windows-specific options */
  windows?: {
    /** Create MSI installer */
    msi?: boolean

    /** Create ZIP archive */
    zip?: boolean

    /** Files installed beside the executable (for example WebView2Loader.dll) */
    additionalFiles?: string[]

    /** Custom URI schemes registered by the MSI installer */
    urlSchemes?: string[]

    /** App page loaded when the MSI shortcut or a registered URI starts Craft. */
    launchUrl?: string

    /** Architecture encoded in MSI metadata (defaults to the native host) */
    architecture?: 'x86' | 'x64' | 'arm64'

    /** Code signing certificate */
    certificatePath?: string

    /** Certificate password */
    certificatePassword?: string
  }

  /** Linux-specific options */
  linux?: {
    /** Explicit lowercase package/binary slug (defaults to a slugified version of `name`). */
    packageName?: string

    /** Create DEB package */
    deb?: boolean

    /** Custom URI schemes advertised by the DEB desktop entry */
    urlSchemes?: string[]

    /** App page loaded when the DEB desktop entry starts Craft. */
    launchUrl?: string

    /** Create RPM package */
    rpm?: boolean

    /** Create AppImage */
    appImage?: boolean

    /** Target Linux CPU architecture (defaults to host arch). */
    arch?: 'amd64' | 'arm64' | 'x64' | 'x86_64' | 'aarch64'

    /** Desktop categories */
    categories?: string[]

    /** Dependencies (Debian); replaces the defaults, including libnotify-bin */
    debDependencies?: string[]

    /** Dependencies (RPM) */
    rpmDependencies?: string[]
  }
}

interface MSIOptions {
  name: string
  version: string
  binaryPath: string
  outputPath: string
  manufacturer: string
  architecture: 'x86' | 'x64' | 'arm64'
  additionalFiles?: string[]
  urlSchemes?: string[]
  launchUrl?: string
  certificatePath?: string
  certificatePassword?: string
}

export interface PackageResult {
  success: boolean
  platform: string
  format: string
  outputPath?: string
  error?: string
}

export function formatPackagingCommandError(tool: string, code: number | null, stdout: string, stderr: string): string {
  const detail = `${stdout}${stderr}`.trim()
  return `${tool} exited with code ${code}${detail ? `: ${detail}` : ''}`
}

/**
 * Package a Craft application for distribution
 */
export async function packageApp(config: PackageConfig): Promise<PackageResult[]> {
  const results: PackageResult[] = []

  // Validate config
  validatePackageName(config.name, 'Package name')
  if (!config.binaryPath || !existsSync(config.binaryPath)) {
    throw new Error(`Binary not found: ${config.binaryPath}`)
  }

  // Default platforms: current platform only
  const platforms = config.platforms || [detectPlatform()]

  // Create output directory
  const outDir = config.outDir || join(process.cwd(), 'dist')
  if (!existsSync(outDir)) {
    mkdirSync(outDir, { recursive: true })
  }

  // Package for each platform
  for (const platform of platforms) {
    switch (platform) {
      case 'macos':
        results.push(...await packageMacOS(config, outDir))
        break
      case 'windows':
        results.push(...await packageWindows(config, outDir))
        break
      case 'linux':
        results.push(...await packageLinux(config, outDir))
        break
    }
  }

  return results
}

/** Select the public-only runtime shipped beside Pantry's direct runtime.
 * App Store packaging fails closed if an older provider has no public build.
 */
export function macOSAppStoreRuntimePath(providerPath: string): string {
  const providerName = basename(providerPath)
  const storeName = providerName.startsWith('craft-webview') ? 'craft-webview-app-store' : 'craft-app-store'
  const runtime = providerName === storeName ? providerPath : join(dirname(providerPath), storeName)
  if (!existsSync(runtime))
    throw new Error('App Store packaging requires Pantry’s craft-app-store runtime. Upgrade Craft with Pantry before building.')
  const bytes = readFileSync(runtime)
  const privateMarkers = ['MenuBarClientCore', 'MBAssessmentMode', 'developerExtrasEnabled', 'javaScriptCanAccessClipboard', 'drawsBackground']
  if (privateMarkers.some(marker => bytes.includes(Buffer.from(marker))))
    throw new Error('App Store packaging refused a runtime that includes private platform APIs.')
  const probe = spawnSync(runtime, ['--distribution'], { encoding: 'utf8', timeout: 10_000 })
  if (probe.status !== 0 || probe.stdout.trim() !== 'app-store')
    throw new Error('App Store packaging refused a runtime that includes private platform APIs.')
  return runtime
}

/**
 * Package for macOS (DMG + PKG)
 */
async function packageMacOS(config: PackageConfig, outDir: string): Promise<PackageResult[]> {
  const results: PackageResult[] = []
  const { name, version, bundleId = `com.myapp.${name.toLowerCase()}` } = config
  const opts = config.macos || {}

  // App Store builds run sandboxed, so they must not opt into the hardened
  // runtime; every other distribution channel requires it for notarization.
  const hardenedRuntime = !opts.appStore

  if (opts.appStore && (!opts.entitlements || !opts.provisioningProfile))
    return [{ success: false, platform: 'macos', format: 'app', error: 'App Store packaging requires macos.entitlements and macos.provisioningProfile' }]

  let nativeRuntimePath = opts.nativeRuntimePath
  if (opts.appStore && nativeRuntimePath) {
    try {
      nativeRuntimePath = macOSAppStoreRuntimePath(nativeRuntimePath)
    }
    catch (error) {
      return [{ success: false, platform: 'macos', format: 'app', error: (error as Error).message }]
    }
  }

  // Create app bundle
  const appBundlePath = join(outDir, `${name}.app`)
  const appBundle = opts.appBundlePath
    ? copyMacOSAppBundle(opts.appBundlePath, appBundlePath)
    : createMacOSAppBundle({
    name,
    version,
    bundleId,
    buildNumber: opts.buildNumber,
    category: opts.category,
    minimumSystemVersion: opts.minimumSystemVersion,
    menuBarOnly: opts.menuBarOnly,
    urlSchemes: opts.urlSchemes,
    binaryPath: config.binaryPath,
    iconPath: config.iconPath,
    provisioningProfile: opts.provisioningProfile,
    additionalExecutables: opts.additionalExecutables,
    nativeRuntimePath,
    nativeHost: opts.appStore === true && Boolean(nativeRuntimePath),
    nativeWindow: opts.nativeWindow,
    outputPath: appBundlePath,
  })

  if (!appBundle.success) {
    results.push({
      success: false,
      platform: 'macos',
      format: 'app',
      error: appBundle.error,
    })
    return results
  }

  // Apply distribution metadata to complete prebuilt bundles too, before signing.
  try {
    const contents = join(appBundlePath, 'Contents')
    if (opts.appStore && opts.appBundlePath && existsSync(join(contents, 'Resources', 'craft.json'))) {
      if (!nativeRuntimePath)
        throw new Error('App Store packaging of a prebuilt Craft bundle requires macos.nativeRuntimePath from Pantry.')
      const plist = join(contents, 'Info.plist')
      const executable = spawnSync('plutil', ['-extract', 'CFBundleExecutable', 'raw', '-o', '-', plist], { encoding: 'utf8' })
      const name = executable.stdout.trim()
      if (executable.status !== 0 || !name || basename(name) !== name || name === '.' || name === '..')
        throw new Error('Prebuilt Craft bundle has an invalid CFBundleExecutable')
      copyFileSync(nativeRuntimePath, join(contents, 'MacOS', name))
      chmodSync(join(contents, 'MacOS', name), 0o755)
    }
    if (opts.provisioningProfile) {
      const profile = join(contents, 'embedded.provisionprofile')
      copyFileSync(opts.provisioningProfile, profile)
      // Profiles are public bundle assets. A private input's 0600 mode would
      // become root-only when productbuild installs the app, breaking trust.
      chmodSync(profile, 0o644)
    }
    if (opts.privacyManifest)
      copyFileSync(opts.privacyManifest, join(contents, 'Resources', 'PrivacyInfo.xcprivacy'))
    // Fresh bundles already receive these fields from macOSInfoPlist.
    // Only a preserved plist needs native editing before signing.
    if (opts.appBundlePath) {
      const metadata: Record<string, string | boolean | undefined> = {
        CFBundleVersion: opts.buildNumber,
        LSApplicationCategoryType: opts.category,
        LSMinimumSystemVersion: opts.minimumSystemVersion,
        LSUIElement: opts.menuBarOnly,
      }
      if (config.iconPath) {
        const icon = basename(config.iconPath)
        copyFileSync(config.iconPath, join(contents, 'Resources', icon))
        metadata.CFBundleIconFile = icon
      }
      for (const [key, value] of Object.entries(metadata)) {
        if (value === undefined) continue
        const result = await runTool('plutil', ['-replace', key, typeof value === 'boolean' ? '-bool' : '-string', String(value), join(contents, 'Info.plist')])
        if (!result.success) throw new Error(result.error)
      }
    }
    if (opts.signIdentity) {
      await signMacOSAppBundle(appBundlePath, bundleId, opts, hardenedRuntime)
    }
    else if (opts.appStore) {
      throw new Error('App Store packaging requires macos.signIdentity (a "3rd Party Mac Developer Application" identity)')
    }
  }
  catch (error) {
    return [{ success: false, platform: 'macos', format: 'app', error: (error as Error).message }]
  }

  // Staple the app itself before copying it into any container. A ticket on
  // the DMG alone is lost when an updater extracts the bundle for replacement.
  if (opts.notarize && !opts.appStore) {
    const notarized = await notarizeIfRequested(opts, appBundlePath, 'app')
    results.push(...notarized)
    if (notarized.some(result => !result.success)) return results
  }

  results.push({ success: true, platform: 'macos', format: 'app', outputPath: appBundlePath })

  // Create DMG
  if (opts.dmg !== false) {
    const outputPath = join(outDir, `${name}-${version}.dmg`)
    let dmgResult = await createDiskImage({ appBundlePath, outputPath, volumeName: name })
    // The disk image is its own distribution artifact. Its signature must be
    // present before notarization so Gatekeeper can assess the downloaded
    // container independently of the signed application inside it.
    if (dmgResult.success && opts.signIdentity) {
      const signed = await runTool('codesign', codesignArguments({
        path: outputPath, identity: opts.signIdentity, keychain: opts.signingKeychain,
        hardenedRuntime: false, deep: false,
      }))
      const verified = signed.success
        ? await runTool('codesign', ['--verify', '--strict', outputPath])
        : signed
      if (!verified.success)
        dmgResult = { success: false, error: verified.error }
    }
    results.push({
      success: dmgResult.success,
      platform: 'macos',
      format: 'dmg',
      outputPath: dmgResult.outputPath,
      error: dmgResult.error,
    })
    if (dmgResult.success)
      results.push(...await notarizeIfRequested(opts, outputPath, 'dmg'))
  }

  // Create PKG
  if (opts.pkg || opts.appStore) {
    const outputPath = join(outDir, `${name}-${version}.pkg`)
    const pkgResult = await createPKG({
      appBundlePath,
      outputPath,
      identifier: bundleId,
      version,
      appStore: opts.appStore === true,
      installerIdentity: opts.installerIdentity,
      signingKeychain: opts.signingKeychain,
    })
    results.push({
      success: pkgResult.success,
      platform: 'macos',
      format: opts.appStore ? 'pkg (app store)' : 'pkg',
      outputPath: pkgResult.outputPath,
      error: pkgResult.error,
    })
    // App Store submissions are notarized by Apple during review.
    if (pkgResult.success && !opts.appStore)
      results.push(...await notarizeIfRequested(opts, outputPath, 'pkg'))
  }

  return results
}

/**
 * Notarize and staple an artifact when `macos.notarize` is set. Returns the
 * result rows to append, or nothing when notarization was not requested.
 */
async function notarizeIfRequested(
  opts: NonNullable<PackageConfig['macos']>,
  artifactPath: string,
  format: string,
): Promise<PackageResult[]> {
  if (!opts.notarize)
    return []

  if (!opts.notaryKeychainProfile && !opts.notaryApiKey) {
    return [{
      success: false,
      platform: 'macos',
      format: `${format} (notarize)`,
      error: opts.applePassword
        ? 'Notarization refuses plaintext applePassword on argv; configure macos.notaryKeychainProfile or macos.notaryApiKey instead'
        : 'Notarization requires a keychain profile or App Store Connect API key',
    }]
  }

  // notarytool accepts archives, not a raw .app directory. Preserve the
  // signed bundle with Apple's archive tool, then attach its returned ticket
  // to the original bundle before it is distributed.
  const scratch = format === 'app' ? createTempDir('craft-notarize-') : undefined
  try {
    const submission = scratch ? join(scratch, 'app.zip') : artifactPath
    if (scratch) {
      const zipped = await runTool('ditto', ['-c', '-k', '--keepParent', artifactPath, submission])
      if (!zipped.success)
        return [{ success: false, platform: 'macos', format: `${format} (notarize)`, error: zipped.error }]
    }
    const submitted = await runTool('xcrun', notarytoolArguments({
      artifactPath: submission,
      appleId: opts.appleId,
      applePassword: opts.applePassword,
      teamId: opts.teamId,
      keychainProfile: opts.notaryKeychainProfile,
      apiKey: opts.notaryApiKey,
    }))
    if (!submitted.success)
      return [{ success: false, platform: 'macos', format: `${format} (notarize)`, error: submitted.error }]

    const stapled = await runTool('xcrun', ['stapler', 'staple', artifactPath])
    return [{
      success: stapled.success,
      platform: 'macos',
      format: `${format} (notarize)`,
      outputPath: stapled.success ? artifactPath : undefined,
      error: stapled.success ? undefined : stapled.error,
    }]
  }
  finally {
    if (scratch) removeTempDir(scratch)
  }
}

/**
 * Package for Windows (MSI + ZIP)
 */
async function packageWindows(config: PackageConfig, outDir: string): Promise<PackageResult[]> {
  const results: PackageResult[] = []
  const { name, version } = config
  const opts = config.windows || {}

  // Create MSI (if WiX available)
  if (opts.msi !== false) {
    const msiResult = await createMSI({
      name,
      version,
      binaryPath: config.binaryPath,
      outputPath: join(outDir, `${name}-${version}.msi`),
      manufacturer: config.author || 'Unknown',
      architecture: opts.architecture || windowsArchitecture(process.arch),
      additionalFiles: opts.additionalFiles,
      urlSchemes: opts.urlSchemes,
      launchUrl: opts.launchUrl,
      certificatePath: opts.certificatePath,
      certificatePassword: opts.certificatePassword,
    })
    results.push({
      success: msiResult.success,
      platform: 'windows',
      format: 'msi',
      outputPath: msiResult.outputPath,
      error: msiResult.error,
    })
  }

  // Create ZIP (fallback)
  if (opts.zip || opts.msi === false) {
    const zipResult = await createZIP({
      name,
      version,
      manufacturer: config.author || 'Unknown',
      binaryPath: config.binaryPath,
      additionalFiles: opts.additionalFiles,
      outputPath: join(outDir, `${name}-${version}-windows.zip`),
    })
    results.push({
      success: zipResult.success,
      platform: 'windows',
      format: 'zip',
      outputPath: zipResult.outputPath,
      error: zipResult.error,
    })
  }

  return results
}

export function normalizeLinuxArch(arch?: string): {
  debArch: 'amd64' | 'arm64'
  rpmArch: 'x86_64' | 'aarch64'
  appImageArch: 'x86_64' | 'aarch64'
} {
  const raw = (arch || process.arch).toLowerCase()
  if (raw === 'arm64' || raw === 'aarch64') {
    return { debArch: 'arm64', rpmArch: 'aarch64', appImageArch: 'aarch64' }
  }
  return { debArch: 'amd64', rpmArch: 'x86_64', appImageArch: 'x86_64' }
}

/**
 * Package for Linux (DEB + RPM + AppImage)
 */
async function packageLinux(config: PackageConfig, outDir: string): Promise<PackageResult[]> {
  const results: PackageResult[] = []
  const { name, version } = config
  const opts = config.linux || {}
  const linuxArch = normalizeLinuxArch(opts.arch)
  let pkgSlug: string
  try {
    pkgSlug = linuxPackageSlug(name, opts.packageName)
  }
  catch (error) {
    const message = error instanceof Error ? error.message : String(error)
    return [{ success: false, platform: 'linux', format: 'linux', error: message }]
  }

  // Create DEB
  if (opts.deb !== false) {
    const debResult = await createDEB({
      name,
      packageName: pkgSlug,
      version,
      arch: linuxArch.debArch,
      binaryPath: config.binaryPath,
      outputPath: join(outDir, `${pkgSlug}_${version}_${linuxArch.debArch}.deb`),
      description: config.description || '',
      maintainer: config.author || 'Unknown',
      // The Linux notification bridge invokes notify-send. An installed app
      // needs its provider even on a minimal desktop without it preinstalled.
      dependencies: opts.debDependencies || [...DEFAULT_DEB_DEPENDENCIES],
      categories: opts.categories,
      iconPath: config.iconPath,
      urlSchemes: opts.urlSchemes,
      launchUrl: opts.launchUrl,
    })
    results.push({
      success: debResult.success,
      platform: 'linux',
      format: 'deb',
      outputPath: debResult.outputPath,
      error: debResult.error,
    })
  }

  // Create RPM
  if (opts.rpm) {
    const rpmResult = await createRPM({
      name,
      packageName: pkgSlug,
      version,
      arch: linuxArch.rpmArch,
      binaryPath: config.binaryPath,
      outputPath: join(outDir, `${pkgSlug}-${version}-1.${linuxArch.rpmArch}.rpm`),
      description: config.description || '',
      requires: opts.rpmDependencies || ['gtk3', 'webkit2gtk3'],
      categories: opts.categories,
      urlSchemes: opts.urlSchemes,
      launchUrl: opts.launchUrl,
    })
    results.push({
      success: rpmResult.success,
      platform: 'linux',
      format: 'rpm',
      outputPath: rpmResult.outputPath,
      error: rpmResult.error,
    })
  }

  // Create AppImage
  if (opts.appImage) {
    const appImageResult = await createAppImage({
      name,
      packageName: pkgSlug,
      version,
      arch: linuxArch.appImageArch,
      binaryPath: config.binaryPath,
      outputPath: join(outDir, `${pkgSlug}-${version}-${linuxArch.appImageArch}.AppImage`),
      iconPath: config.iconPath,
      categories: opts.categories,
      urlSchemes: opts.urlSchemes,
      launchUrl: opts.launchUrl,
    })
    results.push({
      success: appImageResult.success,
      platform: 'linux',
      format: 'appimage',
      outputPath: appImageResult.outputPath,
      error: appImageResult.error,
    })
  }

  return results
}

export interface MacOSBundleMetadata {
  name: string
  /** Actual executable basename when it differs from the app's display name. */
  executableName?: string
  version: string
  bundleId: string
  /** `CFBundleVersion`. Defaults to `version`. */
  buildNumber?: string
  /** Basename of the `.icns` inside `Contents/Resources`, without the extension */
  iconName?: string
  category?: string
  minimumSystemVersion?: string
  /** Sets `LSUIElement` — no Dock icon, no app switcher entry */
  menuBarOnly?: boolean
  /** URL schemes the app handles, emitted as `CFBundleURLTypes` */
  urlSchemes?: string[]
}

/**
 * A URL scheme, as RFC 3986 defines one: a letter, then letters, digits, `+`,
 * `-` and `.`.
 *
 * Worth rejecting at package time rather than passing through, because the
 * failure is otherwise invisible: LaunchServices ignores a malformed scheme,
 * the app installs and runs, and links simply never arrive — which is the
 * exact shape of bug this key exists to fix.
 */
const URL_SCHEME = /^[a-z][a-z0-9+.-]*$/i

/**
 * `CFBundleURLTypes` for the schemes an app handles, or `null` if it handles
 * none.
 *
 * All the schemes go in one URL type. They are alternatives for reaching the
 * same app, not different kinds of document, so splitting them across several
 * dicts would only invent distinctions LaunchServices does not care about.
 */
export function urlTypesEntry(bundleId: string, schemes: readonly string[]): string | null {
  const unique = uniqueUrlSchemes(schemes)

  if (unique.length === 0) return null

  const list = unique.map(scheme => `          <string>${xml(scheme)}</string>`).join('\n')
  return `    <key>CFBundleURLTypes</key>
    <array>
      <dict>
        <key>CFBundleURLName</key>
        <string>${xml(bundleId)}</string>
        <key>CFBundleTypeRole</key>
        <string>Viewer</string>
        <key>CFBundleURLSchemes</key>
        <array>
${list}
        </array>
      </dict>
    </array>`
}

function uniqueUrlSchemes(schemes: readonly string[]): string[] {
  const seen = new Set<string>()
  const unique: string[] = []

  for (const scheme of schemes) {
    if (!URL_SCHEME.test(scheme))
      throw new Error(`Invalid URL scheme ${JSON.stringify(scheme)}: must start with a letter and contain only letters, digits, "+", "-" or "."`)
    // LaunchServices matches case-insensitively, so `MyApp` and `myapp` are
    // one scheme declared twice.
    const key = scheme.toLowerCase()
    if (seen.has(key)) continue
    seen.add(key)
    unique.push(scheme)
  }

  return unique
}

/** Desktop-entry URI association; the OS passes one URL as `%u`. */
function launchPageUrl(value: string): string {
  let url: URL
  try { url = new URL(value) }
  catch { throw new Error(`Invalid packaged app launch URL: ${JSON.stringify(value)}`) }
  if (!['http:', 'https:', 'file:'].includes(url.protocol))
    throw new Error(`Unsupported packaged app launch URL protocol: ${url.protocol}`)
  return url.href
}

function desktopExecArgument(value: string): string {
  // Desktop Entry Exec expands % field codes even inside quoted arguments.
  return `"${value.replaceAll('%', '%%').replaceAll('\\', '\\\\').replaceAll('"', '\\"').replaceAll('$', '\\$').replaceAll('`', '\\`')}"`
}

export function linuxDesktopEntry(
  name: string,
  binaryName: string,
  urlSchemes: readonly string[] = [],
  launchUrl?: string,
  categories?: readonly string[],
  icon?: string,
): string {
  validatePackageName(name, 'Desktop entry name')
  validatePackageName(binaryName, 'Desktop entry binary name')
  if (/\s/.test(binaryName)) {
    throw new Error(`Desktop entry binary name must not contain whitespace: ${JSON.stringify(binaryName)}`)
  }
  const schemes = uniqueUrlSchemes(urlSchemes)
  const page = launchUrl ? ` --url ${desktopExecArgument(launchPageUrl(launchUrl))}` : ''
  const cleanCategories = (categories ?? [])
    .map(c => c.replace(/[\r\n;]+/g, '').trim())
    .filter(Boolean)
  const categoryLine = `${(cleanCategories.length ? cleanCategories : ['Utility']).join(';')};`
  const iconLine = icon ? `Icon=${icon}\n` : ''
  return `[Desktop Entry]
Type=Application
Name=${name}
Exec=/usr/bin/${binaryName}${page}${schemes.length ? ' --deep-link %u' : ''}
Terminal=false
Categories=${categoryLine}
${iconLine}${schemes.length ? `MimeType=${schemes.map(scheme => `x-scheme-handler/${scheme.toLowerCase()};`).join('')}\n` : ''}`
}

/**
 * Render `Contents/Info.plist` for a macOS app bundle.
 *
 * Only the keys that were asked for are emitted, so a plain desktop app does
 * not carry menu-bar or App Store metadata it has no use for.
 */
export function macOSInfoPlist(metadata: MacOSBundleMetadata): string {
  const entries: Array<[string, string | true]> = [
    ['CFBundleExecutable', metadata.executableName || metadata.name],
    ['CFBundleIdentifier', metadata.bundleId],
    ['CFBundleName', metadata.name],
    ['CFBundleShortVersionString', metadata.version],
    ['CFBundleVersion', metadata.buildNumber || metadata.version],
    ['CFBundlePackageType', 'APPL'],
    ['NSHighResolutionCapable', true],
  ]

  if (metadata.iconName) entries.push(['CFBundleIconFile', metadata.iconName])
  if (metadata.category) entries.push(['LSApplicationCategoryType', metadata.category])
  if (metadata.minimumSystemVersion) entries.push(['LSMinimumSystemVersion', metadata.minimumSystemVersion])
  if (metadata.menuBarOnly) entries.push(['LSUIElement', true])

  const scalars = entries
    .map(([key, value]) => `    <key>${xml(key)}</key>\n${value === true ? '    <true/>' : `    <string>${xml(value)}</string>`}`)
    .join('\n')

  // Appended after the scalars rather than mixed in: it is the one entry whose
  // value is not a string or a boolean, and keeping the simple mapping above
  // simple is worth the extra line here.
  const urlTypes = urlTypesEntry(metadata.bundleId, metadata.urlSchemes || [])
  const body = urlTypes ? `${scalars}\n${urlTypes}` : scalars

  return `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
${body}
</dict>
</plist>`
}

/** Sign nested code first without applying the main app's sandbox to helpers. */
async function signMacOSAppBundle(
  app: string,
  bundleId: string,
  opts: NonNullable<PackageConfig['macos']>,
  hardenedRuntime: boolean,
): Promise<void> {
  const scratch = createTempDir('craft-sign-')
  try {
    let helperEntitlements = opts.helperEntitlements
    if (opts.appStore && !helperEntitlements) {
      helperEntitlements = join(scratch, 'inherit.plist')
      writeFileSync(helperEntitlements, '<?xml version="1.0"?><plist version="1.0"><dict><key>com.apple.security.app-sandbox</key><true/><key>com.apple.security.inherit</key><true/></dict></plist>')
    }
    const extracted = await runTool('plutil', ['-extract', 'CFBundleExecutable', 'raw', '-o', '-', join(app, 'Contents', 'Info.plist')])
    if (!extracted.success) throw new Error(extracted.error)
    const main = join(app, 'Contents', 'MacOS', extracted.stdout.trim())
    const sign = async (path: string, entitlements?: string, identifier?: string) => {
      const signed = await runTool('codesign', codesignArguments({ path, identity: opts.signIdentity!, entitlements, hardenedRuntime, identifier, keychain: opts.signingKeychain, deep: false }))
      if (!signed.success) throw new Error(signed.error)
    }
    const walk = async (directory: string): Promise<void> => {
      for (const entry of readdirSync(directory)) {
        const path = join(directory, entry)
        const stat = lstatSync(path)
        if (stat.isSymbolicLink()) continue
        if (stat.isDirectory()) {
          await walk(path)
          if (/\.(?:app|framework|xpc|appex|bundle)$/.test(entry))
            await sign(path, /\.(?:app|xpc|appex)$/.test(entry) ? helperEntitlements : undefined)
        }
        else if (path !== main && stat.isFile() && isMachO(path)) {
          const executable = (stat.mode & 0o111) !== 0 && !/\.(?:dylib|so)$/.test(entry)
          await sign(path, executable ? helperEntitlements : undefined, `${bundleId}.${entry}`)
        }
      }
    }
    await walk(join(app, 'Contents'))
    await sign(app, opts.entitlements)
    const verified = await runTool('codesign', ['--verify', '--deep', '--strict', app])
    if (!verified.success) throw new Error(verified.error)
  }
  finally { removeTempDir(scratch) }
}

function isMachO(path: string): boolean {
  const fd = openSync(path, 'r')
  try {
    const magic = Buffer.alloc(4)
    if (readSync(fd, magic, 0, 4, 0) !== 4) return false
    return [0xFEEDFACE, 0xCEFAEDFE, 0xFEEDFACF, 0xCFFAEDFE, 0xCAFEBABE, 0xBEBAFECA, 0xCAFEBABF, 0xBFBAFECA].includes(magic.readUInt32BE())
  }
  finally { closeSync(fd) }
}

/**
 * Build the `codesign` argument list for an app bundle.
 *
 * App Store builds are sandboxed and must *not* opt into the hardened runtime;
 * Developer ID builds must, or notarization rejects them.
 */
export function codesignArguments(opts: {
  path: string
  identity: string
  entitlements?: string
  hardenedRuntime?: boolean
  deep?: boolean
  identifier?: string
  keychain?: string
}): string[] {
  return [
    '--force',
    '--sign', opts.identity,
    // Ad-hoc signatures have no timestamp authority. They are useful for
    // local/CI installed-app smoke, while release identities keep timestamping.
    ...(opts.identity === '-' ? [] : ['--timestamp']),
    ...(opts.hardenedRuntime ? ['--options', 'runtime'] : []),
    ...(opts.entitlements ? ['--entitlements', opts.entitlements] : []),
    ...(opts.identifier ? ['--identifier', opts.identifier] : []),
    ...(opts.keychain ? ['--keychain', opts.keychain] : []),
    ...(opts.deep === false ? [] : ['--deep']),
    opts.path,
  ]
}

/** Build the `productbuild` argument list for a Mac App Store submission package. */
export function productbuildArguments(opts: {
  appBundlePath: string
  outputPath: string
  identity: string
  keychain?: string
}): string[] {
  return [
    '--component', opts.appBundlePath, '/Applications',
    '--sign', opts.identity,
    ...(opts.keychain ? ['--keychain', opts.keychain] : []),
    opts.outputPath,
  ]
}

/** Build the `xcrun notarytool submit` argument list for a DMG or PKG. */
export function notarytoolArguments(opts: {
  artifactPath: string
  appleId?: string
  applePassword?: string
  teamId?: string
  keychainProfile?: string
  apiKey?: { path: string; keyId: string; issuer: string }
}): string[] {
  const base = ['notarytool', 'submit', opts.artifactPath, '--wait']
  if (opts.keychainProfile) return [...base, '--keychain-profile', opts.keychainProfile]
  if (opts.apiKey) return [...base, '--key', opts.apiKey.path, '--key-id', opts.apiKey.keyId, '--issuer', opts.apiKey.issuer]
  if (opts.applePassword) {
    throw new Error(
      'Refusing to pass macOS notarization password via --password on argv. '
      + 'Store credentials with `xcrun notarytool store-credentials <profile>` and pass `keychainProfile`, or use `apiKey`.',
    )
  }
  throw new Error('Notarization credentials are incomplete: provide keychainProfile or apiKey')
}

/** Copy a complete build before signing; never rebuild it from one executable. */
function copyMacOSAppBundle(source: string, destination: string): { success: boolean; error?: string } {
  try {
    const info = join(source, 'Contents', 'Info.plist')
    if (!existsSync(info) || !existsSync(join(source, 'Contents', 'MacOS')))
      throw new Error(`Invalid prebuilt macOS application: ${source}`)
    if (resolve(source) !== resolve(destination)) {
      rmSync(destination, { recursive: true, force: true })
      cpSync(source, destination, { recursive: true })
    }
    return { success: true }
  }
  catch (error) { return { success: false, error: (error as Error).message } }
}

/**
 * Helper: Create macOS app bundle
 */
/** The native GUI agent's location, shared with desktop launchers. */
export function macOSRuntimeExecutablePath(appBundlePath: string): string {
  return join(appBundlePath, 'Contents', 'Helpers', 'CraftRuntime.app', 'Contents', 'MacOS', 'craft')
}

function createMacOSAppBundle(opts: MacOSBundleMetadata & {
  binaryPath: string
  /** Path to a `.icns` file copied into `Contents/Resources` */
  iconPath?: string
  /** Path to a `.provisionprofile` copied to `Contents/embedded.provisionprofile` */
  provisioningProfile?: string
  /** Extra executables copied beside the app binary in `Contents/MacOS/` */
  additionalExecutables?: string[]
  nativeRuntimePath?: string
  nativeHost?: boolean
  nativeWindow?: NonNullable<PackageConfig['macos']>['nativeWindow']
  outputPath: string
}): { success: boolean; error?: string } {
  try {
    const { name, binaryPath, iconPath, provisioningProfile, additionalExecutables, outputPath } = opts
    validatePackageName(name, 'macOS app bundle name')
    if (opts.executableName) validatePackageName(opts.executableName, 'macOS executable name')
    const contents = join(outputPath, 'Contents')
    const macOS = join(contents, 'MacOS')

    // Create bundle structure
    mkdirSync(macOS, { recursive: true })
    mkdirSync(join(contents, 'Resources'), { recursive: true })

    // Copy binary
    copyFileSync(opts.nativeHost ? opts.nativeRuntimePath! : binaryPath, join(macOS, name))

    // Make executable
    chmodSync(join(macOS, name), 0o755)

    // Bundle helper executables (e.g. the webview runtime a server-backed app
    // spawns) so the installed .app is self-contained.
    for (const executable of additionalExecutables || []) {
      if (!existsSync(executable))
        return { success: false, error: `Additional executable not found: ${executable}` }
      const destination = join(macOS, basename(executable))
      copyFileSync(executable, destination)
      chmodSync(destination, 0o755)
    }

    if (opts.nativeHost) {
      const backend = join(macOS, 'craft-backend')
      copyFileSync(binaryPath, backend)
      chmodSync(backend, 0o755)
      writeFileSync(join(contents, 'Resources', 'craft.json'), `${JSON.stringify({
        title: name, appName: name, ...opts.nativeWindow,
        backend: { executable: 'craft-backend' },
      }, null, 2)}\n`)
    }
    else if (opts.nativeRuntimePath) {
      const helper = macOSRuntimeExecutablePath(outputPath)
      const helperContents = resolve(helper, '..', '..')
      mkdirSync(join(helperContents, 'MacOS'), { recursive: true })
      copyFileSync(opts.nativeRuntimePath, helper)
      chmodSync(helper, 0o755)
      if (iconPath) {
        mkdirSync(join(helperContents, 'Resources'), { recursive: true })
        copyFileSync(iconPath, join(helperContents, 'Resources', 'icon.icns'))
      }
      // Keep permission prompts recognizable as the enclosing application.
      writeFileSync(join(helperContents, 'Info.plist'), macOSInfoPlist({
        name, executableName: 'craft', version: opts.version,
        bundleId: `${opts.bundleId}.runtime`, buildNumber: opts.buildNumber,
        minimumSystemVersion: opts.minimumSystemVersion, menuBarOnly: true,
        iconName: iconPath ? 'icon' : undefined,
      }))
    }

    // Copy the icon into Resources so CFBundleIconFile resolves
    let iconName: string | undefined
    if (iconPath) {
      if (!existsSync(iconPath))
        return { success: false, error: `Icon not found: ${iconPath}` }
      iconName = basename(iconPath).replace(/\.icns$/i, '')
      copyFileSync(iconPath, join(contents, 'Resources', `${iconName}.icns`))
    }

    // The App Store rejects submissions whose bundle has no embedded profile
    if (provisioningProfile) {
      if (!existsSync(provisioningProfile))
        return { success: false, error: `Provisioning profile not found: ${provisioningProfile}` }
      copyFileSync(provisioningProfile, join(contents, 'embedded.provisionprofile'))
    }

    writeFileSync(join(contents, 'Info.plist'), macOSInfoPlist({ ...opts, iconName }))

    return { success: true }
  }
catch (error) {
    return { success: false, error: (error as Error).message }
  }
}

const MEBIBYTE = 1024 * 1024

function pathContentBytes(path: string): number {
  const stat = lstatSync(path)
  if (!stat.isDirectory()) return stat.size
  return readdirSync(path).reduce((total, entry) => total + pathContentBytes(join(path, entry)), 0)
}

export function dmgCapacityMegabytes(contentBytes: number): number {
  if (!Number.isSafeInteger(contentBytes) || contentBytes < 0)
    throw new Error(`DMG content size must be a non-negative safe integer: ${contentBytes}`)
  const contentMegabytes = Math.ceil(contentBytes / MEBIBYTE)
  return Math.max(64, Math.ceil(contentMegabytes * 1.25) + 32)
}

export function dmgCreateArguments(opts: {
  appBundlePath: string
  outputPath: string
  volumeName: string
}, contentBytes: number): string[] {
  return [
    'create',
    '-volname', opts.volumeName,
    '-srcfolder', opts.appBundlePath,
    '-fs', 'HFS+',
    '-size', `${dmgCapacityMegabytes(contentBytes)}m`,
    '-ov',
    // LZMA rather than the older zlib: for an app whose bulk is a compiled
    // runtime this roughly halves the download, and every macOS since 10.15
    // mounts it. hdiutil falls back to UDZO on the rare system that cannot.
    '-format', 'ULMO',
    opts.outputPath,
  ]
}

const HDIUTIL_MAX_ATTEMPTS = 3

export function shouldRetryHdiutil(error: string, attempt: number, maxAttempts: number = HDIUTIL_MAX_ATTEMPTS): boolean {
  if (!Number.isInteger(attempt) || attempt < 1 || !Number.isInteger(maxAttempts) || maxAttempts < 1)
    throw new Error('hdiutil retry attempts must be positive integers')
  return attempt < maxAttempts && /(?:resource busy|resource temporarily unavailable)/i.test(error)
}

/** What a packaging tool reports: its output, or the diagnostic it failed with. */
export type PackagingToolResult = { success: true, stdout: string } | { success: false, error: string }

interface DiskImageDetachAttempt { args: string[], error: string }

/** Run a packaging tool, capturing output so failures carry the real diagnostic. */
function runTool(tool: string, args: string[]): Promise<PackagingToolResult> {
  return new Promise((resolve) => {
    const proc = spawn(tool, args)
    let stdout = ''
    let stderr = ''
    proc.stdout?.on('data', chunk => { stdout += chunk.toString() })
    proc.stderr?.on('data', chunk => { stderr += chunk.toString() })
    proc.on('close', (code) => {
      if (code === 0) resolve({ success: true, stdout })
      else resolve({ success: false, error: formatPackagingCommandError(tool, code, stdout, stderr) })
    })
    proc.on('error', err => resolve({ success: false, error: err.message }))
  })
}

const runHdiutil = (args: string[]): Promise<PackagingToolResult> => runTool('hdiutil', args)

/**
 * Eject a mounted image, retrying the contention hdiutil reports as
 * "couldn't eject ... - Resource busy".
 *
 * Writing the installer layout is what provokes it: Spotlight and fseventsd
 * pick the volume up as soon as files land on it and can still hold it when
 * the eject arrives. That is the same transient class `create` is already
 * allowed to retry, so detaching gets the same bounded patience, and the
 * final attempt escalates to `-force` rather than reporting a failed build
 * for a volume nothing is really using any more.
 */
export async function detachDiskImage(
  mount: string,
  options: { run?: (args: string[]) => Promise<PackagingToolResult>, wait?: (ms: number) => Promise<void> } = {},
): Promise<{ success: true } | { success: false, error: string, attempts: DiskImageDetachAttempt[] }> {
  const run = options.run ?? runHdiutil
  const wait = options.wait ?? ((ms: number) => new Promise<void>(resolve => { setTimeout(resolve, ms) }))
  const attempts: DiskImageDetachAttempt[] = []
  for (let attempt = 1; ; attempt++) {
    const forced = attempt >= HDIUTIL_MAX_ATTEMPTS
    const args = forced ? ['detach', mount, '-force'] : ['detach', mount]
    const result = await run(args)
    if (result.success) return { success: true }
    attempts.push({ args, error: result.error })
    if (!shouldRetryHdiutil(result.error, attempt)) return { success: false, error: result.error, attempts }
    await wait(attempt * 2000)
  }
}

/**
 * The whole-disk device `hdiutil attach` reports for the image it mounted
 * (`/dev/disk4` from its first line), or null when the output names none.
 */
export function attachedDevice(attachOutput: string): string | null {
  return attachOutput.match(/^(\/dev\/disk\d+)(?=\s)/m)?.[1] ?? null
}

/**
 * Helper: Create DMG from app bundle
 */
export async function createDiskImage(opts: {
  appBundlePath: string
  outputPath: string
  volumeName: string
}): Promise<{ success: boolean; outputPath?: string; error?: string }> {
  if (!/^[^/:\n]{1,27}$/.test(opts.volumeName))
    return { success: false, error: `Invalid DMG volume name "${opts.volumeName}"; must be 1..27 chars without /, :, or newline` }
  const scratch = createTempDir('craft-installer-')
  const payload = join(scratch, 'payload')
  const mount = join(scratch, 'mount')
  const writable = join(scratch, 'installer.dmg')
  let mounted = false
  let phase = 'stage'
  let attachment = ''
  let detachAttempts: DiskImageDetachAttempt[] = []
  const run = async (tool: string, args: string[]) => {
    const result = await runTool(tool, args)
    if (!result.success) throw new Error(result.error)
    return result
  }
  try {
    mkdirSync(payload)
    mkdirSync(mount)
    const bundleName = basename(opts.appBundlePath)
    await run('ditto', [opts.appBundlePath, join(payload, bundleName)])
    symlinkSync('/Applications', join(payload, 'Applications'))
    mkdirSync(join(payload, '.background'))
    writeFileSync(join(payload, '.background', installerBackgroundFile), getInstallerBackground())
    const args = dmgCreateArguments({ ...opts, appBundlePath: payload, outputPath: writable }, pathContentBytes(payload))
    args[args.indexOf('ULMO')] = 'UDRW'
    phase = 'create'
    for (let attempt = 1; ; attempt++) {
      const result = await runHdiutil(args)
      if (result.success) break
      if (!shouldRetryHdiutil(result.error, attempt)) throw new Error(result.error)
      rmSync(writable, { force: true })
      await new Promise(resolve => setTimeout(resolve, attempt * 2000))
    }
    phase = 'attach'
    attachment = (await run('hdiutil', ['attach', writable, '-nobrowse', '-mountpoint', mount])).stdout
    mounted = true
    phase = 'layout'
    writeInstallerLayout(mount, opts.volumeName, bundleName)
    phase = 'detach'
    // Eject the device hdiutil reported, not the mount point. The mount point
    // is the path we asked for, while the system mounts at its resolved form
    // (/private/var/... for /var/...), and a detach by that unresolved path
    // intermittently answered "No such file or directory" for a volume that
    // was plainly attached. The device node names the image unambiguously.
    const detached = await detachDiskImage(attachedDevice(attachment) ?? mount)
    if (!detached.success) {
      detachAttempts = detached.attempts
      throw new Error(detached.error)
    }
    mounted = false
    phase = 'convert'
    await run('hdiutil', ['convert', writable, '-format', 'ULMO', '-ov', '-o', opts.outputPath])
    return { success: true, outputPath: opts.outputPath }
  }
  catch (error) {
    const message = error instanceof Error ? error.message : String(error)
    return { success: false, error: `${message}\nDisk image lifecycle: ${JSON.stringify({ phase, image: writable, mount, attachment, detachAttempts })}` }
  }
  finally {
    if (mounted) await runTool('hdiutil', ['detach', attachedDevice(attachment) ?? mount, '-force'])
    removeTempDir(scratch)
  }
}

/**
 * Helper: Create PKG from app bundle
 *
 * Two flavours share this entry point:
 * - a plain `pkgbuild` installer for direct distribution, and
 * - a signed `productbuild` submission package for the Mac App Store, which is
 *   the only form App Store Connect accepts.
 */
/**
 * The component property list `pkgbuild` is given for the app bundle.
 *
 * Written out rather than left to `pkgbuild`'s inference, because its default
 * for a bundle is `BundleIsRelocatable = true`, which puts this in the package:
 *
 *     `<relocate><bundle id='dev.example.app'/></relocate>`
 *
 * That directive tells `installer` the payload path is only a suggestion: it
 * looks the bundle identifier up on the target volume and, if the system has a
 * copy of that bundle registered anywhere, writes the payload over *that* copy
 * instead — and exits 0. The user sees `The install was successful` and finds
 * nothing at /Applications.
 *
 * It is intermittent by nature, since it turns on whether the system has
 * indexed some other copy yet, which is exactly how it behaved: the native
 * lifecycle workflow's macOS legs failed only on slow runs, on both
 * architectures, with `installer` reporting success and the app absent.
 *
 * `BundleIsVersionChecked` is off for a related reason — with it on, installing
 * an *older* version over a newer one is skipped, which silently turns a
 * rollback into a no-op.
 *
 * The `pkg-info` attribute `relocatable="false"` that appears either way is not
 * this setting and does not govern it; only the `<relocate>` element does.
 */
export function pkgbuildComponentPlist(rootRelativeBundlePath: string): string {
  return `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<array>
    <dict>
        <key>BundleHasStrictIdentifier</key>
        <true/>
        <key>BundleIsRelocatable</key>
        <false/>
        <key>BundleIsVersionChecked</key>
        <false/>
        <key>BundleOverwriteAction</key>
        <string>upgrade</string>
        <key>RootRelativeBundlePath</key>
        <string>${xml(rootRelativeBundlePath)}</string>
    </dict>
</array>
</plist>
`
}

/** Build the `pkgbuild` argument list for a non-App-Store package. */
export function pkgbuildArguments(opts: {
  root: string
  componentPlistPath: string
  identifier: string
  version: string
  outputPath: string
  installerIdentity?: string
}): string[] {
  return [
    '--root', opts.root,
    '--component-plist', opts.componentPlistPath,
    '--identifier', opts.identifier,
    '--version', opts.version,
    '--install-location', '/',
    ...(opts.installerIdentity ? ['--sign', opts.installerIdentity] : []),
    opts.outputPath,
  ]
}

async function createPKG(opts: {
  appBundlePath: string
  outputPath: string
  identifier: string
  version: string
  appStore?: boolean
  installerIdentity?: string
  signingKeychain?: string
}): Promise<{ success: boolean; outputPath?: string; error?: string }> {
  // pkgbuild requires reverse-DNS form for the identifier. Validate
  // upfront so the error message is actionable rather than the cryptic
  // pkgbuild "-identifier requires" output.
  if (!/^[a-zA-Z0-9._-]+$/.test(opts.identifier) || !opts.identifier.includes('.'))
    return { success: false, error: `Invalid pkg identifier "${opts.identifier}"; expected reverse-DNS like com.example.app` }

  if (!/^[A-Za-z0-9._+-]+$/.test(opts.version))
    return { success: false, error: `Invalid pkg version "${opts.version}"` }

  if (opts.appStore) {
    if (!opts.installerIdentity)
      return { success: false, error: 'App Store packaging requires macos.installerIdentity (a "3rd Party Mac Developer Installer" identity)' }

    const built = await runTool('productbuild', productbuildArguments({
      appBundlePath: opts.appBundlePath,
      outputPath: opts.outputPath,
      identity: opts.installerIdentity,
      keychain: opts.signingKeychain,
    }))
    return built.success
      ? { success: true, outputPath: opts.outputPath }
      : { success: false, error: built.error }
  }

  // pkgbuild installs the contents of --root, so stage the bundle under the
  // path it should land in.
  const tempDir = createTempDir('craft-pkg-')
  try {
    // A `root` child rather than tempDir itself, created 0755. mkdtemp makes
    // its directory 0700, pkgbuild records the --root directory's own mode as
    // the mode of `.`, and `.` under `--install-location /` is the target
    // volume's root. Shipping a package that asks for `/` to be 0700 is not
    // something to leave to the installer's discretion.
    const root = join(tempDir, 'root')
    const appsDir = join(root, 'Applications')
    mkdirSync(appsDir, { recursive: true, mode: 0o755 })
    chmodSync(root, 0o755)
    const bundleName = basename(opts.appBundlePath)
    cpSync(opts.appBundlePath, join(appsDir, bundleName), { recursive: true })

    const componentPlistPath = join(tempDir, 'component.plist')
    writeFileSync(componentPlistPath, pkgbuildComponentPlist(`Applications/${bundleName}`))

    const built = await runTool('pkgbuild', pkgbuildArguments({
      root,
      componentPlistPath,
      identifier: opts.identifier,
      version: opts.version,
      outputPath: opts.outputPath,
      installerIdentity: opts.installerIdentity,
    }))
    return built.success
      ? { success: true, outputPath: opts.outputPath }
      : { success: false, error: built.error }
  }
  finally {
    removeTempDir(tempDir)
  }
}

/**
 * Helper: Create Windows MSI
 */
function xml(value: string): string {
  return value.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;').replaceAll(`'`, '&apos;')
}

function wixIdentifier(value: string): string {
  const sanitized = value.replace(/[^A-Za-z0-9_.]/g, '_')
  return /^[A-Za-z_]/.test(sanitized) ? sanitized : `_${sanitized}`
}

function deterministicGuid(value: string): string {
  const digest = createHash('sha256').update(value).digest('hex').slice(0, 32).split('')
  digest[12] = '4'
  digest[16] = ((Number.parseInt(digest[16]!, 16) & 0x3) | 0x8).toString(16)
  const hex = digest.join('').toUpperCase()
  return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20)}`
}

export const WINDOWS_NOTIFICATION_ID_FILE = 'craft-notification-id.txt'

/** Shared by the MSI shortcut and the installed executable's toast bridge. */
export function windowsNotificationAppId(name: string, manufacturer: string): string {
  return `Craft.${deterministicGuid(`${manufacturer.trim() || 'Unknown'}/${name}`)}`
}

export function windowsArchitecture(architecture: string): 'x86' | 'x64' | 'arm64' {
  if (architecture === 'ia32' || architecture === 'x86') return 'x86'
  if (architecture === 'x64' || architecture === 'arm64') return architecture
  throw new Error(`Unsupported Windows package architecture: ${architecture}`)
}

function wixFormatted(value: string): string {
  // Windows Installer Formatted strings interpret `[...]` as property references.
  // Single-pass replace so `]` inside `[\[]` is not escaped a second time.
  return value.replace(/[[\]]/g, ch => (ch === '[' ? '[\\[]' : '[\\]]'))
}

export function renderWixSource(opts: Pick<MSIOptions, 'name' | 'version' | 'manufacturer' | 'architecture' | 'urlSchemes' | 'launchUrl'>, sourceName: string, additionalFileNames: string[] = []): string {
  if (!/^[0-9]+\.[0-9]+\.[0-9]+(?:\.[0-9]+)?$/.test(opts.version)) throw new Error(`MSI version must have 3 or 4 numeric parts: ${opts.version}`)
  const id = wixIdentifier(opts.name)
  const manufacturer = opts.manufacturer.trim() || 'Unknown'
  const upgradeCode = deterministicGuid(`${manufacturer}/${opts.name}`)
  const programFilesFolder = opts.architecture === 'x86' ? 'ProgramFilesFolder' : 'ProgramFiles64Folder'
  const win64 = opts.architecture === 'x86' ? 'no' : 'yes'
  const notificationAppId = windowsNotificationAppId(opts.name, manufacturer)
  const schemes = uniqueUrlSchemes(opts.urlSchemes || [])
  const page = opts.launchUrl ? ` --url &quot;${xml(wixFormatted(launchPageUrl(opts.launchUrl)))}&quot;` : ''
  const formattedName = xml(wixFormatted(opts.name))
  return `<?xml version="1.0" encoding="UTF-8"?>
<Wix xmlns="http://schemas.microsoft.com/wix/2006/wi">
  <Product Id="*" Name="${xml(opts.name)}" Language="1033" Version="${opts.version}" Manufacturer="${xml(manufacturer)}" UpgradeCode="${upgradeCode}">
    <Package InstallerVersion="500" Compressed="yes" InstallScope="perMachine" Platform="${opts.architecture}" />
    <MajorUpgrade AllowDowngrades="yes" />
    <MediaTemplate EmbedCab="yes" />
    <Directory Id="TARGETDIR" Name="SourceDir">
      <Directory Id="${programFilesFolder}">
        <Directory Id="INSTALLFOLDER" Name="${xml(opts.name)}">
          <Component Id="${id}Executable" Guid="*" Win64="${win64}">
            <File Id="${id}File" Source="${xml(sourceName)}" KeyPath="yes">
              <Shortcut Id="${id}StartMenuShortcut" Directory="ProgramMenuFolder" Name="${xml(opts.name)}" WorkingDirectory="INSTALLFOLDER"${page ? ` Arguments="${page.trim()}"` : ''}>
                <ShortcutProperty Key="System.AppUserModel.ID" Value="${notificationAppId}" />
              </Shortcut>
            </File>
          </Component>
          <Component Id="${id}NotificationIdentity" Guid="*" Win64="${win64}">
            <File Id="${id}NotificationIdentityFile" Source="${WINDOWS_NOTIFICATION_ID_FILE}" KeyPath="yes" />
          </Component>
${additionalFileNames.map((name, index) => `          <Component Id="${id}Extra${index}" Guid="*" Win64="${win64}">
            <File Id="${id}ExtraFile${index}" Source="${xml(name)}" KeyPath="yes" />
          </Component>`).join('\n')}
${schemes.map((scheme, index) => `          <Component Id="${id}Protocol${index}" Guid="${deterministicGuid(`${manufacturer}/${opts.name}/protocol/${scheme.toLowerCase()}`)}" Win64="${win64}">
            <RegistryKey Root="HKLM" Key="Software\\Classes\\${xml(scheme.toLowerCase())}" Action="createAndRemoveOnUninstall">
              <RegistryValue Type="string" Value="URL:${formattedName} Protocol" KeyPath="yes" />
              <RegistryValue Type="string" Name="URL Protocol" Value="" />
              <RegistryKey Key="shell\\open\\command">
                <RegistryValue Type="string" Value="&quot;[#${id}File]&quot;${page} --deep-link &quot;%1&quot;" />
              </RegistryKey>
            </RegistryKey>
          </Component>`).join('\n')}
        </Directory>
      </Directory>
      <Directory Id="ProgramMenuFolder" />
    </Directory>
    <Feature Id="ProductFeature" Title="${xml(opts.name)}" Level="1">
      <ComponentRef Id="${id}Executable" />
      <ComponentRef Id="${id}NotificationIdentity" />
${additionalFileNames.map((_, index) => `      <ComponentRef Id="${id}Extra${index}" />`).join('\n')}
${schemes.map((_, index) => `      <ComponentRef Id="${id}Protocol${index}" />`).join('\n')}
    </Feature>
  </Product>
</Wix>
`
}

function windowsCompanionFiles(paths: string[] | undefined, executableName: string): Array<{ path: string; name: string }> {
  const seen = new Set([executableName.toLowerCase(), WINDOWS_NOTIFICATION_ID_FILE.toLowerCase()])
  return (paths || []).map((path) => {
    const name = basename(path)
    if (!name || /[<>:"/\\|?*\u0000-\u001F]/.test(name) || /[. ]$/.test(name)
      || /^(?:CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(?:\.|$)/i.test(name))
      throw new Error(`Invalid Windows companion file name: ${JSON.stringify(name)}`)
    if (seen.has(name.toLowerCase()))
      throw new Error(`Duplicate Windows package file: ${name}`)
    seen.add(name.toLowerCase())
    if (!existsSync(path) || lstatSync(path).isDirectory())
      throw new Error(`Windows companion file not found: ${path}`)
    return { path, name }
  })
}

export function windowsExecutableName(name: string): string {
  if (name.length === 0 || name.trim() !== name || /[<>:"/\\|?*\u0000-\u001F]/.test(name) || /[. ]$/.test(name))
    throw new Error(`Invalid Windows application name: ${JSON.stringify(name)}`)
  if (/^(?:CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(?:\.|$)/i.test(name))
    throw new Error(`Reserved Windows application name: ${JSON.stringify(name)}`)
  return `${name}.exe`
}

/**
 * `candle.exe` arguments.
 *
 * `-arch` is not optional. WiX v3 deprecated `Package/@Platform` in favour of
 * this switch, and candle defaults to `x86` without it — so an x64 payload was
 * being compiled into a 32-bit installer whose one component declares
 * `Win64="yes"` and installs under `ProgramFiles64Folder`. ICE80 exists to
 * catch exactly that contradiction, and `light -sval` below turns validation
 * off, so nothing ever reported it.
 */
export function renderWixV4Source(opts: Pick<MSIOptions, 'name' | 'version' | 'manufacturer' | 'architecture' | 'urlSchemes' | 'launchUrl'>, sourceName: string, additionalFileNames: string[] = []): string {
  if (!/^[0-9]+\.[0-9]+\.[0-9]+(?:\.[0-9]+)?$/.test(opts.version)) throw new Error(`MSI version must have 3 or 4 numeric parts: ${opts.version}`)
  const id = wixIdentifier(opts.name)
  const manufacturer = opts.manufacturer.trim() || 'Unknown'
  const upgradeCode = deterministicGuid(`${manufacturer}/${opts.name}`)
  const programFilesFolder = opts.architecture === 'x86' ? 'ProgramFilesFolder' : 'ProgramFiles64Folder'
  const notificationAppId = windowsNotificationAppId(opts.name, manufacturer)
  const schemes = uniqueUrlSchemes(opts.urlSchemes || [])
  const page = opts.launchUrl ? ` --url &quot;${xml(wixFormatted(launchPageUrl(opts.launchUrl)))}&quot;` : ''
  const formattedName = xml(wixFormatted(opts.name))
  return `<?xml version="1.0" encoding="UTF-8"?>
<Wix xmlns="http://wixtoolset.org/schemas/v4/wxs">
  <Package Name="${xml(opts.name)}" Language="1033" Version="${opts.version}" Manufacturer="${xml(manufacturer)}" UpgradeCode="${upgradeCode}" Scope="perMachine" InstallerVersion="500">
    <MajorUpgrade AllowDowngrades="yes" />
    <MediaTemplate EmbedCab="yes" />
    <StandardDirectory Id="${programFilesFolder}">
      <Directory Id="INSTALLFOLDER" Name="${xml(opts.name)}">
        <Component Id="${id}Executable" Guid="*">
          <File Id="${id}File" Source="${xml(sourceName)}" KeyPath="yes">
            <Shortcut Id="${id}StartMenuShortcut" Directory="ProgramMenuFolder" Name="${xml(opts.name)}" WorkingDirectory="INSTALLFOLDER"${page ? ` Arguments="${page.trim()}"` : ''}>
              <ShortcutProperty Key="System.AppUserModel.ID" Value="${notificationAppId}" />
            </Shortcut>
          </File>
        </Component>
        <Component Id="${id}NotificationIdentity" Guid="*">
          <File Id="${id}NotificationIdentityFile" Source="${WINDOWS_NOTIFICATION_ID_FILE}" KeyPath="yes" />
        </Component>
${additionalFileNames.map((name, index) => `        <Component Id="${id}Extra${index}" Guid="*">
          <File Id="${id}ExtraFile${index}" Source="${xml(name)}" KeyPath="yes" />
        </Component>`).join('\n')}
${schemes.map((scheme, index) => `        <Component Id="${id}Protocol${index}" Guid="${deterministicGuid(`${manufacturer}/${opts.name}/protocol/${scheme.toLowerCase()}`)}">
          <RegistryKey Root="HKLM" Key="Software\\Classes\\${xml(scheme.toLowerCase())}">
            <RegistryValue Type="string" Value="URL:${formattedName} Protocol" KeyPath="yes" />
            <RegistryValue Type="string" Name="URL Protocol" Value="" />
            <RegistryKey Key="shell\\open\\command">
              <RegistryValue Type="string" Value="&quot;[#${id}File]&quot;${page} --deep-link &quot;%1&quot;" />
            </RegistryKey>
          </RegistryKey>
        </Component>`).join('\n')}
      </Directory>
    </StandardDirectory>
    <StandardDirectory Id="ProgramMenuFolder" />
    <Feature Id="ProductFeature" Title="${xml(opts.name)}" Level="1">
      <ComponentRef Id="${id}Executable" />
      <ComponentRef Id="${id}NotificationIdentity" />
${additionalFileNames.map((_, index) => `      <ComponentRef Id="${id}Extra${index}" />`).join('\n')}
${schemes.map((_, index) => `      <ComponentRef Id="${id}Protocol${index}" />`).join('\n')}
    </Feature>
  </Package>
</Wix>
`
}

export function resolveWixToolset(env: NodeJS.ProcessEnv = process.env): { kind: 'v3'; candle: string; light: string } | { kind: 'v4'; wix: string } {
  const v3Dirs = [
    env.WIX ? join(env.WIX, 'bin') : undefined,
    'C:\\Program Files (x86)\\WiX Toolset v3.14\\bin',
    'C:\\Program Files (x86)\\WiX Toolset v3.11\\bin',
  ].filter((d): d is string => Boolean(d))
  for (const dir of v3Dirs) {
    const candle = join(dir, 'candle.exe')
    const light = join(dir, 'light.exe')
    if (existsSync(candle) && existsSync(light)) return { kind: 'v3', candle, light }
  }
  const probe = (cmd: string): boolean => {
    const res = spawnSync(cmd, ['--version'], { stdio: 'ignore', windowsHide: true })
    return res.error === undefined && res.status !== null
  }
  if (probe('wix.exe') || probe('wix')) return { kind: 'v4', wix: probe('wix.exe') ? 'wix.exe' : 'wix' }
  const dotnetWix = env.USERPROFILE ? join(env.USERPROFILE, '.dotnet', 'tools', 'wix.exe') : undefined
  if (dotnetWix && existsSync(dotnetWix)) return { kind: 'v4', wix: dotnetWix }
  return { kind: 'v3', candle: 'candle.exe', light: 'light.exe' }
}

export function candleArguments(architecture: 'x86' | 'x64' | 'arm64', wixobjPath: string, wxsPath: string): string[] {
  return ['-nologo', '-arch', architecture, '-out', wixobjPath, wxsPath]
}

function runCommand(command: string, args: string[], cwd?: string): Promise<void> {
  return new Promise((resolve, reject) => {
    const child = spawn(command, args, { cwd, stdio: 'inherit', windowsHide: true })
    child.once('error', reject)
    child.once('close', code => code === 0 ? resolve() : reject(new Error(`${command} exited with code ${code}`)))
  })
}

async function createMSI(opts: MSIOptions): Promise<{ success: boolean; outputPath?: string; error?: string }> {
  const tempDir = createTempDir('craft-msi-')
  let activeTool = 'WiX Toolset'
  try {
    const binaryName = windowsExecutableName(opts.name)
    const additionalFiles = windowsCompanionFiles(opts.additionalFiles, binaryName)
    const sourcePath = join(tempDir, binaryName)
    const wxsPath = join(tempDir, 'installer.wxs')
    const wixobjPath = join(tempDir, 'installer.wixobj')
    copyFileSync(opts.binaryPath, sourcePath)
    writeFileSync(join(tempDir, WINDOWS_NOTIFICATION_ID_FILE), windowsNotificationAppId(opts.name, opts.manufacturer))
    for (const file of additionalFiles) copyFileSync(file.path, join(tempDir, file.name))
    const toolset = resolveWixToolset()
    activeTool = 'WiX Toolset'
    if (toolset.kind === 'v4') {
      writeFileSync(wxsPath, renderWixV4Source(opts, binaryName, additionalFiles.map(file => file.name)))
      await runCommand(toolset.wix, ['build', '-arch', opts.architecture, '-o', opts.outputPath, wxsPath], tempDir)
    }
    else {
      writeFileSync(wxsPath, renderWixSource(opts, binaryName, additionalFiles.map(file => file.name)))
      await runCommand(toolset.candle, candleArguments(opts.architecture, wixobjPath, wxsPath), tempDir)
      await runCommand(toolset.light, ['-nologo', '-sval', '-out', opts.outputPath, wixobjPath], tempDir)
    }
    if (opts.certificatePath) {
      if (opts.certificatePassword) {
        // Never pass a PFX password on argv (`/p <password>` leaks to process listings).
        // Use osslsigncode with a 0600 temp file when a password-protected PFX is provided.
        const passDir = createTempDir('craft-msi-sign-')
        const signedPath = `${opts.outputPath}.signed`
        try {
          const passFile = join(passDir, 'pass')
          writeFileSync(passFile, opts.certificatePassword, { encoding: 'utf8', mode: 0o600 })
          try { chmodSync(passFile, 0o600) } catch { /* Windows best-effort */ }
          activeTool = 'osslsigncode'
          await runCommand('osslsigncode', [
            'sign', '-pkcs12', opts.certificatePath,
            '-readpass', passFile,
            '-ts', 'https://timestamp.digicert.com',
            '-h', 'sha256',
            '-in', opts.outputPath,
            '-out', signedPath,
          ])
          copyFileSync(signedPath, opts.outputPath)
        }
        finally {
          rmSync(signedPath, { force: true })
          removeTempDir(passDir)
        }
      }
      else {
        activeTool = 'signtool.exe'
        const signArgs = ['sign', '/fd', 'sha256', '/tr', 'https://timestamp.digicert.com', '/td', 'sha256', '/f', opts.certificatePath, opts.outputPath]
        await runCommand('signtool.exe', signArgs)
        await runCommand('signtool.exe', ['verify', '/pa', '/all', opts.outputPath])
      }
    }
    return { success: true, outputPath: opts.outputPath }
  }
  catch (error) {
    const message = error instanceof Error ? error.message : String(error)
    const missingTool = (error as NodeJS.ErrnoException | null)?.code === 'ENOENT' || /ENOENT|not found/i.test(message)
    return { success: false, error: missingTool ? `${activeTool} not found: ${message}` : message }
  }
  finally {
    removeTempDir(tempDir)
  }
}

/**
 * Helper: Create Windows ZIP
 */
async function createZIP(opts: {
  name: string
  version: string
  manufacturer: string
  binaryPath: string
  additionalFiles?: string[]
  outputPath: string
}): Promise<{ success: boolean; outputPath?: string; error?: string }> {
  try {
    const binaryName = windowsExecutableName(opts.name)
    const additionalFiles = windowsCompanionFiles(opts.additionalFiles, binaryName)
    const entries = [{ name: binaryName, data: new Uint8Array(readFileSync(opts.binaryPath)) }]
    entries.push({ name: WINDOWS_NOTIFICATION_ID_FILE, data: new TextEncoder().encode(windowsNotificationAppId(opts.name, opts.manufacturer)) })
    for (const file of additionalFiles)
      entries.push({ name: file.name, data: new Uint8Array(readFileSync(file.path)) })
    const zip = buildZip(entries)
    writeFileSync(opts.outputPath, zip)
    return { success: true, outputPath: opts.outputPath }
  }
  catch (err) {
    return { success: false, error: `Failed to write ZIP: ${(err as Error).message}` }
  }
}

/**
 * Helper: Create Linux DEB package
 */
async function createDEB(opts: {
  name: string
  packageName?: string
  version: string
  arch?: 'amd64' | 'arm64'
  binaryPath: string
  outputPath: string
  description: string
  maintainer: string
  dependencies: string[]
  categories?: string[]
  iconPath?: string
  urlSchemes?: string[]
  launchUrl?: string
}): Promise<{ success: boolean; outputPath?: string; error?: string }> {
  return new Promise((resolve) => {
    // Hoisted so a throw between creating the staging tree and handing it to
    // dpkg-deb (a missing binary, a full disk) still removes it.
    let staging: string | undefined
    try {
      // Validate inputs that get interpolated into the DEBIAN/control file.
      // dpkg's control file is line-oriented; newlines or `,` in fields, or
      // `/` in the package name, corrupt the manifest.
      const sanitizedName = linuxPackageSlug(opts.name, opts.packageName)
      const safeVersion = /^[A-Za-z0-9._+-]+$/
      if (!safeVersion.test(opts.version)) {
        resolve({ success: false, error: `DEB version must match ${safeVersion} (got: ${opts.version})` })
        return
      }
      const cleanLine = (s: string): string => s.replace(/[\r\n]+/g, ' ').trim()
      const description = cleanLine(opts.description)
      const maintainer = cleanLine(opts.maintainer)
      for (const dep of opts.dependencies) {
        // Allow versioned constraints like `libgtk-3-0 (>= 3.22)`.
        if (!/^[a-z0-9._+-]+(?:\s*\([^)\n,]+\))?$/i.test(dep)) {
          resolve({ success: false, error: `Invalid DEB dependency "${dep}"` })
          return
        }
      }
      const hasIcon = Boolean(opts.iconPath && existsSync(opts.iconPath))
      const desktopContent = linuxDesktopEntry(
        opts.name,
        sanitizedName,
        opts.urlSchemes,
        opts.launchUrl,
        opts.categories,
        hasIcon ? sanitizedName : undefined,
      )

      // Create DEB package structure
      const tempDir = createTempDir('craft-deb-')
      staging = tempDir
      const debianDir = join(tempDir, 'DEBIAN')
      const binDir = join(tempDir, 'usr', 'bin')
      const applicationsDir = join(tempDir, 'usr', 'share', 'applications')

      mkdirSync(debianDir, { recursive: true })
      mkdirSync(binDir, { recursive: true })
      mkdirSync(applicationsDir, { recursive: true })

      // Copy binary
      const binaryName = sanitizedName
      copyFileSync(opts.binaryPath, join(binDir, binaryName))
      chmodSync(join(binDir, binaryName), 0o755)
      if (hasIcon && opts.iconPath) {
        const iconDir = join(tempDir, 'usr', 'share', 'icons', 'hicolor', '256x256', 'apps')
        mkdirSync(iconDir, { recursive: true })
        copyFileSync(opts.iconPath, join(iconDir, `${binaryName}.png`))
      }

      // Create control file. Every field has been sanitized above.
      const debArch = opts.arch || normalizeLinuxArch().debArch
      const controlContent = `Package: ${sanitizedName}
Version: ${opts.version}
Section: utils
Priority: optional
Architecture: ${debArch}
Depends: ${opts.dependencies.join(', ')}
Maintainer: ${maintainer}
Description: ${description || opts.name}
`
      writeFileSync(join(debianDir, 'control'), controlContent)

      // Create .desktop file
      writeFileSync(join(applicationsDir, `${binaryName}.desktop`), desktopContent)

      // Build DEB using dpkg-deb (drain stdout/stderr to avoid 64 KB pipe deadlocks)
      const proc = spawn('dpkg-deb', ['--build', tempDir, opts.outputPath])
      let output = ''
      const appendOutput = (chunk: Buffer): void => {
        output += chunk.toString()
        if (output.length > 16384) output = output.slice(-8192)
      }
      proc.stdout?.on('data', appendOutput)
      proc.stderr?.on('data', appendOutput)

      proc.on('close', (code) => {
        removeTempDir(tempDir)
        if (code === 0) {
          resolve({ success: true, outputPath: opts.outputPath })
        }
        else {
          const detail = output.trim()
          resolve({ success: false, error: detail ? `dpkg-deb exited with code ${code}: ${detail}` : `dpkg-deb exited with code ${code}` })
        }
      })

      proc.on('error', (err) => {
        removeTempDir(tempDir)
        resolve({ success: false, error: err.message })
      })
    }
catch (error) {
      if (staging) removeTempDir(staging)
      resolve({ success: false, error: (error as Error).message })
    }
  })
}

/**
 * Helper: Create Linux RPM package
 */
/**
 * The spec an app's rpm is built from: one prebuilt executable, installed as
 * it is.
 *
 * `Source0` names the executable, which is what `%{SOURCE0}` in `%install`
 * refers to; without the tag the macro is not defined and the install step
 * fails. The executable is a finished program, so nothing is stripped from it,
 * no debug package is split off and no build-id links are made: a compiled
 * app that carries its own data after the program (a Bun or Deno executable)
 * stops working when strip rewrites it. With nothing required, the `Requires`
 * line is left out, because an empty one is not valid.
 */
export function rpmSpec(options: { name: string, version: string, summary: string, description: string, requires?: string }): string {
  return [
    '%global debug_package %{nil}',
    '%global _build_id_links none',
    '%global __strip /bin/true',
    '%global __os_install_post %{nil}',
    `Name: ${options.name}`,
    `Version: ${options.version}`,
    // No %{?dist}: the file name is then the same on every system, which is how the result is found.
    'Release: 1',
    `Summary: ${options.summary}`,
    'License: MIT',
    `Source0: ${options.name}`,
    ...(options.requires ? [`Requires: ${options.requires}`] : []),
    '',
    '%description',
    options.description,
    '',
    '%install',
    'mkdir -p %{buildroot}/usr/bin',
    `install -m 755 %{SOURCE0} %{buildroot}/usr/bin/${options.name}`,
    '',
    '%files',
    `/usr/bin/${options.name}`,
    '',
  ].join('\n')
}

async function createRPM(opts: {
  name: string
  packageName?: string
  version: string
  arch?: 'x86_64' | 'aarch64'
  binaryPath: string
  outputPath: string
  description: string
  requires: string[]
  categories?: string[]
  urlSchemes?: string[]
  launchUrl?: string
}): Promise<{ success: boolean; outputPath?: string; error?: string }> {
  return new Promise((resolve) => {
    let buildRoot: string | undefined

    try {
      // Validate inputs that get interpolated into the .spec file. RPM spec
      // files treat `%` as a macro prefix and parse line-by-line, so
      // newlines or `%` in user data could inject scriptlets / corrupt the
      // spec. Reject early with a clear message.
      const safePackageName = /^[a-z0-9._+-]+$/i
      const safeVersion = /^[A-Za-z0-9._+-]+$/
      const sanitizedName = linuxPackageSlug(opts.name, opts.packageName)
      if (!safeVersion.test(opts.version)) {
        return resolve({ success: false, error: `RPM version must match ${safeVersion} (got: ${opts.version})` })
      }
      // Description / summary go into single-line spec headers; collapse
      // newlines and escape `%` to prevent macro expansion.
      const cleanLine = (s: string): string => s.replace(/[\r\n]+/g, ' ').replace(/%/g, '%%')
      const summary = cleanLine(opts.description || opts.name)
      const description = (opts.description || opts.name)
        .split(/\r?\n/).map(line => line.replace(/%/g, '%%')).join('\n')
      const requires = opts.requires.map((r) => {
        if (!safePackageName.test(r)) {
          throw new Error(`RPM Requires entry must match ${safePackageName} (got: ${r})`)
        }
        return r
      }).join(', ')

      // Stage RPM build in an isolated temp directory instead of global ~/rpmbuild.
      buildRoot = createTempDir('craft-rpm-')
      const specDir = join(buildRoot, 'SPECS')
      const sourcesDir = join(buildRoot, 'SOURCES')
      const buildDir = join(buildRoot, 'BUILD')
      const rpmsDir = join(buildRoot, 'RPMS')
      const srpmsDir = join(buildRoot, 'SRPMS')

      mkdirSync(specDir, { recursive: true })
      mkdirSync(sourcesDir, { recursive: true })
      mkdirSync(buildDir, { recursive: true })
      mkdirSync(rpmsDir, { recursive: true })
      mkdirSync(srpmsDir, { recursive: true })

      // Copy binary to sources
      copyFileSync(opts.binaryPath, join(sourcesDir, sanitizedName))

      // Create spec file
      const specContent = rpmSpec({ name: sanitizedName, version: opts.version, summary, description, requires })
      const specPath = join(specDir, `${sanitizedName}.spec`)
      writeFileSync(specPath, specContent)

      const rpmArch = opts.arch || normalizeLinuxArch().rpmArch

      // Build RPM isolated inside buildRoot via `_topdir`.
      const proc = spawn('rpmbuild', ['--define', `_topdir ${buildRoot}`, '--target', rpmArch, '-bb', specPath])
      // What rpmbuild says is the only account of why it stopped.
      let said = ''
      proc.stdout?.on('data', (chunk: Buffer) => { said += chunk.toString() })
      proc.stderr?.on('data', (chunk: Buffer) => { said += chunk.toString() })

      const cleanup = (): void => {
        if (buildRoot) {
          removeTempDir(buildRoot)
          buildRoot = undefined
        }
      }

      proc.on('close', (code) => {
        if (code === 0) {
          // Find the built RPM and move it
          const rpmName = `${sanitizedName}-${opts.version}-1.${rpmArch}.rpm`
          const builtRpmPath = join(rpmsDir, rpmArch, rpmName)
          try {
            copyFileSync(builtRpmPath, opts.outputPath)
            cleanup()
            resolve({ success: true, outputPath: opts.outputPath })
          }
          catch {
            cleanup()
            resolve({ success: false, error: 'Failed to copy built RPM' })
          }
        }
        else {
          cleanup()
          resolve({ success: false, error: `rpmbuild exited with code ${code}: ${said.trim().split('\n').slice(-12).join('\n')}` })
        }
      })

      proc.on('error', (err) => {
        cleanup()
        resolve({ success: false, error: err.message })
      })
    }
    catch (error) {
      if (buildRoot) removeTempDir(buildRoot)
      resolve({ success: false, error: (error as Error).message })
    }
  })
}

/**
 * Helper: Create Linux AppImage
 */
async function createAppImage(opts: {
  name: string
  packageName?: string
  version: string
  arch?: 'x86_64' | 'aarch64'
  binaryPath: string
  outputPath: string
  iconPath?: string
  categories?: string[]
  urlSchemes?: string[]
  launchUrl?: string
}): Promise<{ success: boolean; outputPath?: string; error?: string }> {
  return new Promise((resolve) => {
    // Hoisted for the same reason as createDEB's staging tree.
    let staging: string | undefined

    try {
      validatePackageName(opts.name, 'AppImage name')
      const binaryName = linuxPackageSlug(opts.name, opts.packageName)
      // Create AppDir structure
      const appDir = createTempDir('craft-appimage-')
      staging = appDir
      const appDirPath = join(appDir, `${binaryName}.AppDir`)
      const binDir = join(appDirPath, 'usr', 'bin')
      const shareDir = join(appDirPath, 'usr', 'share')

      mkdirSync(binDir, { recursive: true })
      mkdirSync(shareDir, { recursive: true })

      // Copy binary
      copyFileSync(opts.binaryPath, join(binDir, binaryName))
      chmodSync(join(binDir, binaryName), 0o755)

      // Create AppRun script
      const appRunContent = `#!/bin/bash
SELF=$(readlink -f "$0")
HERE=\${SELF%/*}
export PATH="\${HERE}/usr/bin/:\${PATH}"
exec "\${HERE}/usr/bin/${binaryName}" "$@"
`
      writeFileSync(join(appDirPath, 'AppRun'), appRunContent)
      chmodSync(join(appDirPath, 'AppRun'), 0o755)

      // Create .desktop file with quoted Exec per FreeDesktop Desktop Entry spec
      // (escapes `%` -> `%%` as well as quotes/backslashes/shell chars).
      const cleanCategories = (opts.categories ?? [])
        .map(c => c.replace(/[\r\n;]+/g, '').trim())
        .filter(Boolean)
      const categoryLine = `${(cleanCategories.length ? cleanCategories : ['Utility']).join(';')};`
      const schemes = uniqueUrlSchemes(opts.urlSchemes || [])
      const page = opts.launchUrl ? ` --url ${desktopExecArgument(launchPageUrl(opts.launchUrl))}` : ''
      const quotedExec = desktopExecArgument(binaryName)
      const desktopContent = `[Desktop Entry]
Type=Application
Name=${opts.name}
Exec=${quotedExec}${page}${schemes.length ? ' --deep-link %u' : ''}
Terminal=false
Categories=${categoryLine}
Icon=${binaryName}
${schemes.length ? `MimeType=${schemes.map(scheme => `x-scheme-handler/${scheme.toLowerCase()};`).join('')}\n` : ''}`
      writeFileSync(join(appDirPath, `${binaryName}.desktop`), desktopContent)

      // Copy or create icon
      if (opts.iconPath && existsSync(opts.iconPath)) {
        copyFileSync(opts.iconPath, join(appDirPath, `${binaryName}.png`))
      }
      else {
        // Create placeholder icon (1x1 PNG)
        const placeholderPng = Buffer.from([
          0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d,
          0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
          0x08, 0x02, 0x00, 0x00, 0x00, 0x90, 0x77, 0x53, 0xde, 0x00, 0x00, 0x00,
          0x0c, 0x49, 0x44, 0x41, 0x54, 0x08, 0xd7, 0x63, 0xf8, 0xff, 0xff, 0x3f,
          0x00, 0x05, 0xfe, 0x02, 0xfe, 0xdc, 0xcc, 0x59, 0xe7, 0x00, 0x00, 0x00,
          0x00, 0x49, 0x45, 0x4e, 0x44, 0xae, 0x42, 0x60, 0x82
        ])
        writeFileSync(join(appDirPath, `${binaryName}.png`), placeholderPng)
      }

      const appImageArch = opts.arch || normalizeLinuxArch().appImageArch

      // Use appimagetool if available (drain stdout/stderr to avoid 64 KB pipe deadlocks).
      // Default APPIMAGE_EXTRACT_AND_RUN=1 so FUSE-less CI containers succeed out of the box.
      const proc = spawn('appimagetool', [appDirPath, opts.outputPath], {
        env: { APPIMAGE_EXTRACT_AND_RUN: '1', ...process.env, ARCH: appImageArch },
      })
      let output = ''
      const appendOutput = (chunk: Buffer): void => {
        output += chunk.toString()
        if (output.length > 16384) output = output.slice(-8192)
      }
      proc.stdout?.on('data', appendOutput)
      proc.stderr?.on('data', appendOutput)

      proc.on('close', (code) => {
        removeTempDir(appDir)
        if (code === 0) {
          chmodSync(opts.outputPath, 0o755)
          resolve({ success: true, outputPath: opts.outputPath })
        }
        else {
          const detail = output.trim()
          resolve({
            success: false,
            error: detail
              ? `appimagetool exited with code ${code}: ${detail}`
              : `appimagetool exited with code ${code}. Install from https://appimage.github.io/appimagetool/`,
          })
        }
      })

      proc.on('error', (err) => {
        removeTempDir(appDir)
        resolve({ success: false, error: `appimagetool not found: ${err.message}` })
      })
    }
catch (error) {
      if (staging) removeTempDir(staging)
      resolve({ success: false, error: (error as Error).message })
    }
  })
}

/**
 * Detect current platform
 */
function detectPlatform(): 'macos' | 'windows' | 'linux' {
  switch (process.platform) {
    case 'darwin':
      return 'macos'
    case 'win32':
      return 'windows'
    default:
      return 'linux'
  }
}

/**
 * Simple packaging function for quick use
 */
export async function pack(options: {
  name: string
  version: string
  binaryPath: string
  outDir?: string
}): Promise<PackageResult[]> {
  return packageApp({
    ...options,
    platforms: [detectPlatform()],
  })
}
