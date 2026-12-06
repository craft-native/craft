import { describe, expect, it } from 'bun:test'
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'

const templates = join(import.meta.dir, '../templates')
const runtime = readFileSync(join(templates, 'CraftMacRuntime.swift'), 'utf8')
const application = readFileSync(join(templates, 'CraftMacApplication.swift'), 'utf8')

describe('macOS CraftMacRuntime Keychain, sessionTokenKey, and Snapshots', () => {
  it('uses atomic SecItemUpdate with errSecItemNotFound fallback and LAContext instead of process-global SecKeychainSetUserInteractionAllowed', () => {
    expect(runtime).toContain('import LocalAuthentication')
    expect(runtime).toContain('SecItemUpdate(query as CFDictionary, attributes as CFDictionary)')
    expect(runtime).toContain('if updateStatus == errSecItemNotFound')
    expect(runtime).toContain('let context = LAContext()')
    expect(runtime).toContain('context.interactionNotAllowed = true')
    expect(runtime).toContain('kSecUseAuthenticationContext as String')
    expect(runtime).not.toContain('SecKeychainSetUserInteractionAllowed(')
  })

  it('reads sessionTokenKey from craft-app.json with auth.token default and exposes Snapshots capability and store', () => {
    expect(application).toContain('var sessionTokenKey = "auth.token"')
    expect(application).toContain('packaged["sessionTokenKey"] as? String')
    expect(runtime).toContain('"sessionTokenKey": sessionTokenKey')
    expect(runtime).toContain('guard key == sessionTokenKey, token != previous else { return }')
    expect(runtime).toContain('"snapshots"')
    expect(runtime).toContain('enum CraftMacSnapshots')
    expect(runtime).toContain('case "Storage", "SecureStorage", "Snapshots": store(id, module, method, args)')
    expect(runtime).toContain('case "Snapshots":')
    expect(runtime).toContain('craft.snapshots = {')
    expect(application).toContain('CraftMacSnapshots.configure(appGroup: packaged["appGroup"] as? String)')
  })

  it.skipIf(process.platform !== 'darwin')('compiles and runs CraftMacSnapshots store operations in Swift', () => {
    const start = runtime.indexOf('enum CraftMacSnapshots {')
    const end = runtime.indexOf('\n/// The thread a window\'s JavaScript runs on', start)
    const snapshotsSource = runtime.slice(start, end)
    const dir = mkdtempSync(join(tmpdir(), 'craft-macos-snapshots-'))
    try {
      const swiftFile = join(dir, 'check.swift')
      const bin = join(dir, 'check')
      const suite = `dev.craft.test.snapshots.${process.pid}.${Date.now()}`
      writeFileSync(swiftFile, `
import Foundation

${snapshotsSource}

let suite = "${suite}"
CraftMacSnapshots.configure(appGroup: suite)
defer {
    CraftMacSnapshots.clear()
    UserDefaults.standard.removePersistentDomain(forName: suite)
}

precondition(CraftMacSnapshots.isValidName("home:user-1.v2"))
precondition(!CraftMacSnapshots.isValidName("../escape"))
precondition(!CraftMacSnapshots.isValidName(".hidden"))
precondition(!CraftMacSnapshots.isValidName(""))

precondition(CraftMacSnapshots.set("home", json: "{\\"ok\\":true}"))
precondition(CraftMacSnapshots.get("home") == "{\\"ok\\":true}")
precondition(!CraftMacSnapshots.set("home", json: "not-valid-json"))
precondition(CraftMacSnapshots.set("keepme", json: "42"))
precondition(CraftMacSnapshots.keys() == ["home", "keepme"])
precondition(CraftMacSnapshots.clear(keeping: ["keepme"]))
precondition(CraftMacSnapshots.get("home") == nil)
precondition(CraftMacSnapshots.get("keepme") == "42")
precondition(CraftMacSnapshots.remove("keepme"))
precondition(CraftMacSnapshots.get("keepme") == nil)
print("PASS CraftMacSnapshots")
`)
      const compiled = Bun.spawnSync(['swiftc', '-swift-version', '5', swiftFile, '-o', bin], { stdout: 'pipe', stderr: 'pipe', timeout: 60_000 })
      expect(compiled.exitCode, compiled.stderr.toString()).toBe(0)
      const ran = Bun.spawnSync([bin], { stdout: 'pipe', stderr: 'pipe', timeout: 10_000 })
      expect(ran.exitCode, ran.stderr.toString()).toBe(0)
      expect(ran.stdout.toString().trim()).toBe('PASS CraftMacSnapshots')
    }
    finally {
      rmSync(dir, { recursive: true, force: true })
    }
  }, 60_000)
})

