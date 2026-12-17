import { cpSync, existsSync, mkdirSync, readFileSync, rmSync, statSync, writeFileSync } from 'node:fs'
import { dirname, join, resolve } from 'node:path'
import { generateTvosBrandAssets } from './brand-assets.js'
import { buildTvosLayoutXCFramework } from './xcframework.js'

export { generateTvosBrandAssets } from './brand-assets.js'
export { auditTvosTemplates, FORBIDDEN_TVOS_PATTERNS } from './source-audit.js'
export { buildTvosLayoutXCFramework } from './xcframework.js'

export const nativeRouteBundles = true
export const nativeRouteRuntime = true
export const nativeGrid2D = true
export const tvFocusEngine = true
export const topShelf = true

export interface CraftTvosConfig {
  appName: string
  bundleId: string
  teamId?: string
  version?: string
  buildNumber?: string
  deploymentTarget?: string
  url?: string
  appearance?: 'light' | 'dark' | 'system'
  backgroundColor?: string
  backgroundColorDark?: string
  tintColor?: string
  keepAwake?: boolean
  appGroup?: string
  bonjour?: {
    serviceType?: string
    localNetworkUsageDescription?: string
  }
  topShelf?: {
    enabled: boolean
    style?: 'inset' | 'sectioned'
  }
  initialScreen?: string
  nativeScreens?: Record<string, string>
  icon?: string
}

export interface CraftTvosInitOptions {
  name: string
  bundleId: string
  teamId?: string
  output: string
  config: CraftTvosConfig
  simulatorOnly?: boolean
  log?: (line: string) => void
}

export interface CraftTvosBuildOptions {
  output: string
  nativeBundlePath?: string
  nativeRoutesDir?: string
  xcodegenBin?: string
  generateProject?: boolean
  compile?: 'simulator' | 'device' | false
  log?: (line: string) => void
}

const TEMPLATES_DIR = resolve(dirname(import.meta.dir), 'templates')
const SHARED_MUTATION_SWIFT = resolve(dirname(import.meta.dir), '../ios/templates/CraftNativeMutation.swift')

function sanitizeTargetName(name: string): string {
  const cleaned = name.replace(/[^A-Za-z0-9]/g, '')
  return cleaned.length > 0 ? cleaned : 'CraftTVApp'
}

function renderTemplate(templatePath: string, vars: Record<string, string>): string {
  let content = readFileSync(templatePath, 'utf8')
  for (const [key, val] of Object.entries(vars))
    content = content.replaceAll(`{{${key}}}`, val)
  return content
}

export async function init(options: CraftTvosInitOptions): Promise<{ output: string; targetName: string }> {
  const output = resolve(options.output)
  const targetName = sanitizeTargetName(options.name || options.config.appName)
  const sourcesDir = join(output, 'Sources')
  const frameworksDir = join(output, 'Frameworks')
  const distDir = join(output, 'dist')
  const assetsDir = join(output, 'Assets.xcassets')

  mkdirSync(sourcesDir, { recursive: true })
  mkdirSync(frameworksDir, { recursive: true })
  mkdirSync(distDir, { recursive: true })
  mkdirSync(assetsDir, { recursive: true })

  // 1. Copy Swift tvOS templates + shared CraftNativeMutation.swift
  for (const swiftFile of [
    'CraftTVApplication.swift',
    'CraftTVFocus.swift',
    'CraftTVRemote.swift',
    'CraftTVRuntime.swift',
    'CraftTVRenderer.swift',
    'CraftTVTestDriver.swift',
  ]) {
    cpSync(join(TEMPLATES_DIR, swiftFile), join(sourcesDir, swiftFile))
  }
  if (existsSync(SHARED_MUTATION_SWIFT))
    cpSync(SHARED_MUTATION_SWIFT, join(sourcesDir, 'CraftNativeMutation.swift'))

  // 2. Build CraftLayout.xcframework from shared Zig 2D Grid layout core
  await buildTvosLayoutXCFramework({
    outdir: frameworksDir,
    simulatorOnly: options.simulatorOnly,
    log: options.log,
  })

  // 3. Generate tvOS .brandassets parallax App Icon & Top Shelf banners
  await generateTvosBrandAssets({
    assetsDir,
    iconPath: options.config.icon,
    accentHex: options.config.tintColor,
    backgroundHex: options.config.backgroundColorDark ?? options.config.backgroundColor,
  })

  // 4. Write craft.config.json, Info.plist, PrivacyInfo.xcprivacy, and optional TopShelf target
  writeFileSync(join(output, 'craft.config.json'), `${JSON.stringify({
    appName: options.config.appName,
    bundleId: options.config.bundleId,
    url: options.config.url,
    appearance: options.config.appearance ?? 'dark',
    backgroundColor: options.config.backgroundColor ?? '#07090F',
    backgroundColorDark: options.config.backgroundColorDark ?? '#07090F',
    tintColor: options.config.tintColor ?? '#6366F1',
    keepAwake: options.config.keepAwake ?? true,
    appGroup: options.config.appGroup,
    initialScreen: options.config.initialScreen ?? 'TV',
    nativeScreens: options.config.nativeScreens,
  }, null, 2)}\n`)

  const uiStyle = options.config.appearance === 'light'
    ? 'Light'
    : options.config.appearance === 'dark'
      ? 'Dark'
      : 'Automatic'

  const bundleParts = options.bundleId.split('.')
  const bundlePrefix = bundleParts.length > 1 ? bundleParts.slice(0, -1).join('.') : options.bundleId

  writeFileSync(join(output, 'Info.plist'), renderTemplate(join(TEMPLATES_DIR, 'Info.plist.template'), {
    APP_NAME: options.config.appName,
    LOCAL_NETWORK_DESCRIPTION: options.config.bonjour?.localNetworkUsageDescription
      ?? `${options.config.appName} discovers and connects to your dashboard server on the local network.`,
    BONJOUR_SERVICE_TYPE: options.config.bonjour?.serviceType ?? '_stacks-dash._tcp',
    UI_STYLE: uiStyle,
  }))
  cpSync(join(TEMPLATES_DIR, 'PrivacyInfo.xcprivacy'), join(output, 'PrivacyInfo.xcprivacy'))

  let topShelfDependency = ''
  let topShelfTarget = ''
  if (options.config.topShelf?.enabled && options.config.appGroup) {
    const shelfDir = join(output, 'TopShelf')
    mkdirSync(shelfDir, { recursive: true })
    cpSync(join(TEMPLATES_DIR, 'CraftTVTopShelf.swift'), join(shelfDir, 'CraftTVTopShelf.swift'))
    writeFileSync(join(shelfDir, 'Info.plist'), renderTemplate(join(TEMPLATES_DIR, 'TopShelf.Info.plist.template'), {
      APP_NAME: options.config.appName,
      APP_GROUP: options.config.appGroup,
    }))
    topShelfDependency = `      - target: ${targetName}TopShelf\n        embed: true`
    topShelfTarget = `  ${targetName}TopShelf:\n    type: app-extension\n    platform: tvOS\n    sources:\n      - TopShelf\n    dependencies:\n      - sdk: TVServices.framework\n    settings:\n      INFOPLIST_FILE: TopShelf/Info.plist\n      PRODUCT_BUNDLE_IDENTIFIER: ${options.bundleId}.topshelf\n      TARGETED_DEVICE_FAMILY: "3"\n      SDKROOT: appletvos`
  }

  writeFileSync(join(output, 'project.yml'), renderTemplate(join(TEMPLATES_DIR, 'project.yml.template'), {
    APP_NAME: targetName,
    BUNDLE_ID_PREFIX: bundlePrefix,
    BUNDLE_ID: options.bundleId,
    TVOS_VERSION: options.config.deploymentTarget ?? '17.0',
    VERSION: options.config.version ?? '1.0.0',
    BUILD_NUMBER: options.config.buildNumber ?? '1',
    TEAM_ID: options.teamId ?? options.config.teamId ?? '',
    TOP_SHELF_DEPENDENCY: topShelfDependency,
    TOP_SHELF_TARGET: topShelfTarget,
  }))

  return { output, targetName }
}

