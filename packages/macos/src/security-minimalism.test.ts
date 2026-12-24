import { describe, expect, it } from 'bun:test'
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { macosFeatureSwiftFlags } from './index'

const templates = join(import.meta.dir, '../templates')
const webView = readFileSync(join(templates, 'CraftMacWebView.swift'), 'utf8')
const renderer = readFileSync(join(templates, 'CraftMacRenderer.swift'), 'utf8')
const iosTemplates = join(templates, '../../ios/templates')
const application = readFileSync(join(templates, 'CraftMacApplication.swift'), 'utf8')
const runtime = readFileSync(join(templates, 'CraftMacRuntime.swift'), 'utf8')
const updater = readFileSync(join(templates, 'CraftMacUpdater.swift'), 'utf8')
const buildIndex = readFileSync(join(import.meta.dir, 'index.ts'), 'utf8')

describe('macOS security and minimalism', () => {
  it('omits AVKit, UserNotifications, and testDriver unless explicitly enabled', () => {
    expect(macosFeatureSwiftFlags({}, templates)).toEqual([])
    expect(macosFeatureSwiftFlags({ media: true }, templates)).toEqual(['-D', 'CRAFT_MEDIA', '-framework', 'AVKit'])
    expect(macosFeatureSwiftFlags({ audio: true }, templates)).toEqual(['-D', 'CRAFT_AUDIO', '-framework', 'AVFoundation', join(templates, 'CraftMacAudio.swift')])
    expect(macosFeatureSwiftFlags({ notifications: true }, templates)).toEqual(['-D', 'CRAFT_NOTIFICATIONS', '-framework', 'UserNotifications'])
    expect(macosFeatureSwiftFlags({ testDriver: true }, templates)).toEqual(['-D', 'CRAFT_TEST_DRIVER'])
    expect(macosFeatureSwiftFlags({ maps: true }, templates)).toEqual(['-D', 'CRAFT_MAPS', '-framework', 'MapKit', '-framework', 'CoreLocation', join(iosTemplates, 'CraftVectorTiles.swift'), join(iosTemplates, 'CraftVectorMap.swift'), join(templates, 'CraftMacMap.swift')])
    expect(macosFeatureSwiftFlags({ media: true, notifications: true, webkit: true, updater: true }, templates)).toContain('AVKit')
    expect(macosFeatureSwiftFlags({ media: true, notifications: true, webkit: true, updater: true }, templates)).toContain('UserNotifications')
  })

  it('guards AVKit, UserNotifications, and the local test driver in macOS Swift templates', () => {
    expect(renderer).toContain('#if CRAFT_MEDIA\nimport AVKit\n#endif')
    expect(renderer).not.toContain('import MapKit')
    expect(readFileSync(join(templates, 'CraftMacMap.swift'), 'utf8').startsWith('#if CRAFT_MAPS\n')).toBe(true)
    for (const file of ['CraftVectorTiles.swift', 'CraftVectorMap.swift'])
      expect(readFileSync(join(iosTemplates, file), 'utf8').replace(/^\/\/.*\n/, '').startsWith('#if CRAFT_MAPS || CRAFT_FEATURE_MAPS\n')).toBe(true)
    expect(readFileSync(join(templates, 'CraftMacAudio.swift'), 'utf8').startsWith('#if CRAFT_AUDIO\n')).toBe(true)
    expect(application).toContain('#if CRAFT_MEDIA\nimport AVKit\n#endif')
    expect(application).toContain('#if CRAFT_NOTIFICATIONS\nimport UserNotifications\n#endif')
    expect(application).toContain('#if DEBUG || CRAFT_TEST_DRIVER\n        let allowAdHoc = testDirectory != nil\n        #else\n        let allowAdHoc = false\n        #endif')
    expect(application).toContain('#if DEBUG || CRAFT_TEST_DRIVER\n        let testDirectory = argument("--test-dir")')
    expect(application).toContain('#if DEBUG || CRAFT_TEST_DRIVER\n    /// Explicit local test mode.')
  })

  it('hardens WKWebView inspection, schemes, bridges, popups, boost CSS id, downloads, and cleanup', () => {
    expect(webView).toContain('#if DEBUG\n    static let defaultInspectable = true\n    #else\n    static let defaultInspectable = false\n    #endif')
    expect(webView).toContain('static let pageSchemes: Set<String> = ["http", "https", "about"]')
    expect(webView).toContain('private static let maxOpenTabs = 64')
    expect(webView).toContain('guard CraftMacWebTabs.shared.tabs.count < Self.maxOpenTabs else { return nil }')
    expect(webView).toContain('isAllowedBridgeMessage(name: message.name, host: message.frameInfo.securityOrigin.host, isMainFrame: message.frameInfo.isMainFrame)')
    expect(webView).toContain('JSONSerialization.data(withJSONObject: [entry["id"] as? String ?? "boost", css])')
    expect(webView).toContain('static func sanitizeFilename(_ raw: String) -> String')
    expect(webView).toContain('for id in ids { close(id) }')
    expect(webView).toContain('canOpenExternally(url: url, isMainFrame: isMainFrame, isUserGesture: isUserGesture)')
    expect(webView).toContain('if scheme == "javascript" || scheme == "file" { decisionHandler(.cancel); return }')
  })

  it('hardens networking cookies, redirects, keychain locking, session events, image cache, uploads, and build flags', () => {
    // Same-origin cookies, redirect stripping, lowercase scheme checks, incremental 32 MB fetch cap
    expect(runtime).toContain('if credentials == "omit" || (!isSameOrigin(url) && credentials != "include")')
    expect(runtime).toContain('willPerformHTTPRedirection')
    expect(runtime).toContain('redirected.setValue(nil, forHTTPHeaderField: "Authorization")')
    expect(runtime).toContain('redirected.setValue(nil, forHTTPHeaderField: "Cookie")')
    expect(runtime).toContain('static let maxFetchBytes = 32 * 1024 * 1024')
    expect(runtime).toContain('if fetch.data.count + data.count > Self.maxFetchBytes')
    expect(runtime).toContain('private static let lock = NSLock()')
    expect(runtime).toContain('let previous = key == sessionTokenKey ? CraftMacKeychain.get(key) : nil')
    expect(runtime).toContain('sessionChanged(sessionTokenKey, token: nil, previous: previous)')

    // Preview panel close cleanup, same-origin preview cookies, uploadTask(with:fromFile:), shared CIContext
    expect(application).toContain('NSWindow.willCloseNotification')
    expect(application).toContain('network.isSameOrigin(url)')
    expect(application).toContain('uploadTask(with: request, fromFile: fileURL)')
    expect(application).toContain('private static let qrContext = CIContext(options: nil)')

    // ImageIO off-thread decode + bounded NSCache
    expect(renderer).toContain('enum CraftMacImageCache')
    expect(renderer).toContain('NSCache<NSString, NSImage>()')
    expect(renderer).toContain('CGImageSourceCreateWithData')

    // Size-optimized build flags without -force_load / -export_dynamic defeating -dead_strip
    expect(buildIndex).toContain("'-Osize', '-whole-module-optimization', '-lto=llvm-thin'")
    expect(buildIndex).toContain("'-Xlinker', '-dead_strip'")
    expect(buildIndex).toContain("'-Oz'")
    expect(buildIndex).toContain("'ReleaseSmall', '-fstrip'")
    expect(buildIndex).toContain("'strip', '-x'")
    expect(buildIndex).not.toContain("'-force_load'")
    expect(buildIndex).not.toContain("'-export_dynamic'")
  })

  it('enforces Pass 3 packaged CLI/env gating, WebView crash rate budget & cleanup, cached updater formatter, and ThinLTO', () => {
    // Packaged release gating for --native-bundle, --api-url, --no-session, and CRAFT_JS_PROFILE
    expect(application).toContain('let isPackagedApp = packagedURL != nil')
    expect(application).toContain('#if DEBUG || CRAFT_TEST_DRIVER\n        let allowCliOverrides = true\n        #else\n        let allowCliOverrides = !isPackagedApp\n        #endif')
    expect(application).toContain('argument("--api-url", key: "apiUrl", allowFlag: allowCliOverrides)')
    expect(application).toContain('argument("--native-bundle", fallback: bundledScreens, allowFlag: allowCliOverrides)')
    expect(application).toContain('let noSessionFlag = allowCliOverrides && CommandLine.arguments.contains("--no-session")')
    expect(runtime).toContain('#if !(DEBUG || CRAFT_TEST_DRIVER)\n        if Bundle.main.url(forResource: "craft-app", withExtension: "json") != nil { return }\n        #endif')

    // WebView crash-reload rate budget, close() script cleanup, and hostList U+2028/U+2029 escaping
    expect(webView).toContain('private static let maxCrashReloadsPerWindow = 3')
    expect(webView).toContain('private static let crashReloadWindowSeconds: CFAbsoluteTime = 60')
    expect(webView).toContain('if crashTimestamps.count < Self.maxCrashReloadsPerWindow')
    expect(webView).toContain('view.configuration.userContentController.removeAllScriptMessageHandlers()')
    expect(webView).toContain('view.configuration.userContentController.removeAllUserScripts()')
    expect(webView).toContain('let hostList = String(data: hostsJSON, encoding: .utf8)?\n                      .replacingOccurrences(of: "\\u{2028}", with: "\\\\u2028")\n                      .replacingOccurrences(of: "\\u{2029}", with: "\\\\u2029")')

    // Cached static ISO8601DateFormatter in CraftMacUpdater
    expect(updater).toContain('private static let timestampLock = NSLock()')
    expect(updater).toContain('private static let timestampFormatter: ISO8601DateFormatter')
    // CraftMacUpdater redirect tracking cleanup, finite timer interval, staged archive cleanup, and termination stop()
    expect(updater).toContain('self?.redirectCounts.removeValue(forKey: taskId.value)')
    expect(updater).toContain('checkEveryHours = rawHours.isFinite && rawHours >= 0 ? rawHours : 24')
    expect(updater).toContain('guard interval.isFinite, interval > 0, timer == nil else { return }')
    expect(updater).toContain('current.failure = "Update download failed: insecure redirect blocked"')
    expect(updater).toContain('if let staged = current.staged { try? FileManager.default.removeItem(at: staged) }')
    expect(updater).toContain('func stop() {')
    expect(application).toContain('#if CRAFT_UPDATER\n        updater?.stop()\n        #endif')

    // CraftMacMap marker photo streaming cap + bounded redirects, overlay style cleanup on destroy/deinit, cached location permission probe
    const mapSwift = readFileSync(join(templates, 'CraftMacMap.swift'), 'utf8')
    expect(mapSwift).toContain('static let delegate = CraftMacTileOverlayDelegate()')
    expect(mapSwift).toContain('CraftMacMarkerPhotoRedirects.delegate.register(task: task, maxBytes: CraftMacMarkerPhotoRedirects.maxPhotoBytes)')
    expect(mapSwift).toContain('overlayColors.removeAll(); overlayWidths.removeAll()')
    expect(mapSwift).toContain('polygonFills.removeAll(); polygonStrokes.removeAll(); polygonWidths.removeAll()')
    expect(mapSwift).toContain('(tileOverlay as? CraftMacCachedTileOverlay)?.onFailure = nil')
    expect(mapSwift).toContain('private static let permissionProbe = CLLocationManager()')
  })

  it.skipIf(process.platform !== 'darwin')('compiles and links Swift cleanly with -Osize -whole-module-optimization -lto=llvm-thin', () => {
    const dir = mkdtempSync(join(tmpdir(), 'craft-macos-thinlto-'))
    try {
      const src = join(dir, 'main.swift')
      const out = join(dir, 'probe')
      writeFileSync(src, '@main struct Probe { static func main() { print("ok") } }\n')
      const compiled = Bun.spawnSync(
        ['swiftc', '-Osize', '-whole-module-optimization', '-lto=llvm-thin', '-swift-version', '5', '-parse-as-library', src, '-Xlinker', '-dead_strip', '-o', out],
        { stdout: 'pipe', stderr: 'pipe', timeout: 60_000 },
      )
      expect(compiled.exitCode, compiled.stderr.toString()).toBe(0)
      const ran = Bun.spawnSync([out], { stdout: 'pipe', stderr: 'pipe', timeout: 10_000 })
      expect(ran.exitCode).toBe(0)
      expect(ran.stdout.toString().trim()).toBe('ok')
    }
    finally {
      rmSync(dir, { recursive: true, force: true })
    }
  }, 90_000)
})
