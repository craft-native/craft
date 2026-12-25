import { createHash } from 'node:crypto'
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, resolve } from 'node:path'
import type { CraftConfig } from './index.js'

// ABI order: packages/zig/src/ios_permissions.zig. Never reorder existing bits.
export const iosPermissionNames = ['speech', 'microphone', 'camera', 'photos', 'location', 'contacts', 'calendar', 'bluetooth', 'motion', 'biometric', 'music', 'health', 'nfc'] as const
export type IOSPermission = typeof iosPermissionNames[number]

export const iosFeatureNames = [
  'storekit',
  'pdf',
  'database',
  'auth',
  'background_tasks',
  'ar',
  'ml',
  'widgets',
  'intents',
  'watch',
  'safari',
  'wallet',
  'crash_reporting',
  'maps',
  'media',
  'metal',
  'heart_rate',
  'live_activities',
  'native_screens',
  'scheduled_workouts',
  'remote_site_chooser',
] as const
export type IOSFeature = typeof iosFeatureNames[number]

export function usesNativeScreens(config: Partial<CraftConfig>): boolean {
  return config.renderer === 'native'
    || Boolean(config.nativeScreens && Object.keys(config.nativeScreens).length > 0)
    || Boolean(config.nativeBundle)
    || Boolean(config.nativeApp)
}

export function iosFeatures(config: Partial<CraftConfig>): IOSFeature[] {
  const enabled: Record<IOSFeature, boolean | undefined> = {
    storekit: config.enableInAppPurchase || config.enableAppReview,
    pdf: config.enablePDFViewer,
    database: config.enableLocalDatabase,
    auth: config.enableSocialAuth || config.enablePasskeys,
    background_tasks: config.enableBackgroundTasks || Boolean(config.backgroundRefresh?.enabled),
    ar: config.enableAR,
    ml: config.enableMLKit || config.enableQRScanner || config.enableCardScanner,
    widgets: config.enableWidgets || config.enableLiveActivities,
    intents: Boolean(config.appShortcuts?.length),
    watch: config.enableWatchApp,
    safari: config.renderer !== 'native' || Boolean(config.devServerURL),
    wallet: config.enableWallet,
    crash_reporting: Boolean(config.crashReporting?.key),
    maps: config.enableMaps || config.enableGeolocation,
    media: config.enableMedia || config.enableVideoRecording || config.enableAudioRecording || config.enableBackgroundAudio,
    metal: config.enableMetal,
    heart_rate: config.enableHeartRate,
    live_activities: config.enableLiveActivities,
    native_screens: usesNativeScreens(config),
    scheduled_workouts: config.enableScheduledWorkouts,
    remote_site_chooser: Boolean(config.remoteSiteChooser || config.remoteSiteSelection),
  }
  return iosFeatureNames.filter(name => enabled[name] === true)
}

export function iosPermissions(config: Partial<CraftConfig>): IOSPermission[] {
  const enabled: Record<IOSPermission, boolean | undefined> = {
    speech: config.enableSpeechRecognition,
    microphone: config.enableSpeechRecognition || config.enableAudioRecording || config.enableVideoRecording,
    camera: config.enableCamera || config.enableVideoRecording || config.enableQRScanner || config.enableCardScanner || config.enableAR,
    photos: config.enableCamera || config.enableVideoRecording,
    location: config.enableGeolocation || config.enableBackgroundLocation,
    contacts: config.enableContacts,
    calendar: config.enableCalendar,
    bluetooth: config.enableBluetooth || config.enableHeartRate,
    // The shake gesture reads the accelerometer, so it needs the same
    // framework code compiled in. It needs no usage description of its own:
    // NSMotionUsageDescription covers activity and pedometer data, which
    // raw acceleration is not.
    motion: config.enableMotionSensors || config.enableShakeGesture || config.enableBarometer || config.enablePedometer,
    biometric: config.enableBiometric,
    music: config.enableAppleMusic,
    health: config.enableHealthKit,
    nfc: config.enableNFC,
  }
  return iosPermissionNames.filter(name => enabled[name] === true)
}

export function iosPermissionMask(config: Partial<CraftConfig>): number {
  return iosPermissions(config).reduce((mask, name) => mask | (1 << iosPermissionNames.indexOf(name)), 0)
}

/** Bake gates into restored sources too; existing Xcode projects may have stale build flags. */
export function renderPermissionSource(source: string, config: Partial<CraftConfig>): string {
  const enabledPermissions = new Set(iosPermissions(config))
  const enabledFeatures = new Set(iosFeatures(config))
  const isEnabled = (permission?: string, feature?: string, music?: string): boolean => {
    if (feature) {
      const name = feature.toLowerCase() as IOSFeature
      if (!iosFeatureNames.includes(name)) throw new Error(`Unknown Swift feature gate: ${name}`)
      return enabledFeatures.has(name)
    }
    const name = (music ? 'music' : permission!.toLowerCase()) as IOSPermission
    if (!iosPermissionNames.includes(name)) throw new Error(`Unknown Swift permission gate: ${name}`)
    return enabledPermissions.has(name)
  }

  // Strip disabled import-only blocks completely so Swift never autolinks unused Apple frameworks.
  const withoutDisabledImports = source.replace(
    /^[ \t]*#if CRAFT_(?:PERMISSION_([A-Z]+)|FEATURE_([A-Z0-9_]+)|APPLE_(MUSIC))\b[ \t]*\r?\n((?:[ \t]*import [^\r\n]+\r?\n)+)[ \t]*#endif[ \t]*(?:\r?\n)?/gm,
    (match, permission, feature, music) => (isEnabled(permission, feature, music) ? match : ''),
  )

  return withoutDisabledImports.replace(/^([ \t]*#if[ \t]+)(.+)$/gm, (_line, prefix: string, expr: string) => {
    const rewritten = expr.replace(/\bCRAFT_(?:PERMISSION_([A-Z]+)|FEATURE_([A-Z0-9_]+)|APPLE_(MUSIC))\b/g, (_tok, permission, feature, music) => {
      return isEnabled(permission, feature, music) ? 'true' : 'false'
    })
    return `${prefix}${rewritten}`
  })
}

