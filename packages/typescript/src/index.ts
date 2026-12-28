/**
 * Craft - Build desktop apps with web languages
 * TypeScript SDK powered by Bun
 */

import { execFile, spawn, type ChildProcess } from 'node:child_process'
import { writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { promisify } from 'node:util'
import { CRAFT_CLI_SPAWN_MARKER, craftBinaryNotFoundMessage, resolveCraftBinary } from './binary-resolver.js'
import { SDK_VERSION } from './sdk-version.js'
import { createTempDir, removeTempDir } from './temp-dir.js'
import type { AppConfig, WindowOptions } from './types.js'

const execFileAsync = promisify(execFile)

/** Tracks whether we've already warned about a binary/SDK version mismatch so each process logs once. */
let versionMismatchWarned = false

/**
 * Probe the native binary for its `--version`, compare it to the SDK
 * version, and warn (once) when they don't match. Best-effort: a binary
 * that doesn't support `--version` is silently ignored.
 */
async function probeBinaryVersion(craftPath: string): Promise<void> {
  if (versionMismatchWarned) return
  try {
    const { stdout } = await execFileAsync(craftPath, ['--version'], { timeout: 2000 })
    const nativeVersion = parseCraftVersionOutput(stdout)
    const sdkVersion = SDK_VERSION
    if (sdkVersion !== 'unknown' && nativeVersion && nativeVersion !== sdkVersion) {
      versionMismatchWarned = true
      console.warn(
        `⚠️  Craft binary/SDK version mismatch: SDK=${sdkVersion}, native=${nativeVersion}.\n`
        + '   This is usually fine across patch releases but may produce surprising behavior across minors.',
      )
    }
  }
  catch {
    // Binary may not implement --version, or may be slow; don't block startup.
  }
}

/**
 * The version a `craft --version` first line reports, whichever form it takes:
 * `craft version 0.0.92`, `craft/0.0.92 darwin-arm64 bun-v1.4.1`,
 * `craft 0.0.92`, `v0.0.92`, or a bare `0.0.92`.
 *
 * The slash form is the CLI's own, and used to survive the strip intact, so
 * the whole line was compared against a semver and never matched — two
 * identical versions reported as drift, on the one path where the real fault
 * was that PATH had resolved to the CLI at all (#236).
 */
export function parseCraftVersionOutput(output: string): string {
  const firstLine = output.trim().split(/\r?\n/, 1)[0] ?? ''
  const withoutName = firstLine.replace(/^craft(?:\s+version)?[\s/]+/i, '').trim()
  const firstToken = withoutName.split(/\s+/, 1)[0] ?? ''
  return firstToken.replace(/^v/, '').trim()
}

/** How much of a quiet child's stderr is kept for its failure message. */
const STDERR_TAIL_LIMIT = 4000

/**
 * The rejection for a child that exited non-zero.
 *
 * Whatever the child managed to say comes first, because it is the only part
 * that can name the actual fault. `quiet` used to map to `stdio: 'ignore'`,
 * which threw that away and then told the caller to read output that no
 * longer existed — leaving `exited with code 1` as the whole of the error
 * (#236).
 */
export function craftProcessFailedMessage(code: number | null, stderr: string, quiet: boolean): string {
  const said = stderr.trim()
  const header = `❌ Craft process exited with code ${code}`
  if (said) return `${header}\n\n${said}`

  const where = quiet
    ? 'It wrote nothing to stderr. Re-run without `quiet` to see its full output.'
    : 'Check the console output above for more details.'
  return (
    `${header}\n\n`
    + 'This may indicate:\n'
    + '  • Invalid window configuration\n'
    + '  • Malformed HTML content\n'
    + '  • System resource constraints\n\n'
    + where
  )
}

// Export packaging API
export { createDiskImage, packageApp, pack, macOSRuntimeExecutablePath, type PackageConfig, type PackageResult } from './package.js'

// Export binary resolution. Craft ships through the pantry registry, and this is
// the single source of truth for finding the native binary (PATH, or CRAFT_BIN
// for local builds). Anything that spawns craft itself — the stx desktop
// package, for instance — must resolve it the same way rather than probing paths
// of its own.
export { craftBinaryNotFoundMessage, resolveCraftBinary } from './binary-resolver.js'

// Export utilities
export * from './utils/index.js'

// Export API modules
export * from './api/index.js'

// Namespace export so consumers can also do `import { components } from '....js'`
// and reach every symbol from `./components` without name clashes against the
// API surface. The flat (selective) re-exports below are kept for backwards
// compatibility, but new code should prefer `components.X` to avoid surprises
// when new exports are added on either side.
export * as components from './components/index.js'

// Export component abstractions (React Native-style primitives)
// Use explicit exports to avoid conflicts with names from './api/index.js':
// Excluded duplicates: Sidebar, createSidebar, SidebarItem, SidebarSection,
// SidebarConfig, TouchBarItem, TableColumn, Platform
export {
  // Sidebar (component variants, aliased to avoid conflict with api/sidebar)
  createTahoeSidebar,
  createArcSidebar,
  createOrbStackSidebar,
  sidebarItem,
  sidebarSection,
  sidebarSeparator,
  tahoeStyle,
  arcStyle,
  orbstackStyle,

  // Native UI Components
  createSplitView,
  SplitViewInstance,
  createFileBrowser,
  FileBrowserInstance,
  createOutlineView,
  OutlineViewInstance,
  createTableView,
  TableViewInstance,
  showQuickLook,
  hideQuickLook,
  canQuickLook,
  showColorPicker,
  showFontPicker,
  showDatePicker,
  createProgress,
  ProgressInstance,
  setToolbar,
  updateToolbarItem,
  setToolbarVisible,
  setTouchBar,
  updateTouchBarItem,

  // Animated & StyleSheet
  StyleSheet,
  Animated,
} from './components/index.js'
export type {
  // Sidebar types (excluding duplicates with api)
  ContextMenuItem,
  SidebarStyle,
  SidebarPosition,
  SidebarHeaderConfig,
  SidebarFooterConfig,
  SidebarEventType,
  SidebarEventMap,
  SidebarEventHandler,

  // Native component types (excluding duplicates with api)
  ComponentProps,
  ComponentInstance,
  SplitViewOrientation,
  SplitViewDividerStyle,
  SplitViewConfig,
  FileBrowserConfig,
  FileBrowserSelection,
  OutlineItem,
  OutlineViewConfig,
  TableRow,
  TableViewConfig,
  QuickLookConfig,
  ColorPickerConfig,
  FontPickerConfig,
  FontResult,
  DatePickerConfig,
  ProgressConfig,
  ToolbarItem,
  ToolbarConfig,
  TouchBarConfig,

  // Style types
  FlexStyle,
  LayoutStyle,
  SpacingStyle,
  BorderStyle,
  ColorStyle,
  ShadowStyle,
  TransformOriginKeyword,
  TransformOriginValue,
  TransformStyle,
  ViewStyle,
  TextStyleProps,
  TextStyle,
  ImageObjectFit,
  ImageStyleProps,
  ImageStyle,

  // Component props
  BaseProps,
  ViewProps,
  SafeAreaViewProps,
  KeyboardAvoidingViewProps,
  StatusBarProps,
  RefreshControlProps,
  TextProps,
  TextSpan,
  ButtonProps,
  LinkProps,
  TouchableOpacityProps,
  TouchableHighlightProps,
  ImageSource,
  ImageProps,
  ImageBackgroundProps,
  SvgPaintProps,
  SvgProps,
  GProps,
  SvgShapeProps,
  PathProps,
  LineProps,
  RectProps,
  CircleProps,
  EllipseProps,
  PolylineProps,
  PolygonProps,
  SvgTextProps,
  IconProps,
  VideoProps,
  MapRegion,
  MapProps,
  MapPolylineOverlay,
  MapMarkerOverlay,
  MapPolylineProps,
  MapPolygonProps,
  MapMarkerProps,
  ScrollViewProps,
  PressableProps,
  TextInputProps,
  TextInputSuggestion,
  KeyboardType,
  ReturnKeyType,
  SwitchProps,
  CheckboxProps,
  SliderProps,
  PickerOption,
  PickerProps,
  DatePickerChange,
  DatePickerProps,
  ActivityIndicatorProps,
  FlatListProps,
  SectionListSection,
  SectionListProps,
  ModalProps,

  // Events
  LayoutEvent,
  ScrollEvent,
  GesturePhase,
  PanAxis,
  PointerType,
  PanEvent,
  PointerMoveEvent,
  HoverEvent,
} from './components/index.js'

// Export styling utilities (Headwind CSS integration + Sidebar styles)
export * from './styles/headwind.js'
export * from './styles/index.js'

// Export framework-specific optimizations
export * from './optimizations/index.js'

// Export auto-updater (delta/differential update support)
export * as updater from './updater/index.js'

// Also export the updater surface top-level. An app that self-updates needs the
// class and the manifest builder by name; reaching them only through the
// namespace left them untyped for anything re-exporting this package.
export { AutoUpdater, generateUpdateManifest } from './updater/index.js'
export type {
  AutoCheckOptions,
  CheckForUpdatesOptions,
  UpdateInfo as UpdateManifest,
  UpdateProgress,
  UpdaterConfig,
  UpdaterEvent,
  PlatformUpdate,
} from './updater/index.js'

// The macOS bundle primitives the updater is built on. Verifying a signature,
// unpacking a DMG and swapping a bundle atomically are wanted well outside an
// update flow — by installers, by CI, and by any app that wants to prove it is
// running the build it thinks it is.
export {
  canReplaceBundle,
  clearQuarantine,
  dittoBundle,
  extractBundle,
  extractBundleFromDmg,
  extractBundleFromZip,
  readBundleIdentity,
  swapBundle,
  verifyBundleTrust,
} from './updater/index.js'
export type {
  BundleIdentity,
  BundleTrustFailure,
  BundleTrustPolicy,
  BundleTrustResult,
  StagedBundle,
  SwapResult,
} from './updater/index.js'

/**
 * Decide whether to enable dev defaults (hot-reload + devtools).
 *
 * Defaults to `false` (secure production posture) unless `CRAFT_ENV` or
 * `NODE_ENV` explicitly requests development (`development` / `dev`).
 * Standalone compiled binaries (`$bunfs`, `process.pkg`, `process.isPackaged`)
 * are always treated as production unless `CRAFT_ENV` explicitly overrides.
 */
function detectDevMode(): boolean {
  if (typeof process === 'undefined') return false
  const craftEnv = (process.env.CRAFT_ENV || '').toLowerCase()
  if (craftEnv === 'development' || craftEnv === 'dev') return true
  if (craftEnv === 'production' || craftEnv === 'prod') return false

  // Treat Bun `--compile` virtual filesystem (`$bunfs` / `~BUN`), pkg, and Electron packaged apps as production.
  const proc = process as unknown as { pkg?: unknown; isPackaged?: boolean; argv?: string[] }
  const isBunCompiled = Array.isArray(proc.argv)
    && proc.argv.some(arg => typeof arg === 'string' && (arg.includes('$bunfs') || arg.includes('~BUN')))
  if (isBunCompiled || proc.pkg || proc.isPackaged) return false

  const nodeEnv = (process.env.NODE_ENV || '').toLowerCase()
  if (nodeEnv === 'development' || nodeEnv === 'dev') return true
  return false
}

/** Maximum UTF-8 byte length for inline `--html` argv before spilling to `--html-file`. */
const HTML_INLINE_ARGV_LIMIT = 32 * 1024

export class CraftApp {
  private process?: ChildProcess
  private config: AppConfig
  /** The spilled sidebar config's directory, removed when the window process ends. */
  private sidebarConfigDir?: string
  /** The spilled HTML document's directory, removed when the window process ends. */
  private htmlSpillDir?: string

  constructor(config: AppConfig = {}) {
    // Validate window dimensions
    if (config.window?.width !== undefined && (config.window.width < 100 || config.window.width > 10000)) {
      throw new Error(`Invalid window width: ${config.window.width}. Must be between 100 and 10000 pixels.`)
    }
    if (config.window?.height !== undefined && (config.window.height < 100 || config.window.height > 10000)) {
      throw new Error(`Invalid window height: ${config.window.height}. Must be between 100 and 10000 pixels.`)
    }

    // Validate that either html or url is provided, not both
    if (config.html && config.url) {
      console.warn('⚠️  Both html and url provided. URL will take precedence.')
    }

    this.config = {
      ...config,
      window: {
        title: 'Craft App',
        width: 800,
        height: 600,
        resizable: true,
        frameless: false,
        transparent: false,
        alwaysOnTop: false,
        fullscreen: false,
        hotReload: detectDevMode(),
        devTools: detectDevMode(),
        systemTray: false,
        ...config.window,
      },
    }
  }

  /**
   * Create and show a window with HTML content
   */
  async show(html?: string): Promise<void> {
    if (html) {
      this.config.html = html
    }

    // Validate that we have something to show (unless it's menubar-only mode)
    if (!this.config.window?.menubarOnly && !this.config.html && !this.config.url) {
      throw new Error(
        'No content to display. Provide either html or url:\n' +
        '  show(html, options) or loadURL(url, options)'
      )
    }

    this.removeSidebarConfig()
    this.removeHtmlSpill()
    let htmlFilePath: string | undefined
    if (!this.config.window?.menubarOnly && !this.config.url && this.config.html) {
      if (Buffer.byteLength(this.config.html, 'utf8') > HTML_INLINE_ARGV_LIMIT || this.config.html.includes('\0')) {
        const dir = createTempDir('craft-html-')
        this.htmlSpillDir = dir
        htmlFilePath = join(dir, 'index.html')
        writeFileSync(htmlFilePath, this.config.html, { encoding: 'utf-8', mode: 0o600 })
      }
    }
    const args = this.buildArgs({ htmlFilePath })
    let craftPath: string
    try {
      craftPath = await this.findCraftBinary()
    }
    catch (error) {
      this.removeSidebarConfig()
      this.removeHtmlSpill()
      throw error
    }

    // Probe the binary's reported version only in dev/debug mode so production
    // cold startup does not spawn `craft` twice.
    if (this.config.window?.devTools || process.env.CRAFT_DEBUG) {
      void probeBinaryVersion(craftPath)
    }

    // Two things beyond the plain spawn, both from #236:
    //
    // `quiet` keeps stderr rather than dropping it. The child's own message
    // is the only thing that can say why it failed, and the caller is handed
    // it below instead of being pointed at output that was discarded.
    //
    // The marker is what the CLI checks at startup. When `craft` on PATH is
    // this package's CLI rather than the native binary — which installing the
    // SDK can arrange — the child recognises itself and says so, instead of
    // rejecting `--url` as an option the user never typed.
    const quiet = this.config.quiet === true
    this.process = spawn(craftPath, args, {
      stdio: quiet ? ['ignore', 'ignore', 'pipe'] : 'inherit',
      env: { ...process.env, [CRAFT_CLI_SPAWN_MARKER]: craftPath },
    })

    let stderrTail = ''
    this.process.stderr?.on('data', (chunk: Buffer | string) => {
      stderrTail = (stderrTail + chunk.toString()).slice(-STDERR_TAIL_LIMIT)
    })

    return new Promise((resolve, reject) => {
      this.process?.on('error', (error: Error & { code?: string }) => {
        this.removeSidebarConfig()
        this.removeHtmlSpill()
        if (error.code === 'ENOENT') {
          // Single canonical message — we no longer probe a matrix of
          // "we tried these locations" since pantry is the install
          // surface of record.
          reject(new Error(craftBinaryNotFoundMessage(craftPath)))
          return
        }
        if (error.code === 'EACCES') {
          reject(new Error(
            `❌ Failed to start Craft process: ${error.message}\n\n`
            + `Permission denied on the binary at ${craftPath}.\n`
            + 'Re-run `pantry install craft` to restore correct permissions, '
            + `or chmod +x the file directly.`,
          ))
          return
        }
        reject(new Error(
          `❌ Failed to start Craft process: ${error.message}\n\n`
          + 'For troubleshooting, visit:\n'
          + '  https://github.com/home-lang/craft/issues',
        ))
      })

      // `close`, not `exit`: stderr can still hold buffered data when the
      // process ends, and the child's last words are usually the whole of
      // the diagnosis. With no pipe — the inherit path — the two fire
      // together.
      this.process?.on('close', (code) => {
        this.removeSidebarConfig()
        this.removeHtmlSpill()
        if (code === 0 || code === null) {
          resolve()
        }
        else {
          reject(new Error(craftProcessFailedMessage(code, stderrTail, quiet)))
        }
      })
    })
  }

  /**
   * Load a URL in the window
   */
  async loadURL(url: string): Promise<void> {
    this.config.url = url
    return this.show()
  }

  /**
   * Close the window
   */
  close(): void {
    if (this.process) {
      this.process.kill()
    }
  }

  /** The window process has read its sidebar config, or never will. */
  private removeSidebarConfig(): void {
    if (!this.sidebarConfigDir) return
    removeTempDir(this.sidebarConfigDir)
    this.sidebarConfigDir = undefined
  }

  /** The window process has read its spilled HTML document, or never will. */
  private removeHtmlSpill(): void {
    if (!this.htmlSpillDir) return
    removeTempDir(this.htmlSpillDir)
    this.htmlSpillDir = undefined
  }

  private buildArgs(options?: { htmlFilePath?: string }): string[] {
    const args: string[] = []
    const { window, html, url, appName, capabilities, fsRoots } = this.config

    // Before the window options: this names the *app*, not the window, and
    // the two are independent — a note-taking app is "Notes" in the menu bar
    // whatever the open document has put in the title bar.
    if (appName)
      args.push('--app-name', appName)

    // Menubar-only mode doesn't need content
    if (!window?.menubarOnly) {
      // URL takes precedence over HTML
      if (url) {
        args.push('--url', url)
      }
      else if (options?.htmlFilePath) {
        args.push('--html-file', options.htmlFilePath)
      }
      else if (html) {
        args.push('--html', html)
      }
    }

    // Window options
    if (window?.title)
      args.push('--title', window.title)
    if (window?.width)
      args.push('--width', String(window.width))
    if (window?.height)
      args.push('--height', String(window.height))
    if (window?.x !== undefined)
      args.push('--x', String(window.x))
    if (window?.y !== undefined)
      args.push('--y', String(window.y))

    // Boolean flags
    if (window?.frameless)
      args.push('--frameless')
    if (window?.transparent)
      args.push('--transparent')
    if (window?.alwaysOnTop)
      args.push('--always-on-top')
    if (window?.fullscreen)
      args.push('--fullscreen')
    if (!window?.resizable)
      args.push('--no-resize')
    if (window?.darkMode)
      args.push('--dark')
    if (window?.hotReload)
      args.push('--hot-reload')
    // Both directions. The binary defaults DevTools *off* and used to have no
    // flag that turned them on, so pushing only the negative meant the SDK's
    // `devTools: true` — which is what dev mode sets — silently did nothing.
    if (window?.devTools === false)
      args.push('--no-devtools')
    else if (window?.devTools === true)
      args.push('--dev-tools')
    if (window?.systemTray)
      args.push('--system-tray')
    if (window?.hideDockIcon)
      args.push('--hide-dock-icon')
    if (window?.menubarOnly)
      args.push('--menubar-only')
    if (window?.trayPopover)
      args.push('--tray-popover')
    if (window?.titlebarHidden)
      args.push('--titlebar-hidden')
    if (window?.headless)
      args.push('--headless')
    // Tri-state: unset means craft decides from the shape of the app, so
    // neither flag is passed. `false` has to be passed explicitly, or a tray
    // app could never be told to quit with its window.
    if (window?.keepRunning === true)
      args.push('--keep-running')
    else if (window?.keepRunning === false)
      args.push('--quit-on-close')
    // The window span wins when both are asked for, which is what the binary
    // does too — so the SDK never sends a pair the runtime would disambiguate
    // differently from the types.
    if (window?.vibrancy) {
      args.push('--vibrancy', window.vibrancy)
    }
    else if (window?.webWindowMaterial) {
      args.push('--web-window-material')
    }
    else if (window?.webSidebarMaterial) {
      args.push('--web-sidebar-material')
      if (window?.webSidebarWidth)
        args.push('--web-sidebar-width', String(window.webSidebarWidth))
      if (window?.webSidebarMaterialOpacity !== undefined)
        args.push('--web-sidebar-material-opacity', String(window.webSidebarMaterialOpacity))
    }
    if (window?.icon)
      args.push('--icon', window.icon)
    // After the geometry flags, and independent of them: those are what the
    // window opens at until there is a saved frame, which then wins.
    if (window?.frameAutosave)
      args.push('--frame-autosave', window.frameAutosave)

    if (window?.nativeSidebar) {
      args.push('--native-sidebar')
      if (window?.sidebarWidth)
        args.push('--sidebar-width', String(window.sidebarWidth))
      const sidebarConfig = window?.sidebarConfig
        ? {
            ...window.sidebarConfig,
            variant: window.sidebarConfig.variant ?? window.sidebarVariant,
            material: window.sidebarConfig.material ?? window.sidebarMaterial,
            backgroundEffect: window.sidebarConfig.backgroundEffect ?? window.sidebarBackgroundEffect,
            allowsVibrancy: window.sidebarConfig.allowsVibrancy ?? window.sidebarAllowsVibrancy,
          }
        : undefined
      if (sidebarConfig?.variant === 'desktop') {
        sidebarConfig.material = sidebarConfig.material ?? 'sidebar'
        sidebarConfig.backgroundEffect = sidebarConfig.backgroundEffect ?? 'vibrancy'
        sidebarConfig.allowsVibrancy = sidebarConfig.allowsVibrancy ?? true
      }
      if (sidebarConfig) {
        // sidebarConfig used to be JSON-stringified onto argv directly,
        // which (a) hits OS argv length limits on macOS/Linux, (b) breaks
        // on cmd.exe when the config contains newlines, and (c) leaks the
        // entire config to anyone running `ps`. Inline tiny configs that
        // are clearly safe (≤ 4 KiB, no newlines) and spill larger ones
        // into a temp file via `--sidebar-config-file <path>`.
        let json: string
        try {
          json = JSON.stringify(sidebarConfig)
        }
        catch (e) {
          throw new Error(`Failed to serialize sidebarConfig: ${(e as Error).message}`)
        }
        // macOS ARG_MAX is 1 MiB; Linux is 128 KiB+ on every modern kernel.
        // The native craft binary only implements the inline `--sidebar-config`
        // flag (it does NOT recognise `--sidebar-config-file`), so falling
        // back to a file write makes Craft drop our config and render its
        // built-in Finder placeholder instead. Bumping the inline ceiling
        // to 256 KiB lets every realistic dashboard config (~10–20 KiB)
        // round-trip; only a config with embedded newlines (which the OS
        // chokes on for argv) drops to the file path.
        const inlineLimit = 256 * 1024
        const safeForArgv = json.length <= inlineLimit && !json.includes('\n') && !json.includes('\r')
        if (safeForArgv) {
          args.push('--sidebar-config', json)
        }
        else {
          const dir = createTempDir('craft-sidebar-')
          this.sidebarConfigDir = dir
          const path = join(dir, 'sidebar-config.json')
          writeFileSync(path, json, { encoding: 'utf-8', mode: 0o600 })
          args.push('--sidebar-config-file', path)
        }
      }
    }

    const extraFsRoots: string[] = []
    if (capabilities !== undefined) {
      const enabled: string[] = []
      if (Array.isArray(capabilities)) {
        for (const cap of capabilities) {
          const trimmed = cap.trim()
          if (trimmed) enabled.push(trimmed)
        }
      }
      else {
        for (const [cap, setting] of Object.entries(capabilities)) {
          if (setting === true) {
            enabled.push(cap)
          }
          else if (Array.isArray(setting) && setting.length > 0) {
            enabled.push(cap)
            if (cap === 'fs') {
              for (const root of setting) {
                if (typeof root === 'string' && root.trim().length > 0) extraFsRoots.push(root)
              }
            }
          }
        }
      }
      args.push('--capabilities', enabled.length > 0 ? enabled.join(',') : 'none')
    }

    const allFsRoots = new Set<string>([
      ...(fsRoots ?? []).filter(root => typeof root === 'string' && root.trim().length > 0),
      ...extraFsRoots,
    ])
    for (const root of allFsRoots) {
      args.push('--fs-root', root)
    }

    if (this.config.quiet)
      args.push('--quiet')

    return args
  }

  /**
   * Resolve the `craft` binary to spawn.
   *
   * Craft ships through the pantry registry (`pantry install craft`),
   * so once pantry is set up the binary is on PATH and we just spawn
   * `'craft'`. The two escape hatches are `config.craftPath` (per-app
   * pin) and the `CRAFT_BIN` env var (test/dev override). Anything
   * else is delegated to PATH lookup; the error path on the spawn
   * itself surfaces a pantry-pointing message via
   * {@link craftBinaryNotFoundMessage}.
   */
  private async findCraftBinary(): Promise<string> {
    return resolveCraftBinary(this.config.craftPath, this.config.runtimeProfile)
  }
}

/**
 * Create a new Craft app instance
 */
export function createApp(config?: AppConfig): CraftApp {
  return new CraftApp(config)
}

/**
 * Quick helper to show a window with HTML
 */
export async function show(html: string, options?: WindowOptions): Promise<void> {
  const app = new CraftApp({ html, window: options })
  return app.show()
}

/**
 * Quick helper to load a URL
 */
export async function loadURL(url: string, options?: WindowOptions): Promise<void> {
  const app = new CraftApp({ url, window: options })
  return app.show()
}

// Export types explicitly, excluding names already exported by './api'
// Excluded duplicates: SidebarItem, SidebarSection, SidebarConfig, SidebarSelectEvent,
// TrayClickEvent, MenuItem, AppInfo, NotificationOptions, DeviceInfo,
// PermissionStatus, ShareOptions, DisplayInfo
export type {
  WindowOptions,
  CraftSidebarAPI,
  CraftNativeUIAPI,
  CraftContextMenuItem,
  CraftContextMenuResult,
  AppConfig,
  CraftTrayAPI,
  CraftWindowAPI,
  CraftAppAPI,
  CraftBridgeAPI,
  CraftBindingsAPI,
  MenubarState,
  MenubarInitOptions,
  CraftTimersAPI,
  Permission,
  HapticType,
  CraftHapticsAPI,
  CameraOptions,
  PhotoPickerOptions,
  CraftMobileAPI,
  CraftFileSystemAPI,
  CraftFsWatchEvent,
  CraftFsWatchHandle,
  CraftDatabaseAPI,
  CraftHttpAPI,
  CraftCryptoAPI,
  CraftCapabilities,
  CapabilityNamespace,
  CapabilityNamespaceStatus,
  CapabilityAction,
  CraftPreferencesAPI,
  CraftPreferencesInfo,
  CraftSettingsAPI,
  PreferenceValue,
  CraftEventType,
  CraftEventMap,
  CraftEventHandler,
  CraftEventEmitter,
  IOSConfig,
  AndroidConfig,
  MacOSConfig,
  WindowsConfig,
  LinuxConfig,
  CraftAppConfig,
  CraftConfig,
} from './types.js'