export async function build(options: CraftTvosBuildOptions): Promise<{ projectPath?: string; appPath?: string }> {
  const output = resolve(options.output)
  const distDir = join(output, 'dist')
  mkdirSync(distDir, { recursive: true })

  if (options.nativeRoutesDir && existsSync(options.nativeRoutesDir)) {
    const dest = join(distDir, 'native-screens')
    rmSync(dest, { recursive: true, force: true })
    cpSync(options.nativeRoutesDir, dest, { recursive: true })
  }
  else if (options.nativeBundlePath && existsSync(options.nativeBundlePath)) {
    if (statSync(options.nativeBundlePath).isDirectory()) {
      const dest = join(distDir, 'native-screens')
      rmSync(dest, { recursive: true, force: true })
      cpSync(options.nativeBundlePath, dest, { recursive: true })
    }
    else {
      cpSync(options.nativeBundlePath, join(distDir, 'native-screen.js'))
    }
  }

  let projectPath: string | undefined
  if (options.generateProject !== false) {
    const xcodegen = options.xcodegenBin ?? 'xcodegen'
    const gen = Bun.spawn([xcodegen, 'generate'], { cwd: output, stdout: 'pipe', stderr: 'pipe' })
    const [code, _out, err] = await Promise.all([gen.exited, new Response(gen.stdout).text(), new Response(gen.stderr).text()])
    if (code !== 0)
      throw new Error(`xcodegen generate failed for tvOS (exit ${code}): ${err.trim()}`)
    const yml = readFileSync(join(output, 'project.yml'), 'utf8')
    const match = /^name:\s*(.+)$/m.exec(yml)
    const projName = match ? match[1].trim() : 'CraftTVApp'
    projectPath = join(output, `${projName}.xcodeproj`)

    if (options.compile) {
      const sdk = options.compile === 'device' ? 'appletvos' : 'appletvsimulator'
      const destination = options.compile === 'device' ? 'generic/platform=tvOS' : 'generic/platform=tvOS Simulator'
      const args = [
        'xcodebuild',
        '-project', projectPath,
        '-scheme', projName,
        '-sdk', sdk,
        '-destination', destination,
        '-configuration', 'Debug',
        '-derivedDataPath', join(output, '.DerivedData'),
        'ARCHS=arm64',
        'ONLY_ACTIVE_ARCH=YES',
        'CODE_SIGNING_ALLOWED=NO',
        'build',
      ]
      options.log?.(`Building tvOS (${sdk})...`)
      const xb = Bun.spawn(args, { cwd: output, stdout: 'pipe', stderr: 'pipe' })
      const [xbCode, xbOut, xbErr] = await Promise.all([xb.exited, new Response(xb.stdout).text(), new Response(xb.stderr).text()])
      if (xbCode !== 0) {
        const errorLines = `${xbOut}\n${xbErr}`.split('\n').filter(l => /error:|failed/i.test(l)).slice(0, 30).join('\n')
        throw new Error(`xcodebuild (${sdk}) failed (exit ${xbCode}):\n${errorLines || (xbErr || xbOut).slice(-1200)}`)
      }
      const productsDir = join(output, '.DerivedData/Build/Products', `Debug-${sdk}`)
      return { projectPath, appPath: join(productsDir, `${projName}.app`) }
    }
  }

  return { projectPath }
}
