import { cp, mkdir, stat } from 'node:fs/promises'
import { existsSync } from 'node:fs'
import { join, resolve } from 'node:path'
import process from 'node:process'
import { assertZigJsEngine } from './engine.js'
import { resolveMacOSToolchain } from './toolchain.js'

export { assertZigJsEngine, systemEngineUse } from './engine.js'
export { macosToolchain, pantryExecutable, resolveMacOSToolchain, resolveZig, toolchainCacheDir } from './toolchain.js'
export type { MacOSToolchain } from './toolchain.js'
/** Whether the macOS AppKit host supports per-route `native-screens/` bundle directories (`__runtime.js` + `<Route>.js`). */
export const nativeRouteBundles = true

export interface MacOSNativeBuildOptions {
  outdir: string
  /** A compiled stx native route bundle, never HTML. */
  nativeBundle: string
  /** Compile the host and its libraries for this minimum macOS version. */
  minimumSystemVersion?: string
  /** Defaults to the pinned compiler, installed by Pantry (see `resolveMacOSToolchain`). */
  zig?: string
  /** zig-js checkout and its public static archive. Default: the pinned revision, fetched and built once. No system JSC fallback. */
  zigJS?: { source: string, library: string }
  /** Where the toolchain is cached; default `~/.cache/craft/toolchain`. */
  toolchainDir?: string
  /**
   * Link WebKit so screens can show web pages in a `<WebView tab="...">` and drive
   * tabs through `craft.web` (a browser, a help viewer). Off by default: the host
   * then links no WebKit at all, and `WebView` reports itself unsupported.
   */
  webkit?: boolean
  /**
   * Compile the in-app updater behind `craft.updater`: the host asks the feed
   * named by `updates` in `craft-app.json`, verifies and installs a newer
   * build, and relaunches. For a build people download (Developer ID) and for
   * development. Off by default, and it must stay off for a Mac App Store
   * build: the host then holds none of the updater's code, and `craft.updater`
   * answers `unavailable`.
   */
  updater?: boolean
  /**
   * Link AVKit for `<Video>` controls and audio/video attachment preview panels.
   * Off by default so apps without media playback do not link AVKit.
   */
  media?: boolean
  /**
   * Link AVFoundation for `craft.audio` (bundled sounds, ambient soundscapes, chimes).
   * Off by default so apps without audio playback do not link AVFoundation.
   */
  audio?: boolean
  /**
   * Link UserNotifications for `craft.notifications`.
   * Off by default so apps without native notifications do not link UserNotifications.
   */
  notifications?: boolean
  /**
   * Link MapKit for `<Map>` with `MapMarker`, `MapPolyline` and `MapPolygon` children, and the
   * `Map` module's animated camera (`flyTo`, `fitBounds`, `animateCamera`). Off by default so apps
   * without a map link no MapKit; `Map` then reports itself unsupported.
   */
  maps?: boolean
  /**
   * Compile the local `--test-dir` automation driver (`CRAFT_TEST_DRIVER`).
   * Off by default and must stay off for production builds.
   */
  testDriver?: boolean
}

/** A Swift file the iOS and macOS hosts share: in the iOS templates of a checkout, beside the macOS ones in the package. */
export function sharedSwiftSource(name: string, templates: string): string {
  const checkout = join(templates, '../../ios/templates', name)
  return existsSync(checkout) ? checkout : join(templates, name)
}

export function macosFeatureSwiftFlags(options: Pick<MacOSNativeBuildOptions, 'webkit' | 'updater' | 'media' | 'audio' | 'notifications' | 'maps' | 'testDriver'>, templates: string): string[] {
  const flags: string[] = []
  if (options.media) flags.push('-D', 'CRAFT_MEDIA', '-framework', 'AVKit')
  if (options.audio) flags.push('-D', 'CRAFT_AUDIO', '-framework', 'AVFoundation', join(templates, 'CraftMacAudio.swift'))
  if (options.notifications) flags.push('-D', 'CRAFT_NOTIFICATIONS', '-framework', 'UserNotifications')
  if (options.webkit) flags.push('-D', 'CRAFT_WEBKIT', '-framework', 'WebKit', join(templates, 'CraftMacWebView.swift'))
  if (options.updater) flags.push('-D', 'CRAFT_UPDATER', join(templates, 'CraftMacUpdater.swift'))
  if (options.maps) flags.push('-D', 'CRAFT_MAPS', '-framework', 'MapKit', '-framework', 'CoreLocation', sharedSwiftSource('CraftVectorTiles.swift', templates), sharedSwiftSource('CraftVectorMap.swift', templates), join(templates, 'CraftMacMap.swift'))
  if (options.testDriver) flags.push('-D', 'CRAFT_TEST_DRIVER')
  return flags
}

