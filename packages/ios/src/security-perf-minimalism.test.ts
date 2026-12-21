import { afterEach, describe, expect, it } from 'bun:test'
import { existsSync, mkdtempSync, readdirSync, readFileSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { init, isLocalDevServerURL, renderAppTransportSecurity, restoreShell } from './index'
import { iosFeatures, renderPermissionSource } from './runtime-profile'

const tempDirs: string[] = []
function makeTempDir(prefix: string): string {
  const dir = mkdtempSync(join(tmpdir(), prefix))
  tempDirs.push(dir)
  return dir
}

afterEach(() => {
  while (tempDirs.length > 0) {
    const dir = tempDirs.pop()!
    rmSync(dir, { recursive: true, force: true })
  }
})

describe('iOS security hardening', () => {
  it('validates callbackId and encodes callback strings safely with jsStringLiteral', async () => {
    const output = makeTempDir('craft-ios-sec-callback-')
    await init({ runtimeDir: null, name: 'SecApp', bundleId: 'dev.craft.secapp', output })
    const swift = readFileSync(join(output, 'Sources', 'SecAppApp.swift'), 'utf8')

    expect(swift).toContain('static func isValidCallbackId(_ id: String) -> Bool')
    expect(swift).toContain('static func jsStringLiteral(_ value: String) -> String')
    expect(swift).toContain('Blocked Craft bridge message with invalid callbackId')
    expect(swift).toContain('window.craft._resolveCallback(\\(Self.jsStringLiteral(id)), \\(resultStr));')
    expect(swift).toContain('window.craft._rejectCallback(\\(Self.jsStringLiteral(id)), \\(Self.jsStringLiteral(error)), \\(Self.jsStringLiteral(code)));')
    expect(swift).toContain('window.craft._rejectCallbackWithStack(\\(Self.jsStringLiteral(id)), \\(Self.jsStringLiteral(error)), \\(Self.jsStringLiteral(code)), \\(Self.jsStringLiteral(stackTrace)));')
    expect(swift).toContain('case 0x2028: out += "\\\\u2028"')
    expect(swift).toContain('case 0x2029: out += "\\\\u2029"')
    expect(swift).not.toContain("window.craft._resolveCallback('\\(id)'")
    expect(swift).not.toContain("window.craft._rejectCallback('\\(id)'")
    expect(swift).not.toContain("window.craft._rejectCallbackWithStack('\\(id)'")
  })

  it('prevents path traversal and arbitrary URL schemes in downloadFile and saveFile', async () => {
    const output = makeTempDir('craft-ios-sec-files-')
    await init({ runtimeDir: null, name: 'FilesApp', bundleId: 'dev.craft.filesapp', output })
    const swift = readFileSync(join(output, 'Sources', 'FilesAppApp.swift'), 'utf8')

    expect(swift).toContain('private func isAllowedDownloadURL(_ url: URL) -> Bool')
    expect(swift).toContain('static func safeDocumentFileURL(filename: String, in documentsPath: URL) -> URL?')
    expect(swift).toContain('destinationURL.standardizedFileURL.path.hasPrefix(base.path + "/")')
    expect(swift).toContain('rejectCallback(callbackId, error: "Unsupported download URL scheme", code: "INVALID_URL")')
    expect(swift).toContain('rejectCallback(callbackId, error: "Invalid filename", code: "INVALID_FILENAME")')
  })

  it('hardens external URL launching and removes blanket file:// trust', async () => {
    const output = makeTempDir('craft-ios-sec-urls-')
    await init({ runtimeDir: null, name: 'UrlsApp', bundleId: 'dev.craft.urlsapp', output })
    const swift = readFileSync(join(output, 'Sources', 'UrlsAppApp.swift'), 'utf8')

    expect(swift).toContain('private func isAllowedExternalURL(_ url: URL) -> Bool')
    expect(swift).toContain('navigationAction.sourceFrame.isMainFrame && navigationAction.targetFrame?.isMainFrame == true && isAllowedExternalURL(url)')
    expect(swift).toContain('if ["file", "data", "javascript", "blob", "about"].contains(scheme) { return false }')
    const originFn = swift.slice(swift.indexOf('private func isTrustedOrigin('), swift.indexOf('private func noteCallbackId('))
    expect(originFn).not.toContain('if scheme == "file" { return true }')
    expect(originFn).toContain('if scheme == "craft" && host == "app" { return true }')
    const urlFn = swift.slice(swift.indexOf('fileprivate func isTrustedURL('), swift.indexOf('func trusts('))
    expect(urlFn).toContain('Bundle.main.bundlePath')
    expect(urlFn).toContain('url.standardizedFileURL.path.hasPrefix(bundlePrefix)')
  })

  it('omits ATS local networking and localhost HTTP exceptions in production configs', async () => {
    expect(isLocalDevServerURL(undefined)).toBe(false)
    expect(isLocalDevServerURL('https://app.example.com')).toBe(false)
    expect(isLocalDevServerURL('http://localhost:3000')).toBe(true)
    expect(isLocalDevServerURL('http://127.0.0.1:8080')).toBe(true)
    expect(isLocalDevServerURL('http://dev.local:3000')).toBe(true)

    const prodAts = renderAppTransportSecurity({ devServerURL: 'https://app.example.com' })
    expect(prodAts).toContain('<key>NSAllowsArbitraryLoads</key>')
    expect(prodAts).not.toContain('NSAllowsLocalNetworking')
    expect(prodAts).not.toContain('NSExceptionDomains')
    expect(prodAts).not.toContain('NSExceptionAllowsInsecureHTTPLoads')

    const localNetAts = renderAppTransportSecurity({ enableLocalNetwork: true })
    expect(localNetAts).toContain('<key>NSAllowsLocalNetworking</key>')
    expect(localNetAts).toContain('<key>localhost</key>')

    const devAts = renderAppTransportSecurity({ devServerURL: 'http://localhost:3000' })
    expect(devAts).toContain('<key>NSAllowsLocalNetworking</key>')
    expect(devAts).toContain('<key>localhost</key>')

    const prodDir = makeTempDir('craft-ios-ats-prod-')
    await init({ runtimeDir: null, name: 'ProdApp', bundleId: 'dev.craft.prodapp', output: prodDir, config: { devServerURL: 'https://prod.example.com' } })
    const prodPlist = readFileSync(join(prodDir, 'Info.plist'), 'utf8')
    expect(prodPlist).not.toContain('NSAllowsLocalNetworking')
    expect(prodPlist).not.toContain('NSExceptionAllowsInsecureHTTPLoads')
  })
})

describe('iOS performance optimizations', () => {
  it('throttles and coalesces scrollViewDidScroll and defaults native scripts to background thread', async () => {
    const output = makeTempDir('craft-ios-perf-')
    await init({ runtimeDir: null, name: 'PerfApp', bundleId: 'dev.craft.perfapp', output, config: { renderer: 'native' } })
    const screen = readFileSync(join(output, 'Sources', 'CraftNativeScreen.swift'), 'utf8')
    const hybrid = readFileSync(join(output, 'Sources', 'CraftHybrid.swift'), 'utf8')

    expect(screen).toContain('private static let defaultScrollEventThrottleSeconds: CFTimeInterval = 1.0 / 60.0')
    expect(screen).toContain('props["scrollEventThrottle"]')
    expect(screen).toContain('private func flushPendingScrollEvent(_ scrollView: UIScrollView)')
    expect(screen).toContain('static var isBackground = true')
    expect(hybrid).toContain('CraftNativeScriptThread.isBackground = config.nativeScriptThread != "main"')
  })
})

describe('iOS minimalism', () => {
  it('strips unused Apple framework imports from generated Swift sources', async () => {
    const output = makeTempDir('craft-ios-min-imports-')
    await init({ runtimeDir: null, name: 'LeanApp', bundleId: 'dev.craft.leanapp', output })
    const appSwift = readFileSync(join(output, 'Sources', 'LeanAppApp.swift'), 'utf8')
    const actionsSwift = readFileSync(join(output, 'Sources', 'CraftNativeActions.swift'), 'utf8')

    for (const fw of [
      'ARKit',
      'RealityKit',
      'SceneKit',
      'HealthKit',
      'CoreNFC',
      'CoreBluetooth',
      'Contacts',
      'ContactsUI',
      'EventKit',
      'CoreLocation',
      'CoreMotion',
      'Photos',
      'LocalAuthentication',
      'StoreKit',
      'VisionKit',
      'Vision',
      'PDFKit',
      'SQLite3',
      'WatchConnectivity',
      'ActivityKit',
      'WidgetKit',
      'Intents',
      'BackgroundTasks',
      'AuthenticationServices',
    ]) {
      expect(appSwift).not.toContain(`import ${fw}`)
    }
    expect(actionsSwift).not.toContain('import PassKit')
    expect(actionsSwift).not.toContain('import SQLite3')
    expect(actionsSwift).not.toContain('import AuthenticationServices')

    expect(iosFeatures({ enableAR: true, enableLocalDatabase: true })).toContain('ar')
    expect(iosFeatures({ enableAR: true, enableLocalDatabase: true })).toContain('database')
    expect(() => renderPermissionSource('#if CRAFT_FEATURE_NO_SUCH_FLAG\n#endif', {})).toThrow('Unknown Swift feature gate')
  })

  it('omits unused optional Swift files in pure web apps and restores them cleanly when toggled', async () => {
    const webDir = makeTempDir('craft-ios-min-web-')
    await init({ runtimeDir: null, name: 'WebOnly', bundleId: 'dev.craft.webonly', output: webDir })
    expect(existsSync(join(webDir, 'Sources', 'CraftNativeScreen.swift'))).toBe(false)
    expect(existsSync(join(webDir, 'Sources', 'CraftNativeFlatList.swift'))).toBe(false)
    expect(existsSync(join(webDir, 'Sources', 'CraftNativeMutation.swift'))).toBe(false)
    expect(existsSync(join(webDir, 'Sources', 'CraftHealth.swift'))).toBe(false)
    expect(existsSync(join(webDir, 'Sources', 'CraftHeartRate.swift'))).toBe(false)
    expect(existsSync(join(webDir, 'Sources', 'CraftBluetooth.swift'))).toBe(false)
    expect(existsSync(join(webDir, 'Sources', 'CraftLiveActivities.swift'))).toBe(false)
    expect(existsSync(join(webDir, 'Sources', 'CraftCrashReporter.swift'))).toBe(false)

    // Native app includes native screen files and omits unused optional framework imports.
    const nativeDir = makeTempDir('craft-ios-min-native-')
    await init({ runtimeDir: null, name: 'NativeOnly', bundleId: 'dev.craft.nativeonly', output: nativeDir, config: { renderer: 'native' } })
    expect(existsSync(join(nativeDir, 'Sources', 'CraftNativeScreen.swift'))).toBe(true)
    const nativeScreen = readFileSync(join(nativeDir, 'Sources', 'CraftNativeScreen.swift'), 'utf8')
    expect(nativeScreen).not.toContain('import AVFoundation')
    expect(nativeScreen).not.toContain('import AVKit')
    expect(nativeScreen).not.toContain('import MapKit')
    expect(nativeScreen).not.toContain('import Metal')
    restoreShell(nativeDir)
    expect(existsSync(join(nativeDir, 'Sources', 'CraftNativeScreen.swift'))).toBe(true)
  })

  it('hardens Keychain scoping, shared items gating, SQLite limits/authorizer, Coordinator teardown, and release build flags', async () => {
    const output = makeTempDir('craft-ios-pass2-sec-')
    await init({ runtimeDir: null, name: 'HardenedApp', bundleId: 'dev.craft.hardened', output, config: { enableLocalDatabase: true, enableSecureStorage: true } })
    const swift = readFileSync(join(output, 'Sources', 'HardenedAppApp.swift'), 'utf8')
    const projectYml = readFileSync(join(output, 'project.yml'), 'utf8')

    // Main-frame enforcement & shared-item gating
    expect(swift).toContain('guard message.frameInfo.isMainFrame else {')
    expect(swift).toContain('case "setSharedItem":\n                if config.enableSecureStorage {')
    expect(swift).toContain('case "getSharedItem":\n                if config.enableSecureStorage {')
    expect(swift).toContain('case "removeSharedItem":\n                if config.enableSecureStorage {')

    // Split Keychain services + scoped secureClear
    expect(swift).toContain('kSecAttrService as String: Self.secureStorageService')
    expect(swift).toContain('kSecAttrService as String: Self.sharedKeychainService')

    // SQLite hardening
    expect(swift).toContain('sqlite3_busy_timeout(handle, 5000)')
    expect(swift).toContain('sqlite3_limit(handle, SQLITE_LIMIT_ATTACHED, 0)')
    expect(swift).toContain('sqlite3_limit(handle, SQLITE_LIMIT_LENGTH, 16 * 1024 * 1024)')
    expect(swift).toContain('sqlite3_limit(handle, SQLITE_LIMIT_EXPR_DEPTH, 128)')
    expect(swift).toContain('sqlite3_set_authorizer(handle,')
    expect(swift).toContain('SQLITE_ATTACH || actionCode == SQLITE_DETACH')
    expect(swift).toContain('private static let maxQueryRows = 10_000')
    expect(swift).toContain('private static let maxQueryBytes = 16 * 1024 * 1024')

    // Coordinator teardown & dismantle cleanup
    expect(swift).toContain('coordinator.teardown()')
    expect(swift).toContain('controller.removeScriptMessageHandler(forName: "craft")')

    // Release build settings
    expect(projectYml).toContain('SWIFT_OPTIMIZATION_LEVEL: "-Osize"')
    expect(projectYml).toContain('LLVM_LTO: YES_THIN')
    expect(projectYml).toContain('DEAD_CODE_STRIPPING: YES')
    expect(projectYml).toContain('STRIP_INSTALLED_PRODUCT: YES')
    expect(projectYml).toContain('DEPLOYMENT_POSTPROCESSING: YES')
  })

  it('enforces Pass 3 SQLite, Keychain, Share, Fetch/Download/Wallet/BarImage, Formatter, and File Pruning hardening', async () => {
    const output = makeTempDir('craft-ios-pass3-full-')
    await init({
      runtimeDir: null,
      name: 'Pass3App',
      bundleId: 'dev.craft.pass3',
      output,
      config: {
        renderer: 'native',
        enableLocalDatabase: true,
        enableSecureStorage: true,
        enableWallet: true,
        enableBiometric: true,
        crashReporting: { key: 'bughq_test' },
      },
    })
    const appSwift = readFileSync(join(output, 'Sources', 'Pass3AppApp.swift'), 'utf8')
    const actions = readFileSync(join(output, 'Sources', 'CraftNativeActions.swift'), 'utf8')
    const hybrid = readFileSync(join(output, 'Sources', 'CraftHybrid.swift'), 'utf8')
    const services = readFileSync(join(output, 'Sources', 'CraftNativeServices.swift'), 'utf8')
    const screen = readFileSync(join(output, 'Sources', 'CraftNativeScreen.swift'), 'utf8')
    const crash = readFileSync(join(output, 'Sources', 'CraftCrashReporter.swift'), 'utf8')
    const files = readFileSync(join(output, 'Sources', 'CraftNativeFiles.swift'), 'utf8')

    // SQLite hardening & iCloud backup exclusion on both craft-native.sqlite and craft.db
    expect(actions).toContain('SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX')
    expect(actions).toContain('PRAGMA journal_mode=WAL;')
    expect(actions).toContain('sqlite3_busy_timeout(handle, 5_000)')
    expect(actions).toContain('PRAGMA trusted_schema=OFF; PRAGMA cell_size_check=ON;')
    expect(actions).toContain('sqlite3_limit(handle, SQLITE_LIMIT_ATTACHED, 0)')
    expect(actions).toContain('sqlite3_limit(handle, SQLITE_LIMIT_LENGTH, 16 * 1024 * 1024)')
    expect(actions).toContain('sqlite3_limit(handle, SQLITE_LIMIT_EXPR_DEPTH, 128)')
    expect(actions).toContain('SQLITE_ATTACH || actionCode == SQLITE_DETACH')
    expect(actions).toContain('let maxQueryRows = 10_000')
    expect(actions).toContain('let maxQueryBytes = 16 * 1024 * 1024')
    expect(actions).toContain('resourceValues.isExcludedFromBackup = true')
    expect(actions).toContain('FileProtectionType.completeUntilFirstUserAuthentication')
    expect(appSwift).toContain('resourceValues.isExcludedFromBackup = true')
    expect(appSwift).toContain('FileProtectionType.completeUntilFirstUserAuthentication')

    // Keychain scoping & CraftKeychain cache clearing on background/lock
    expect(hybrid).toContain('static var webService: String { "\\(Bundle.main.bundleIdentifier ?? "craft").secure" }')
    expect(hybrid).toContain('static var nativeService: String { "\\(Bundle.main.bundleIdentifier ?? "craft").native.secure" }')
    expect(hybrid).not.toContain('SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: key] as CFDictionary)')
    expect(actions).toContain('"\\(Bundle.main.bundleIdentifier ?? "dev.craft.native").native.secure"')
    expect(actions).toContain('legacySecureStorageService = "dev.craft.native.secure"')
    expect(actions).toContain('"\\(Bundle.main.bundleIdentifier ?? "dev.craft.native").biometric"')
    expect(actions).toContain('legacyService = "dev.craft.native.biometric"')
    // The cache refreshes on the return to the foreground, and keeps the token
    // through background and lock: the Keychain refuses reads while locked, so
    // dropping it then signs a locked-phone workout out until unlock.
    const keychainLifecycle = actions.slice(actions.indexOf('private static func observeLifecycle()'), actions.indexOf('enum CraftSession'))
    expect(keychainLifecycle).toContain('UIApplication.willEnterForegroundNotification')
    expect(keychainLifecycle).not.toContain('UIApplication.didEnterBackgroundNotification')
    expect(keychainLifecycle).not.toContain('UIApplication.protectedDataWillBecomeUnavailableNotification')

    // CraftNativeShare hardening
    expect(services).toContain('private static func allowedShareFile(_ raw: String) -> URL?')
    expect(services).toContain('CraftNativeFiles.owned(path)')
    expect(services).toContain('/library/preferences/')
    expect(services).toContain('private static let maxImageBytes = 16 * 1024 * 1024')
    expect(services).toContain('DispatchQueue.global(qos: .userInitiated).async')

    // Fetch delegate incremental cap, redirect stripping, CRLF validation, download cancel fix, Wallet & barImage bounds
    expect(actions).toContain('private final class CraftNativeFetchDelegate: NSObject, URLSessionDataDelegate')
    expect(actions).toContain('willPerformHTTPRedirection')
    expect(actions).toContain('if lower == "authorization" || lower == "cookie" || lower == "proxy-authorization"')
    expect(actions).toContain('if state.buffer.count + data.count > state.maxBytes')
    expect(actions).toContain('private static func validateHTTPHeader(name: String, value: String) -> String?')
    expect(actions).toContain('fetchDelegate.unregisterDownload(task: task)')
    expect(actions).toContain('complete(requestToken, failure("CANCELLED", "Download cancelled"), completion)')
    expect(actions).toContain('private static let walletPassMaxBytes = 10 * 1024 * 1024')
    expect(screen).toContain('cache.countLimit = 64')
    expect(screen).toContain('cache.totalCostLimit = 16 * 1024 * 1024')
    expect(screen).toContain('private static let barImageMaxBytes = 4 * 1024 * 1024')
    expect(screen).toContain('guard let scheme = url.scheme?.lowercased(), (scheme == "https" || scheme == "http")')

    // Cached formatters
    expect(screen).toContain('private static var cachedLocalDateFormatters: [String: DateFormatter] = [:]')
    expect(crash).toContain('private static let isoFormatterLock = NSLock()')
    expect(files).toContain('private static let photoDateFormatterLock = NSLock()')

    // Pruned optional Swift files in minimal web app
    const minWeb = makeTempDir('craft-ios-pass3-minweb-')
    await init({ runtimeDir: null, name: 'MinWeb', bundleId: 'dev.craft.minweb', output: minWeb })
    expect(existsSync(join(minWeb, 'Sources', 'CraftMusic.swift'))).toBe(false)
    expect(existsSync(join(minWeb, 'Sources', 'CraftScheduledWorkouts.swift'))).toBe(false)
    expect(existsSync(join(minWeb, 'Sources', 'CraftRecordingArchive.swift'))).toBe(false)
    expect(existsSync(join(minWeb, 'Sources', 'CraftFramePacingLog.swift'))).toBe(false)
  })

  it.skipIf(process.platform !== 'darwin')('typechecks pruned minimal web, minimal native, live-activities-only, and full Pass 3 iOS builds with swiftc', async () => {
    const sdkProbe = Bun.spawnSync(['xcrun', '--sdk', 'iphonesimulator', '--show-sdk-path'], { stdout: 'pipe', stderr: 'pipe', timeout: 30_000 })
    if (sdkProbe.exitCode !== 0) return
    const sdk = sdkProbe.stdout.toString().trim()

    for (const [label, config] of [
      ['min-web', {}],
      ['min-native', { renderer: 'native' as const }],
      ['live-activities-no-health', { enableLiveActivities: true }],
      ['full-pass3', {
        renderer: 'native' as const,
        enableLocalDatabase: true,
        enableSecureStorage: true,
        enableWallet: true,
        enableBiometric: true,
        enableGeolocation: true,
        enableAppleMusic: true,
        enableScheduledWorkouts: true,
        crashReporting: { key: 'bughq_test' },
      }],
    ] as const) {
      const dir = makeTempDir(`craft-ios-typecheck-${label}-`)
      await init({ runtimeDir: null, name: 'CheckApp', bundleId: 'com.craft.check', output: dir, config })
      const sources = readdirSync(join(dir, 'Sources'))
        .filter(file => file.endsWith('.swift'))
        .map(file => join(dir, 'Sources', file))
      if ('enableLiveActivities' in config && config.enableLiveActivities) {
        sources.push(join(dir, 'Shared', 'CraftActivityAttributes.swift'))
      }
      const extraDefines: string[] = []
      if ('enableAppleMusic' in config && config.enableAppleMusic) extraDefines.push('-D', 'CRAFT_APPLE_MUSIC')
      if ('enableScheduledWorkouts' in config && config.enableScheduledWorkouts) extraDefines.push('-D', 'CRAFT_SCHEDULED_WORKOUTS')
      const check = Bun.spawnSync(
        ['xcrun', '--sdk', 'iphonesimulator', 'swiftc', '-typecheck', '-suppress-warnings', '-sdk', sdk, '-target', 'arm64-apple-ios17.0-simulator', '-parse-as-library', ...extraDefines, ...sources],
        { stdout: 'pipe', stderr: 'pipe', timeout: 120_000 },
      )
      expect(check.exitCode, `${label} failed swiftc -typecheck:\n${check.stderr.toString()}`).toBe(0)
    }
  }, 240_000)

  it.skipIf(process.platform !== 'darwin')('links native and hybrid iOS 16.0 builds without loading /usr/lib/swift/libswiftWebKit.dylib (#674)', async () => {
    const sdkProbe = Bun.spawnSync(['xcrun', '--sdk', 'iphonesimulator', '--show-sdk-path'], { stdout: 'pipe', stderr: 'pipe', timeout: 30_000 })
    if (sdkProbe.exitCode !== 0) return
    const sdk = sdkProbe.stdout.toString().trim()

    for (const [label, config] of [
      ['native-ios16', { renderer: 'native' as const, iosVersion: '16.0' }],
      ['hybrid-ios16', { renderer: 'web' as const, iosVersion: '16.0', nativeScreens: { '/home': 'home' } }],
    ] as const) {
      const dir = makeTempDir(`craft-ios-link-${label}-`)
      await init({ runtimeDir: null, name: 'LinkCheck', bundleId: 'com.craft.linkcheck', output: dir, config })
      const sources = readdirSync(join(dir, 'Sources'))
        .filter(file => file.endsWith('.swift'))
        .map(file => join(dir, 'Sources', file))
      const binary = join(dir, `lib${label}.dylib`)
      const link = Bun.spawnSync(
        ['xcrun', '--sdk', 'iphonesimulator', 'swiftc', '-emit-library', '-suppress-warnings', '-sdk', sdk, '-target', 'arm64-apple-ios16.0-simulator', '-parse-as-library', ...sources, '-o', binary],
        { stdout: 'pipe', stderr: 'pipe', timeout: 180_000 },
      )
      expect(link.exitCode, `${label} failed swiftc -emit-library:\n${link.stderr.toString()}`).toBe(0)

      const otool = Bun.spawnSync(['otool', '-l', binary], { stdout: 'pipe', stderr: 'pipe', timeout: 30_000 })
      expect(otool.exitCode).toBe(0)
      expect(otool.stdout.toString()).not.toContain('libswiftWebKit.dylib')

      const nm = Bun.spawnSync(['nm', '-u', binary], { stdout: 'pipe', stderr: 'pipe', timeout: 30_000 })
      expect(nm.exitCode).toBe(0)
      expect(nm.stdout.toString()).not.toMatch(/6WebKitE|swiftWebKit/)
    }
  }, 240_000)
})
