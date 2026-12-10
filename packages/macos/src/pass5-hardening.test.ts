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

  it.skipIf(process.platform !== 'darwin')('validates HTTP headers, blocks HTTPS->HTTP redirect downgrades, and strips Proxy-Authorization in CraftMacNetwork', () => {
    const netStart = runtime.indexOf('final class CraftMacNetwork: NSObject, URLSessionDataDelegate {')
    expect(netStart).toBeGreaterThan(0)
    const netSource = runtime.slice(netStart)
    const dir = mkdtempSync(join(tmpdir(), 'craft-macos-network-'))
    try {
      const swiftFile = join(dir, 'check.swift')
      const bin = join(dir, 'check')
      writeFileSync(swiftFile, `
import Foundation

final class CraftMacRuntime {
    var answers: [(String, Any)] = []
    var failures: [(String, String, String)] = []
    var sent: [(String, [String: Any])] = []
    func answer(_ id: String, _ value: Any) { answers.append((id, value)) }
    func fail(_ id: String, _ code: String, _ message: String) { failures.append((id, code, message)) }
    func send(_ type: String, _ payload: [String: Any]) { sent.append((type, payload)) }
}

${netSource}

let net = CraftMacNetwork(base: URL(string: "https://api.example.test")!)
precondition(CraftMacNetwork.isValidHTTPHeader(name: "X-Custom-Token", value: "abc123"))
precondition(!CraftMacNetwork.isValidHTTPHeader(name: "Bad Header", value: "abc"))
precondition(!CraftMacNetwork.isValidHTTPHeader(name: "X-Test", value: "ok\\r\\nInjected: yes"))
precondition(!CraftMacNetwork.isValidHTTPHeader(name: "", value: "abc"))

precondition(net.request(["url": "/ok", "headers": ["X-Test": "val"]]) != nil)
precondition(net.request(["url": "/ok", "headers": ["X-Test": "bad\\nheader"]]) == nil)
precondition(net.request(["url": "/ok", "headers": ["X-Test": 123]]) == nil)
precondition(net.request(["url": "/ok", "method": "GET\\r\\n"]) == nil)
precondition(net.request(["url": "/ok", "method": 123]) == nil)
precondition(net.request(["url": "/ok", "method": "GET", "body": "nope"]) == nil)
precondition(net.request(["url": "/ok", "method": "HEAD", "body": "nope"]) == nil)
precondition(net.request(["url": "/ok", "method": "POST", "body": 123]) == nil)
precondition(net.request(["url": "/ok", "method": "POST", "body": "ok"]) != nil)

let session = URLSession(configuration: .ephemeral)
let originReq = URLRequest(url: URL(string: "https://api.example.test/start")!)
let task = session.dataTask(with: originReq)
let httpsResp = HTTPURLResponse(url: URL(string: "https://api.example.test/start")!, statusCode: 302, httpVersion: nil, headerFields: nil)!

// 1. HTTPS -> HTTP downgrade must be rejected (nil).
var downgradeReq = URLRequest(url: URL(string: "http://api.example.test/plain")!)
downgradeReq.setValue("Bearer secret", forHTTPHeaderField: "Authorization")
var downgradeResult: URLRequest? = downgradeReq
net.urlSession(session, task: task, willPerformHTTPRedirection: httpsResp, newRequest: downgradeReq) { downgradeResult = $0 }
precondition(downgradeResult == nil, "HTTPS -> HTTP redirect downgrade must be blocked")

// 1b. Non-http(s) redirect must be rejected (nil).
let badSchemeTask = session.dataTask(with: originReq)
let fileReq = URLRequest(url: URL(string: "file:///etc/passwd")!)
var fileResult: URLRequest? = fileReq
net.urlSession(session, task: badSchemeTask, willPerformHTTPRedirection: httpsResp, newRequest: fileReq) { fileResult = $0 }
precondition(fileResult == nil, "Non-http(s) redirect must be blocked")

// 2. Cross-origin HTTPS redirect must strip Authorization, Proxy-Authorization, and Cookie (case-insensitively).
var crossReq = URLRequest(url: URL(string: "https://other.example.test/next")!)
crossReq.setValue("Bearer secret", forHTTPHeaderField: "authorization")
crossReq.setValue("Basic proxy", forHTTPHeaderField: "Proxy-Authorization")
crossReq.setValue("sid=1", forHTTPHeaderField: "cookie")
crossReq.setValue("keep", forHTTPHeaderField: "X-Trace")
var crossResult: URLRequest?
net.urlSession(session, task: task, willPerformHTTPRedirection: httpsResp, newRequest: crossReq) { crossResult = $0 }
precondition(crossResult != nil)
precondition(crossResult?.value(forHTTPHeaderField: "Authorization") == nil)
precondition(crossResult?.value(forHTTPHeaderField: "Proxy-Authorization") == nil)
precondition(crossResult?.value(forHTTPHeaderField: "Cookie") == nil)
precondition(crossResult?.value(forHTTPHeaderField: "X-Trace") == "keep")
precondition(crossResult?.httpShouldHandleCookies == false)

// 3. Same-origin HTTPS redirect preserves headers.
var sameReq = URLRequest(url: URL(string: "https://api.example.test/other")!)
sameReq.setValue("Bearer secret", forHTTPHeaderField: "Authorization")
var sameResult: URLRequest?
net.urlSession(session, task: task, willPerformHTTPRedirection: httpsResp, newRequest: sameReq) { sameResult = $0 }
precondition(sameResult?.value(forHTTPHeaderField: "Authorization") == "Bearer secret")

// 4. Max redirect cap (10 hops allowed, 11th rejected).
let capTask = session.dataTask(with: originReq)
for hop in 1...CraftMacNetwork.maxRedirects {
    var out: URLRequest?
    net.urlSession(session, task: capTask, willPerformHTTPRedirection: httpsResp, newRequest: sameReq) { out = $0 }
    precondition(out != nil, "Hop \\(hop) should be allowed")
}
var eleventh: URLRequest? = sameReq
net.urlSession(session, task: capTask, willPerformHTTPRedirection: httpsResp, newRequest: sameReq) { eleventh = $0 }
precondition(eleventh == nil, "11th redirect must be rejected")

print("PASS CraftMacNetwork security")
`)
      const compiled = Bun.spawnSync(['swiftc', '-swift-version', '5', swiftFile, '-o', bin], { stdout: 'pipe', stderr: 'pipe', timeout: 60_000 })
      expect(compiled.exitCode, compiled.stderr.toString()).toBe(0)
      const ran = Bun.spawnSync([bin], { stdout: 'pipe', stderr: 'pipe', timeout: 10_000 })
      expect(ran.exitCode, ran.stderr.toString()).toBe(0)
      expect(ran.stdout.toString().trim()).toBe('PASS CraftMacNetwork security')
    }
    finally {
      rmSync(dir, { recursive: true, force: true })
    }
  }, 60_000)
})
