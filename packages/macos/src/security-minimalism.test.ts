import { describe, expect, it } from 'bun:test'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { macosFeatureSwiftFlags } from './index'

const templates = join(import.meta.dir, '../templates')
const webView = readFileSync(join(templates, 'CraftMacWebView.swift'), 'utf8')
const renderer = readFileSync(join(templates, 'CraftMacRenderer.swift'), 'utf8')
const application = readFileSync(join(templates, 'CraftMacApplication.swift'), 'utf8')
const runtime = readFileSync(join(templates, 'CraftMacRuntime.swift'), 'utf8')
const buildIndex = readFileSync(join(import.meta.dir, 'index.ts'), 'utf8')

describe('macOS security and minimalism', () => {
  it('omits AVKit, UserNotifications, and testDriver unless explicitly enabled', () => {
    expect(macosFeatureSwiftFlags({}, templates)).toEqual([])
    expect(macosFeatureSwiftFlags({ media: true }, templates)).toEqual(['-D', 'CRAFT_MEDIA', '-framework', 'AVKit'])
    expect(macosFeatureSwiftFlags({ notifications: true }, templates)).toEqual(['-D', 'CRAFT_NOTIFICATIONS', '-framework', 'UserNotifications'])
    expect(macosFeatureSwiftFlags({ testDriver: true }, templates)).toEqual(['-D', 'CRAFT_TEST_DRIVER'])
    expect(macosFeatureSwiftFlags({ media: true, notifications: true, webkit: true, updater: true }, templates)).toContain('AVKit')
    expect(macosFeatureSwiftFlags({ media: true, notifications: true, webkit: true, updater: true }, templates)).toContain('UserNotifications')
  })

  it('guards AVKit, UserNotifications, and the local test driver in macOS Swift templates', () => {
    expect(renderer).toContain('#if CRAFT_MEDIA\nimport AVKit\n#endif')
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
    expect(runtime).toContain('let previous = key == "auth.token" ? CraftMacKeychain.get(key) : nil')
    expect(runtime).toContain('sessionChanged("auth.token", token: nil, previous: previous)')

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
    expect(buildIndex).toContain("'-Osize', '-whole-module-optimization'")
    expect(buildIndex).toContain("'-Xlinker', '-dead_strip'")
    expect(buildIndex).toContain("'-Oz'")
    expect(buildIndex).toContain("'ReleaseSmall', '-fstrip'")
    expect(buildIndex).toContain("'strip', '-x'")
    expect(buildIndex).not.toContain("'-force_load'")
    expect(buildIndex).not.toContain("'-export_dynamic'")
  })
})