/** Compile Craft's AppKit host and the shared Zig layout core. No WebKit unless `webkit` is set. */
export async function buildMacOSNative(options: MacOSNativeBuildOptions): Promise<{ executable: string, bundle: string }> {
  if (process.platform !== 'darwin') throw new Error('The AppKit host must be built on macOS.')
  const outdir = resolve(options.outdir)
  const templates = join(import.meta.dir, '../templates')
  const sourceRoot = join(import.meta.dir, '../..')
  const layout = existsSync(join(sourceRoot, 'zig/src/native_layout.zig'))
    ? join(sourceRoot, 'zig/src/native_layout.zig') : join(templates, 'native_layout.zig')
  const mutation = sharedSwiftSource('CraftNativeMutation.swift', templates)
  if (!existsSync(options.nativeBundle)) throw new Error(`Native STX bundle not found: ${options.nativeBundle}`)
  const minimum = options.minimumSystemVersion
  if (minimum !== undefined && !/^\d+(?:\.\d+){0,2}$/.test(minimum))
    throw new Error('minimumSystemVersion must be a macOS version such as 13.0.')
  const arch = process.arch === 'arm64' ? 'arm64' : 'x86_64'
  const zigArch = arch === 'arm64' ? 'aarch64' : 'x86_64'
  const zigTarget = minimum === undefined ? undefined : `${zigArch}-macos.${minimum}`
  const zigTargetArgs = zigTarget ? ['-target', zigTarget] : []
  const appleTargetArgs = minimum === undefined ? [] : ['-target', `${arch}-apple-macos${minimum}`]
  await mkdir(outdir, { recursive: true })
  async function run(args: string[]): Promise<void> {
    const child = Bun.spawn(args, { stdout: 'inherit', stderr: 'inherit' })
    if (await child.exited !== 0) throw new Error(`Native build failed: ${args[0]}`)
  }
  const toolchain = options.zig && options.zigJS ? undefined : await resolveMacOSToolchain({ cacheDir: options.toolchainDir, target: zigTarget, log: line => console.log(line) })
  const zig = options.zig || toolchain!.zig
  const layoutLibrary = join(outdir, 'libcraft-layout.a')
  await run([zig, 'build-lib', layout, ...zigTargetArgs, '-O', 'ReleaseSmall', '-fstrip', '-static', '-lc', `-femit-bin=${layoutLibrary}`])
  const executable = join(outdir, 'craft-native-macos')
  const engine = options.zigJS || toolchain!.zigJS
  if (!existsSync(engine.library)) throw new Error(`Build zig-js first: ${engine.library}`)
  if (!existsSync(join(engine.source, 'include/module.modulemap'))) throw new Error('zig-js must expose its owned ZigJS Swift module.')
  const bridge = join(outdir, 'zig-js-objc.o')
  const dispatch = join(outdir, 'zig-js-dispatch.o')
  const assembly = join(engine.source, `src/objc_abi_${zigArch}.S`)
  await run(['xcrun', 'clang', ...appleTargetArgs, '-Oz', '-fobjc-arc', '-fblocks', '-Wno-incomplete-implementation', '-I', join(engine.source, 'include'), '-include', join(engine.source, 'include/ZigJS.h'), '-c', join(engine.source, 'src/objc_bridge.m'), '-o', bridge])
  await run([zig, 'build-obj', join(engine.source, 'src/objc_abi_dispatch.zig'), assembly, ...zigTargetArgs, '-O', 'ReleaseSmall', '-fstrip', `-femit-bin=${dispatch}`])
  const featureFlags = macosFeatureSwiftFlags(options, templates)
  await run(['swiftc', ...appleTargetArgs, '-Osize', '-whole-module-optimization', '-lto=llvm-thin', '-swift-version', '5', '-I', join(engine.source, 'include'), '-framework', 'Cocoa', ...featureFlags,
    join(templates, 'CraftMacRuntime.swift'), join(templates, 'CraftMacRenderer.swift'), join(templates, 'CraftMacTerminal.swift'), join(templates, 'CraftMacApplication.swift'), mutation,
    bridge, dispatch, engine.library, layoutLibrary,
    // The renderer finds these by name while it runs, which the linker cannot see: unnamed here, they are stripped.
    '-Xlinker', '-u', '-Xlinker', '_craft_native_flex_row_justified',
    '-Xlinker', '-u', '-Xlinker', '_craft_native_grid_v2',
    '-Xlinker', '-u', '-Xlinker', '_craft_native_flex_line_breaks',
    '-Xlinker', '-u', '-Xlinker', '_craft_native_flex_line_distribution',
    '-Xlinker', '-dead_strip', '-o', executable])
  await run(['xcrun', 'strip', '-x', executable])
  await assertZigJsEngine(executable)
  const isDir = (await stat(options.nativeBundle)).isDirectory()
  const bundle = join(outdir, isDir ? 'native-screens' : 'native-screen.js')
  if (resolve(options.nativeBundle) !== bundle) await cp(options.nativeBundle, bundle, { recursive: isDir })
  return { executable, bundle }
}
