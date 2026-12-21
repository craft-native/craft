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

protocol CraftMacImageTransport: AnyObject {
    func cleanupRedirectState(for taskIdentifier: Int)
}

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

// 5. Synchronous stream & fetch cancellation on network.queue drops entries before any stale chunk or completion callback.
let ownerA = CraftMacRuntime()
let ownerB = CraftMacRuntime()
let streamReq = URLRequest(url: URL(string: "https://api.example.test/events")!)
let streamTaskA = net.stream(streamReq, id: "stream-a", owner: ownerA, requestId: "req-stream-a")
net.cancelStream("stream-a", owner: ownerA)
// Queue a barrier on net's delegateQueue to verify cancellation completed before simulated callbacks.
let drained = DispatchSemaphore(value: 0)
net.session.delegateQueue.addOperation { drained.signal() }
precondition(drained.wait(timeout: .now() + 5) == .success)
net.urlSession(net.session, dataTask: streamTaskA, didReceive: Data("stale chunk".utf8))
net.urlSession(net.session, task: streamTaskA, didCompleteWithError: URLError(.cancelled))
precondition(ownerA.sent.isEmpty, "Cancelled stream must not emit stale NETWORK_STREAM chunks")
precondition(ownerA.failures.isEmpty, "Cancelled stream must not emit failure after cancelStream")

// 6. cancelRequest cancels both fetches and streams by requestId without disturbing other requests.
let fetchTaskA = net.fetch(originReq, owner: ownerA, requestId: "req-fetch-a")
let streamTaskA2 = net.stream(streamReq, id: "stream-a2", owner: ownerA, requestId: "req-stream-a2")
let fetchTaskB = net.fetch(originReq, owner: ownerB, requestId: "req-fetch-b")
net.cancelRequest("req-fetch-a", owner: ownerA)
net.cancelRequest("req-stream-a2", owner: ownerA)
let drained2 = DispatchSemaphore(value: 0)
net.session.delegateQueue.addOperation { drained2.signal() }
precondition(drained2.wait(timeout: .now() + 5) == .success)
net.urlSession(net.session, task: fetchTaskA, didCompleteWithError: URLError(.cancelled))
net.urlSession(net.session, dataTask: streamTaskA2, didReceive: Data("stale".utf8))
net.urlSession(net.session, task: streamTaskA2, didCompleteWithError: URLError(.cancelled))
precondition(ownerA.failures.isEmpty && ownerA.sent.isEmpty, "cancelRequest must suppress callbacks for cancelled fetch and stream")

// 7. cancelStreams(owner:) cancels all streams and fetches owned by ownerA while preserving ownerB.
let fetchTaskA2 = net.fetch(originReq, owner: ownerA, requestId: "req-fetch-a2")
let streamTaskA3 = net.stream(streamReq, id: "stream-a3", owner: ownerA, requestId: "req-stream-a3")
net.cancelStreams(owner: ownerA)
let drained3 = DispatchSemaphore(value: 0)
net.session.delegateQueue.addOperation { drained3.signal() }
precondition(drained3.wait(timeout: .now() + 5) == .success)
net.urlSession(net.session, task: fetchTaskA2, didCompleteWithError: URLError(.cancelled))
net.urlSession(net.session, task: streamTaskA3, didCompleteWithError: URLError(.cancelled))
precondition(ownerA.failures.isEmpty, "cancelStreams(owner:) must cancel both fetches and streams for ownerA")
net.urlSession(net.session, task: fetchTaskB, didCompleteWithError: URLError(.timedOut))
precondition(ownerB.failures.count == 1 && ownerB.failures[0].0 == "req-fetch-b", "cancelStreams(owner:) must not disturb another owner's fetch")