describe('macOS CraftMacApplication nativeApp, localePrefixes, updater menu, and focus', () => {
  it('boots and disposes background __app runtime, strips localePrefixes, adds Check for Updates menu under CRAFT_UPDATER, and returns Bool from focus()', () => {
    expect(application).toContain('var appScriptRoute: String?')
    expect(application).toContain('var appRuntime: CraftMacRuntime?')
    expect(application).toContain('packaged["nativeApp"] as? Bool == true')
    expect(application).toContain('headless: true')
    expect(application).toContain('appRuntime?.dispose()')
    expect(application).toContain('var localePrefixes: [String] = []')
    expect(application).toContain('packaged["localePrefixes"] as? [String]')
    expect(application).toContain('if let first = leading.first, localePrefixes.contains(first.lowercased())')
    expect(application).toContain('#if CRAFT_UPDATER\n        let checkUpdates = app.addItem(withTitle: "Check for Updates...", action: #selector(checkForUpdates(_:)), keyEquivalent: "")')
    expect(application).toContain('@objc func checkForUpdates(_ sender: Any?)')

    const focusStart = application.indexOf('case "focus":')
    const focusEnd = application.indexOf('case "setMenus":', focusStart)
    const focusBody = application.slice(focusStart, focusEnd)
    expect(focusBody).toContain('let focused = scene?.window.makeFirstResponder(target) ?? false')
    expect(focusBody).toContain('reply(focused)')
    expect(focusBody).toContain('reply(false)')
    expect(focusBody).not.toContain('reply(NSNull())')
  })

  it.skipIf(process.platform !== 'darwin')('executes localePrefixes stripping and route matching in Swift', () => {
    const matchStart = application.indexOf('func matchRoute(_ rawPath: String) -> CraftMacNavigationEntry?')
    const matchEnd = application.indexOf('\n    /// Handles top-level STX navigation', matchStart)
    const matchSource = application.slice(matchStart, matchEnd)
    const dir = mkdtempSync(join(tmpdir(), 'craft-macos-locale-route-'))
    try {
      const swiftFile = join(dir, 'check.swift')
      const bin = join(dir, 'check')
      writeFileSync(swiftFile, `
import Foundation

struct CraftMacNavigationEntry {
    let screen: String
    let params: [String: Any]
    let path: String
}

final class RouteHarness {
    var routes: [String: String] = [
        "/": "Home",
        "/places/:slug": "PlaceDetail",
        "/settings": "Settings"
    ]
    var localePrefixes: [String] = ["en", "fr", "es"]

    ${matchSource}
}

let harness = RouteHarness()

let rootEn = harness.matchRoute("/en")!
precondition(rootEn.screen == "Home")
precondition(rootEn.params["locale"] as? String == "en")

let frPlace = harness.matchRoute("/fr/places/kyoto?tab=reviews")!
precondition(frPlace.screen == "PlaceDetail")
precondition(frPlace.params["locale"] as? String == "fr")
precondition(frPlace.params["slug"] as? String == "kyoto")
precondition(frPlace.params["tab"] as? String == "reviews")

let schemeEs = harness.matchRoute("tipami://es/settings")!
precondition(schemeEs.screen == "Settings")
precondition(schemeEs.params["locale"] as? String == "es")

// Non-matching prefix must NOT be stripped
precondition(harness.matchRoute("/english/settings") == nil)

// Explicit locale query param is preserved
let explicitLocale = harness.matchRoute("/en/settings?locale=de")!
precondition(explicitLocale.screen == "Settings")
precondition(explicitLocale.params["locale"] as? String == "de")

print("PASS CraftMacApplication.matchRoute localePrefixes")
`)
      const compiled = Bun.spawnSync(['swiftc', '-swift-version', '5', swiftFile, '-o', bin], { stdout: 'pipe', stderr: 'pipe', timeout: 60_000 })
      expect(compiled.exitCode, compiled.stderr.toString()).toBe(0)
      const ran = Bun.spawnSync([bin], { stdout: 'pipe', stderr: 'pipe', timeout: 10_000 })
      expect(ran.exitCode, ran.stderr.toString()).toBe(0)
      expect(ran.stdout.toString().trim()).toBe('PASS CraftMacApplication.matchRoute localePrefixes')
    }
    finally {
      rmSync(dir, { recursive: true, force: true })
    }
  }, 60_000)
})