const archives = ['libcraft-ios.a', 'libcraft-ios-simulator-arm64.a', 'libcraft-ios-simulator-x64.a'] as const
const digest = (path: string) => createHash('sha256').update(readFileSync(path)).digest('hex')

/** Refuse stale or mismatched archives before replacing a working runtime. */
export function verifyRuntimeProfile(directory: string, config: Partial<CraftConfig>): void {
  if (!existsSync(join(directory, 'ios-permissions.json')))
    throw new Error('Unprofiled Zig runtime: use runtimeSource to build archives for this app')
  const profile = JSON.parse(readFileSync(join(directory, 'ios-permissions.json'), 'utf8'))
  if (profile.version !== 1 || profile.mask !== iosPermissionMask(config))
    throw new Error('Zig runtime permission profile does not match craft.config.json; rebuild it for this app')
  if (!existsSync(join(directory, archives[0])) || !archives.slice(1).some(name => existsSync(join(directory, name))))
    throw new Error('Zig runtime must include device and simulator archives')
  for (const name of archives) {
    if (!existsSync(join(directory, name)) && !profile.sha256?.[name]) continue
    if (!existsSync(join(directory, name)) || profile.sha256?.[name] !== digest(join(directory, name)))
      throw new Error(`Zig runtime archive identity mismatch: ${name}; rebuild it for this app`)
  }
}

export function writeInstalledProfile(directory: string, config: Partial<CraftConfig>, source?: string): void {
  const paths = ['device/libcraft-ios.a', 'simulator/libcraft-ios.a']
  writeFileSync(join(directory, 'profile.json'), JSON.stringify({ version: 1, mask: iosPermissionMask(config), source,
    sha256: Object.fromEntries(paths.map(path => [path, digest(join(directory, path))])),
  }, null, 2))
}

export function verifyInstalledProfile(directory: string, config: Partial<CraftConfig>): void {
  if (!existsSync(join(directory, 'profile.json')))
    throw new Error('Unprofiled Zig runtime: regenerate this project with runtimeSource before omitting permission descriptions')
  const profile = JSON.parse(readFileSync(join(directory, 'profile.json'), 'utf8'))
  if (profile.version !== 1 || profile.mask !== iosPermissionMask(config))
    throw new Error('Installed Zig runtime permission profile is stale; rebuild it for craft.config.json')
  for (const path of ['device/libcraft-ios.a', 'simulator/libcraft-ios.a']) {
    if (!existsSync(join(directory, path)) || profile.sha256?.[path] !== digest(join(directory, path)))
      throw new Error(`Installed Zig runtime identity mismatch: ${path}; rebuild it for this app`)
  }
}

/** Build from an explicitly supplied Craft Zig source package, never a guessed checkout. */
export async function withAppRuntime<T>(source: string, config: Partial<CraftConfig>, use: (directory: string) => Promise<T>): Promise<T> {
  const root = resolve(source)
  const manifest = readFileSync(join(root, 'build.zig.zon'), 'utf8')
  const version = /\.minimum_zig_version\s*=\s*"([^"]+)"/.exec(manifest)?.[1]
  if (!version) throw new Error('Craft Zig source must declare its pinned minimum_zig_version')
  const zig = process.env.CRAFT_ZIG || 'zig'
  const actual = Bun.spawnSync([zig, 'version'], { stdout: 'pipe', stderr: 'pipe' })
  if (actual.exitCode !== 0 || actual.stdout.toString().trim() !== version)
    throw new Error(`Per-app iOS runtime requires Zig ${version}; set CRAFT_ZIG to that executable`)
  const output = mkdtempSync(join(tmpdir(), 'craft-ios-runtime-'))
  try {
    const names = iosPermissions(config)
    const command = [zig, 'build', 'build-ios-all', `-Dios-permissions=${names.join(',') || 'none'}`, '-Djs-runtime=false', '-Doptimize=ReleaseFast', '--prefix', output]
    const child = Bun.spawn(command, { cwd: root, stdout: 'inherit', stderr: 'inherit' })
    if (await child.exited !== 0) throw new Error('Per-app iOS Zig runtime build failed; installed runtime was not replaced')
    const directory = join(output, 'lib')
    const profile = JSON.parse(readFileSync(join(directory, 'ios-permissions.json'), 'utf8'))
    if (profile.version !== 1 || profile.mask !== iosPermissionMask(config))
      throw new Error('Craft Zig source did not build the requested iOS permission profile')
    profile.sha256 = Object.fromEntries(archives.map(name => [name, digest(join(directory, name))]))
    writeFileSync(join(directory, 'ios-permissions.json'), `${JSON.stringify(profile, null, 2)}\n`)
    verifyRuntimeProfile(directory, config)
    return await use(directory)
  }
  finally {
    rmSync(output, { recursive: true, force: true })
  }
}