// 8. cleanupRedirectState clears redirect tracking for completion-handler tasks that never hit didCompleteWithError.
net.cleanupRedirectState(for: capTask.taskIdentifier)
let drained4 = DispatchSemaphore(value: 0)
net.session.delegateQueue.addOperation { drained4.signal() }
precondition(drained4.wait(timeout: .now() + 5) == .success)
var afterCleanup: URLRequest?
net.urlSession(session, task: capTask, willPerformHTTPRedirection: httpsResp, newRequest: sameReq) { afterCleanup = $0 }
precondition(afterCleanup != nil, "cleanupRedirectState must clear redirect count for completion-handler tasks")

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

  it('tracks main-thread API_CANCEL requests, cancels streams, and drains held closures on dispose in CraftMacRuntime', () => {
    expect(runtime).toContain('private let cancelLock = NSLock()')
    expect(runtime).toContain('private var pendingMainRequests: Set<String> = []')
    expect(runtime).toContain('pendingMainRequests.insert(id)')
    expect(runtime).toContain('pendingMainRequests.remove(id)')
    expect(runtime).toContain('network.cancelRequest(id, owner: self)')
    expect(runtime).toContain('let stillPending = !disposed && pendingMainRequests.remove(id) != nil')
    expect(runtime).toContain('tasks[id] = network.stream(request, id: options["id"] as? String ?? id, owner: self, requestId: id)')
    expect(runtime).toContain('self.held.removeAll()')
    expect(runtime).toContain('self.drawn.removeAll()')
    expect(runtime).toContain('guard !isDisposed else { return }')
    expect(runtime).toContain('func cleanupRedirectState(for taskIdentifier: Int)')
  })

  it('cancels preview image tasks on close, cleans completion-handler redirect state, disposes preparedMain, and stops status item monitor on deinit', () => {
    expect(application).toContain('private var panelTasks: [ObjectIdentifier: URLSessionDataTask] = [:]')
    expect(application).toContain('if let task = self.panelTasks.removeValue(forKey: panelId) {')
    expect(application).toContain('[weak self, weak image] data, response, error in')
    expect(application).toContain('self?.network.cleanupRedirectState(for: taskId.value)')
    expect(application).toContain('preparedMain?.dispose()')
    expect(application).toContain('panelCloseObservers.values.forEach(NotificationCenter.default.removeObserver)')
    expect(application).toContain('deinit { stopWatchingOutside() }')
    expect(application).toContain('try Self.saveExportedFile(from: location, to: destination)')
  })

  it.skipIf(process.platform !== 'darwin')('replaces existing exported files atomically without destroying the original on failure', () => {
    const start = application.indexOf('static func saveExportedFile(from location: URL, to destination: URL) throws {')
    const end = application.indexOf('\n    private func export(', start)
    expect(start).toBeGreaterThan(0)
    expect(end).toBeGreaterThan(start)
    const exportHelper = application.slice(start, end)
    const dir = mkdtempSync(join(tmpdir(), 'craft-macos-export-'))
    try {
      const swiftFile = join(dir, 'check.swift')
      const bin = join(dir, 'check')
      writeFileSync(swiftFile, `
import Foundation

enum ExportHarness {
    ${exportHelper}
}

let dir = URL(fileURLWithPath: "${dir}", isDirectory: true)
let dest = dir.appendingPathComponent("report.txt")

// 1. Fresh export moves temp file into place.
let firstTemp = dir.appendingPathComponent("tmp1.bin")
try Data("first".utf8).write(to: firstTemp)
try ExportHarness.saveExportedFile(from: firstTemp, to: dest)
precondition((try? String(contentsOf: dest, encoding: .utf8)) == "first")
precondition(!FileManager.default.fileExists(atPath: firstTemp.path))

// 2. Replacing an existing destination updates its contents atomically.
let secondTemp = dir.appendingPathComponent("tmp2.bin")
try Data("second".utf8).write(to: secondTemp)
try ExportHarness.saveExportedFile(from: secondTemp, to: dest)
precondition((try? String(contentsOf: dest, encoding: .utf8)) == "second")

// 3. A failed replace (missing source temp file) preserves the existing destination intact.
let missingTemp = dir.appendingPathComponent("does-not-exist.bin")
var threw = false
do {
    try ExportHarness.saveExportedFile(from: missingTemp, to: dest)
} catch {
    threw = true
}
precondition(threw, "Missing source file must throw")
precondition((try? String(contentsOf: dest, encoding: .utf8)) == "second", "Original destination must survive a failed replace")

print("PASS CraftMacApplication.saveExportedFile")
`)
      const compiled = Bun.spawnSync(['swiftc', '-swift-version', '5', swiftFile, '-o', bin], { stdout: 'pipe', stderr: 'pipe', timeout: 60_000 })
      expect(compiled.exitCode, compiled.stderr.toString()).toBe(0)
      const ran = Bun.spawnSync([bin], { stdout: 'pipe', stderr: 'pipe', timeout: 10_000 })
      expect(ran.exitCode, ran.stderr.toString()).toBe(0)
      expect(ran.stdout.toString().trim()).toBe('PASS CraftMacApplication.saveExportedFile')
    }
    finally {
      rmSync(dir, { recursive: true, force: true })
    }
  }, 60_000)

  it('cleans up image redirect tracking, pauses Video players, and runs full teardown on CraftMacBox release/discard/deinit', () => {
    const renderer = readFileSync(join(templates, 'CraftMacRenderer.swift'), 'utf8')
    expect(renderer).toContain('protocol CraftMacImageTransport: AnyObject {')
    expect(renderer).toContain('transport?.cleanupRedirectState(for: taskId.value)')
    expect(renderer).toContain('craftImageTransport(renderer?.runtime.network)?.cleanupRedirectState(for: task.taskIdentifier)')
    expect(renderer).toContain('func teardown() {')
    expect(renderer).toContain('deinit { teardown() }')
    expect(renderer).toContain('video.player?.pause()\n            video.player = nil')
    expect(renderer).toContain('gone.teardown()\n            dismissSheet(id)')
    expect(renderer).toContain('deinit { close() }')
    expect(runtime).toContain('extension CraftMacNetwork: CraftMacImageTransport {}')
  })

  it('exposes explicit unsupported cardScanner capability contract on macOS AppKit (#662)', async () => {
    expect(runtime).toContain('craft.cardScanner = {')
    expect(runtime).toContain('case "CardScanner":')
    expect(runtime).toContain('"reason": "UNSUPPORTED_PLATFORM"')
    expect(runtime).toContain('fail(id, "UNAVAILABLE", "Native camera card scanning is not supported on macOS")')
    expect(runtime).toContain('fail(id, "UNKNOWN_ACTION", "Unsupported CardScanner method")')

    // Execute the exact injected JS facade to verify promise shapes and error codes.
    const start = runtime.indexOf('craft.cardScanner = {')
    const end = runtime.indexOf('globalThis.console = {};', start)
    expect(start).toBeGreaterThan(0)
    expect(end).toBeGreaterThan(start)
    const craftObj: { cardScanner?: { isSupported: () => Promise<unknown>, scan: (opts?: Record<string, unknown>) => Promise<unknown> } } = {}
    const initFacade = new Function('craft', runtime.slice(start, end)) as (craft: typeof craftObj) => void
    initFacade(craftObj)
    expect(craftObj.cardScanner).toBeDefined()

    const support = await craftObj.cardScanner!.isSupported()
    expect(support).toEqual({
      supported: false,
      fields: [],
      supportsBackSideCvc: false,
      reason: 'UNSUPPORTED_PLATFORM',
    })

    await expect(craftObj.cardScanner!.scan()).rejects.toMatchObject({ code: 'UNAVAILABLE' })
    await expect(craftObj.cardScanner!.scan({ captureCvc: 'yes' })).rejects.toMatchObject({ code: 'INVALID_ARGUMENT' })
    const controller = new AbortController()
    controller.abort()
    await expect(craftObj.cardScanner!.scan({ signal: controller.signal })).rejects.toMatchObject({ code: 'CANCELLED' })
  })

  it.skipIf(process.platform !== 'darwin')('compiles and runs CraftMacToolbarController for .preference and .unified NSToolbar (#676)', () => {
    expect(application).toContain('final class CraftMacToolbarController: NSObject, NSToolbarDelegate, NSSearchFieldDelegate')
    expect(application).toContain('case "setToolbar":')
    expect(application).toContain('case "setToolbarSelectedItem":')
    expect(application).toContain('case "setTitle":')
    expect(runtime).toContain('"toolbar"')

    const start = application.indexOf('final class CraftMacToolbarController: NSObject, NSToolbarDelegate, NSSearchFieldDelegate {')
    const end = application.indexOf('\nfinal class CraftMacScene: NSObject, NSWindowDelegate {', start)
    expect(start).toBeGreaterThan(0)
    expect(end).toBeGreaterThan(start)
    const toolbarSource = application.slice(start, end)

    const dir = mkdtempSync(join(tmpdir(), 'craft-macos-toolbar-'))
    try {
      const swiftFile = join(dir, 'check.swift')
      const bin = join(dir, 'check')
      writeFileSync(swiftFile, `
import AppKit

${toolbarSource}

_ = NSApplication.shared

// 1. Preference-style toolbar with selectable SF Symbol tabs
let prefWindow = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 560, height: 400), styleMask: [.titled, .closable], backing: .buffered, defer: false)
prefWindow.isReleasedWhenClosed = false
prefWindow.title = "General"
let prefController = CraftMacToolbarController()
var selectedEvents: [(String, [String: Any])] = []
prefController.onSelect = { id, extra in selectedEvents.append((id, extra)) }
prefController.configure(window: prefWindow, toolbarStyle: "preference", config: [
    "identifier": "test.pref.toolbar",
    "selectedItem": "general",
    "items": [
        ["id": "general", "label": "General", "symbol": "gearshape", "selectable": true],
        ["id": "accounts", "label": "Accounts", "symbol": "at", "selectable": true],
    ],
])
precondition(prefWindow.toolbarStyle == .preference)
precondition(prefWindow.titleVisibility == .visible)
precondition(!prefWindow.titlebarAppearsTransparent)
let prefToolbar = prefWindow.toolbar!
precondition(prefToolbar.displayMode == .iconAndLabel)
precondition(prefToolbar.selectedItemIdentifier?.rawValue == "general")
precondition(prefController.toolbarSelectableItemIdentifiers(prefToolbar).map(\\.rawValue) == ["general", "accounts"])

let accountsItem = prefController.toolbar(prefToolbar, itemForItemIdentifier: NSToolbarItem.Identifier("accounts"), willBeInsertedIntoToolbar: true)!
precondition(accountsItem.label == "Accounts")
precondition(accountsItem.image != nil && accountsItem.image!.isTemplate)
precondition(!accountsItem.isBordered)

// Clicking Accounts selects it and fires callback
prefController.itemClicked(accountsItem)
precondition(prefToolbar.selectedItemIdentifier?.rawValue == "accounts")
precondition(selectedEvents.count == 1 && selectedEvents[0].0 == "accounts")

// Programmatic selection switches back and rejects unknown items
precondition(prefController.selectItem("general"))
precondition(prefToolbar.selectedItemIdentifier?.rawValue == "general")
precondition(!prefController.selectItem("does-not-exist"))
prefWindow.title = "Accounts"
precondition(prefWindow.title == "Accounts")

// 2. Unified toolbar with button, segmented control, search field, and system spacers
let mainWindow = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 800, height: 500), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
mainWindow.isReleasedWhenClosed = false
let unifiedController = CraftMacToolbarController()
var unifiedEvents: [(String, [String: Any])] = []
unifiedController.onSelect = { id, extra in unifiedEvents.append((id, extra)) }
unifiedController.configure(window: mainWindow, toolbarStyle: "unified", config: [
    "identifier": "test.unified.toolbar",
    "items": [
        ["id": "sidebar-sep", "kind": "sidebarTrackingSeparator"],
        ["id": "compose", "kind": "button", "label": "Compose", "symbol": "square.and.pencil"],
        ["id": "view-mode", "kind": "segmented", "label": "View", "segments": ["List", "Grid"], "selectedSegment": 1],
        ["id": "flex", "kind": "flexibleSpace"],
        ["id": "find", "kind": "search", "label": "Search", "placeholder": "Filter posts"],
    ],
])
precondition(mainWindow.toolbarStyle == .unified)
let mainToolbar = mainWindow.toolbar!
precondition(mainToolbar.displayMode == .iconOnly)
let defaultIds = unifiedController.toolbarDefaultItemIdentifiers(mainToolbar)
precondition(defaultIds.contains(.sidebarTrackingSeparator))
precondition(defaultIds.contains(.flexibleSpace))

let composeItem = unifiedController.toolbar(mainToolbar, itemForItemIdentifier: NSToolbarItem.Identifier("compose"), willBeInsertedIntoToolbar: true)!
precondition(composeItem.isBordered)
let segItem = unifiedController.toolbar(mainToolbar, itemForItemIdentifier: NSToolbarItem.Identifier("view-mode"), willBeInsertedIntoToolbar: true)!
let segControl = segItem.view as! NSSegmentedControl
precondition(segControl.segmentCount == 2 && segControl.selectedSegment == 1)
segControl.selectedSegment = 0
unifiedController.segmentedChanged(segControl)
precondition(unifiedEvents.last?.0 == "view-mode" && (unifiedEvents.last?.1["segmentIndex"] as? Int) == 0)

let searchItem = unifiedController.toolbar(mainToolbar, itemForItemIdentifier: NSToolbarItem.Identifier("find"), willBeInsertedIntoToolbar: true) as! NSSearchToolbarItem
precondition(searchItem.searchField.placeholderString == "Filter posts")
searchItem.searchField.stringValue = "craft"
unifiedController.searchSubmitted(searchItem.searchField)
precondition(unifiedEvents.last?.0 == "find" && (unifiedEvents.last?.1["query"] as? String) == "craft")

print("PASS CraftMacToolbarController")
`)
      const compiled = Bun.spawnSync(['swiftc', '-swift-version', '5', '-framework', 'Cocoa', swiftFile, '-o', bin], { stdout: 'pipe', stderr: 'pipe', timeout: 60_000 })
      expect(compiled.exitCode, compiled.stderr.toString()).toBe(0)
      const ran = Bun.spawnSync([bin], { stdout: 'pipe', stderr: 'pipe', timeout: 10_000 })
      expect(ran.exitCode, ran.stderr.toString()).toBe(0)
      expect(ran.stdout.toString().trim()).toBe('PASS CraftMacToolbarController')
    }
    finally {
      rmSync(dir, { recursive: true, force: true })
    }
  }, 60_000)

  it.skipIf(process.platform !== 'darwin')('compiles and runs CraftMacWindowResize and CraftMacPopoverController (#677)', () => {
    expect(application).toContain('enum CraftMacWindowResize')
    expect(application).toContain('final class CraftMacPopoverController: NSObject, NSPopoverDelegate')
    expect(application).toContain('accessibilityDisplayShouldReduceMotion')
    expect(application).toContain('case "setSize":')
    expect(application).toContain('case "showPopover", "openPopover":')
    expect(application).toContain('case "closePopover", "hidePopover":')
    expect(runtime).toContain('"popover"')

    const start = application.indexOf('/// Computes top-anchored / centered macOS window frames')
    const end = application.indexOf('\nfinal class CraftMacScene: NSObject, NSWindowDelegate {', start)
    expect(start).toBeGreaterThan(0)
    expect(end).toBeGreaterThan(start)
    const resizeAndPopoverSource = application.slice(start, end)

    const dir = mkdtempSync(join(tmpdir(), 'craft-macos-resize-popover-'))
    try {
      const swiftFile = join(dir, 'check.swift')
      const bin = join(dir, 'check')
      writeFileSync(swiftFile, `
import AppKit

${resizeAndPopoverSource}

_ = NSApplication.shared

// 1. Anchored frame geometry assertions
let initial = CGRect(x: 200, y: 300, width: 520, height: 400) // top edge = 700, midX = 460, midY = 500
let tallerTopLeft = CraftMacWindowResize.anchoredFrame(current: initial, width: 520, height: 560, anchor: "top-left")
precondition(abs(tallerTopLeft.maxY - initial.maxY) < 0.001, "top-left must preserve top edge")
precondition(abs(tallerTopLeft.minX - initial.minX) < 0.001, "top-left must preserve left edge")
precondition(abs(tallerTopLeft.origin.y - 140) < 0.001)

let shorterTopCenter = CraftMacWindowResize.anchoredFrame(current: initial, width: 600, height: 300, anchor: "top-center")
precondition(abs(shorterTopCenter.maxY - initial.maxY) < 0.001, "top-center must preserve top edge")
precondition(abs(shorterTopCenter.midX - initial.midX) < 0.001, "top-center must preserve horizontal center")

let centered = CraftMacWindowResize.anchoredFrame(current: initial, width: 400, height: 300, anchor: "center")
precondition(abs(centered.midX - initial.midX) < 0.001 && abs(centered.midY - initial.midY) < 0.001)

let bottomLeft = CraftMacWindowResize.anchoredFrame(current: initial, width: 600, height: 500, anchor: "bottom-left")
precondition(abs(bottomLeft.origin.x - initial.origin.x) < 0.001 && abs(bottomLeft.origin.y - initial.origin.y) < 0.001)

// Reduce Motion guard
precondition(CraftMacWindowResize.shouldAnimate(true, reduceMotion: false))
precondition(!CraftMacWindowResize.shouldAnimate(true, reduceMotion: true))
precondition(!CraftMacWindowResize.shouldAnimate(false, reduceMotion: false))

// 2. Real NSWindow top-anchored resize
let window = NSWindow(contentRect: CGRect(x: 200, y: 300, width: 520, height: 380), styleMask: [.titled, .closable], backing: .buffered, defer: false)
window.isReleasedWhenClosed = false
let topBefore = window.frame.maxY
let leftBefore = window.frame.minX
let expanded = CraftMacWindowResize.resizeWindow(window, width: 520, height: 520, animate: true, anchor: "top-left", reduceMotion: true)
precondition(abs(expanded.maxY - topBefore) < 0.001)
precondition(abs(window.frame.maxY - topBefore) < 0.001, "NSWindow top edge shifted on taller resize")
precondition(abs(window.frame.minX - leftBefore) < 0.001, "NSWindow left edge shifted on top-left resize")
_ = CraftMacWindowResize.resizeWindow(window, width: 520, height: 320, animate: true, anchor: "top-left", reduceMotion: true)
precondition(abs(window.frame.maxY - topBefore) < 0.001, "NSWindow top edge shifted on shorter resize")

// 3. View-anchored NSPopover lifecycle & coordinate conversion
precondition(CraftMacPopoverController.parseBehavior("transient") == .transient)
precondition(CraftMacPopoverController.parseBehavior("semitransient") == .semitransient)
precondition(CraftMacPopoverController.parseBehavior("applicationDefined") == .applicationDefined)
precondition(CraftMacPopoverController.resolveEdge("bottom", isFlipped: true) == .maxY)
precondition(CraftMacPopoverController.resolveEdge("bottom", isFlipped: false) == .minY)
precondition(CraftMacPopoverController.resolveEdge("top", isFlipped: true) == .minY)
precondition(CraftMacPopoverController.resolveEdge("top", isFlipped: false) == .maxY)

let contentView = NSView(frame: CGRect(x: 0, y: 0, width: 520, height: 320))
let anchorButton = NSButton(frame: CGRect(x: 460, y: 20, width: 24, height: 24))
anchorButton.bezelStyle = .helpButton
contentView.addSubview(anchorButton)
window.contentView = contentView
window.orderBack(nil)

let converted = CraftMacPopoverController.resolvePositioningRect(["x": 10, "y": 20, "width": 40, "height": 30], in: contentView)
precondition(abs(converted.origin.x - 10) < 0.001 && abs(converted.origin.y - (contentView.bounds.height - 20 - 30)) < 0.001, "Expected flipped viewport Y conversion")

let popoverController = CraftMacPopoverController()
var closedIds: [String] = []
var cleanedUp = false
popoverController.onClose = { id in closedIds.append(id) }

let popover = popoverController.show(
    id: "help-tip",
    relativeTo: anchorButton.bounds,
    of: anchorButton,
    options: [
        "title": "Accounts Help",
        "message": "Configure IMAP and SMTP settings for this account.",
        "behavior": "transient",
        "preferredEdge": "top",
        "width": 260,
        "height": 110,
        "animates": true,
    ],
    onCleanup: { cleanedUp = true },
    reduceMotion: true
)
precondition(popover.behavior == .transient, "Expected transient behavior")
precondition(!popover.animates, "Popover must honor Reduce Motion")
precondition(abs(popover.contentSize.width - 260) < 0.001 && abs(popover.contentSize.height - 110) < 0.001, "Expected contentSize 260x110")
precondition(popover.isShown, "Expected popover.isShown == true")
precondition(popoverController.isShown(id: "help-tip"), "Expected controller.isShown == true")

precondition(popoverController.close(id: "help-tip"), "Expected close to return true")
precondition(!popover.isShown, "Expected popover.isShown == false after close")
precondition(!popoverController.isShown(id: "help-tip"), "Expected controller.isShown == false after close")
precondition(cleanedUp, "Popover close must invoke cleanup callback")
precondition(closedIds == ["help-tip"], "Popover close must emit close event")
precondition(!popoverController.close(id: "help-tip"), "Second close on already-closed popover returns false")
window.orderOut(nil)

print("PASS CraftMacWindowResize+Popover")
`)
      const compiled = Bun.spawnSync(['swiftc', '-swift-version', '5', '-framework', 'Cocoa', swiftFile, '-o', bin], { stdout: 'pipe', stderr: 'pipe', timeout: 60_000 })
      expect(compiled.exitCode, compiled.stderr.toString()).toBe(0)
      const ran = Bun.spawnSync([bin], { stdout: 'pipe', stderr: 'pipe', timeout: 10_000 })
      expect(ran.exitCode, ran.stderr.toString()).toBe(0)
      expect(ran.stdout.toString().trim()).toBe('PASS CraftMacWindowResize+Popover')
    }
    finally {
      rmSync(dir, { recursive: true, force: true })
    }
  }, 60_000)

  it('exposes craft.fontPanel open/close/onChange bridge on macOS AppKit runtime (#678)', async () => {
    expect(runtime).toContain('"fontPanel"')
    expect(runtime).toContain('case "FontPanel":')
    expect(runtime).toContain('craftNativeFontPanel')

    const start = runtime.indexOf('craft.fontPanel = (function() {')
    const end = runtime.indexOf('globalThis.console = {};', start)
    expect(start).toBeGreaterThan(0)
    expect(end).toBeGreaterThan(start)

    const snippet = runtime.slice(start, end)
    const calls: Array<[string, string, number]> = []
    const craftObj: {
      fontPanel?: {
        open: (options?: Record<string, unknown>) => Promise<Record<string, unknown>>
        close: () => Promise<Record<string, unknown>>
        onChange: (cb: (font: Record<string, unknown>) => void) => () => void
      }
    } = {}
    const sandboxGlobal: Record<string, unknown> = {
      craftNativeFontPanel: (method: string, payload: string, id: number) => {
        calls.push([method, payload, id])
      },
    }

    // eslint-disable-next-line no-new-func
    const setup = new Function('craft', 'globalThis', 'craftNativeFontPanel', snippet)
    setup(craftObj, sandboxGlobal, sandboxGlobal.craftNativeFontPanel)

    const seen: Array<Record<string, unknown>> = []
    const off = craftObj.fontPanel!.onChange(font => seen.push(font))

    const openPromise = craftObj.fontPanel!.open({ family: 'Helvetica Neue', size: 15 })
    expect(calls[0]).toEqual(['open', '{"family":"Helvetica Neue","size":15}', 1])
    ;(sandboxGlobal.__craftFontPanelAnswer as (id: number, text: string) => void)(1, JSON.stringify({ opened: true, family: 'Helvetica Neue', size: 15 }))
    await expect(openPromise).resolves.toEqual({ opened: true, family: 'Helvetica Neue', size: 15 })

    ;(sandboxGlobal.__craftFontPanelChanged as (text: string) => void)(JSON.stringify({ family: 'Menlo', fontName: 'Menlo-Regular', size: 13, weight: 'regular', bold: false, italic: false }))
    expect(seen).toEqual([{ family: 'Menlo', fontName: 'Menlo-Regular', size: 13, weight: 'regular', bold: false, italic: false }])

    off()
    ;(sandboxGlobal.__craftFontPanelChanged as (text: string) => void)(JSON.stringify({ family: 'Courier', size: 12 }))
    expect(seen).toHaveLength(1)

    const closePromise = craftObj.fontPanel!.close()
    expect(calls[1]).toEqual(['close', '{}', 2])
    ;(sandboxGlobal.__craftFontPanelAnswer as (id: number, text: string) => void)(2, '{"closed":true}')
    await expect(closePromise).resolves.toEqual({ closed: true })
  })
})
