import AppKit
import ZigJS
import Foundation
import LocalAuthentication
import Security

/// `CRAFT_TRACE=1`: launch and render phases on stderr, as `[craft trace] <ms since the process
/// started> <phase>`, with a span's own duration after it. Off, every call is one boolean test.
enum CraftTrace {
    static let enabled = ProcessInfo.processInfo.environment["CRAFT_TRACE"].map { !$0.isEmpty && $0 != "0" } ?? false
    /// When the kernel started this process, so the first mark already counts dyld and Swift start-up.
    private static let processStart: Double = {
        var info = kinfo_proc(), size = MemoryLayout<kinfo_proc>.stride
        var name: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&name, 4, &info, &size, nil, 0) == 0 else { return Date().timeIntervalSince1970 }
        return Double(info.kp_proc.p_starttime.tv_sec) + Double(info.kp_proc.p_starttime.tv_usec) / 1_000_000
    }()
    private static func since() -> Double { (Date().timeIntervalSince1970 - processStart) * 1000 }
    /// Milliseconds on a monotonic clock, for timing a span from either side of the bridge.
    static func now() -> Double { Double(clock_gettime_nsec_np(CLOCK_UPTIME_RAW)) / 1_000_000 }
    static func mark(_ phase: @autoclosure () -> String) {
        guard enabled else { return }
        fputs(String(format: "[craft trace] %8.1f %@\n", since(), phase()), stderr)
    }
    /// Times `work`; spans under `atLeast` milliseconds are left out, so per-message spans stay readable.
    static func span<T>(_ phase: @autoclosure () -> String, atLeast: Double = 0, _ work: () throws -> T) rethrows -> T {
        guard enabled else { return try work() }
        let start = since()
        defer {
            let end = since()
            if end - start >= atLeast { fputs(String(format: "[craft trace] %8.1f %@ (%.1f ms)\n", end, phase(), end - start), stderr) }
        }
        return try work()
    }
}

/// The macOS Keychain behind `craft.secureStorage`: one generic password per
/// key, under a service named for the app. The data-protection keychain is
/// used when the app is signed for it (a Mac App Store build, which carries
/// the application-identifier / keychain-access-groups entitlements); an
/// unsigned or ad-hoc development build has none and uses the login keychain,
/// so the same code runs both.
enum CraftMacKeychain {
    private static let lock = NSLock()
    static var service: String { (Bundle.main.bundleIdentifier ?? "dev.craft.native") + ".secure" }
    /// Whether this process carries the keychain-access-groups entitlement, which
    /// is what the data-protection keychain requires. Decided once, from the
    /// signature, so reads and writes always use the same keychain: a failure
    /// based fallback let a write land in the login keychain and the next
    /// launch read an empty data-protection one.
    private static var dataProtection: Bool = {
        guard let task = SecTaskCreateFromSelf(nil) else { return false }
        return SecTaskCopyValueForEntitlement(task, "keychain-access-groups" as CFString, nil) != nil
            || SecTaskCopyValueForEntitlement(task, "com.apple.application-identifier" as CFString, nil) != nil
    }()
    private static func base(_ account: String?) -> [String: Any] {
        var query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service]
        if let account { query[kSecAttrAccount as String] = account }
        if dataProtection { query[kSecUseDataProtectionKeychain as String] = true }
        return query
    }
    private static func run(_ account: String?, _ body: ([String: Any]) -> OSStatus) -> OSStatus {
        body(base(account))
    }
    private static func nonInteractiveContext() -> LAContext {
        let context = LAContext()
        context.interactionNotAllowed = true
        return context
    }
    static func get(_ account: String) -> String? {
        lock.lock()
        defer { lock.unlock() }
        var result: AnyObject?
        let status = run(account) { query in
            var query = query
            query[kSecReturnData as String] = true
            query[kSecMatchLimit as String] = kSecMatchLimitOne
            // Scope non-interactive reads via LAContext instead of the deprecated
            // process-global SecKeychainSetUserInteractionAllowed API.
            query[kSecUseAuthenticationContext as String] = nonInteractiveContext()
            return SecItemCopyMatching(query as CFDictionary, &result)
        }
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return String(decoding: data, as: UTF8.self)
    }
    /// Atomic update-in-place with fallback to insert when the item does not exist yet.
    @discardableResult static func set(_ account: String, _ value: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let data = Data(value.utf8)
        let updateStatus = run(account) { query in
            var query = query
            query[kSecUseAuthenticationContext as String] = nonInteractiveContext()
            let attributes: [String: Any] = [
                kSecValueData as String: data,
                kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            ]
            return SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        }
        if updateStatus == errSecSuccess { return true }
        if updateStatus == errSecItemNotFound {
            return add(account, value) == errSecSuccess
        }
        return false
    }
    private static func add(_ account: String, _ value: String) -> OSStatus {
        run(account) { query in
            var query = query; query[kSecValueData as String] = Data(value.utf8); query[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            return SecItemAdd(query as CFDictionary, nil)
        }
    }
    /// One Keychain insert leaves the original value and access policy intact on a duplicate.
    static func setIfAbsent(_ account: String, _ value: String) -> Bool? {
        lock.lock()
        defer { lock.unlock() }
        switch add(account, value) {
        case errSecSuccess: return true
        case errSecDuplicateItem: return false
        default: return nil
        }
    }
    @discardableResult static func remove(_ account: String?) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let status = run(account) { SecItemDelete($0 as CFDictionary) }
        return status == errSecSuccess || status == errSecItemNotFound
    }
}

/// Snapshot store for macOS native screens, backed by an optional app-group
/// UserDefaults suite (falling back to UserDefaults.standard).
enum CraftMacSnapshots {
    private static let lock = NSLock()
    private static let prefix = "craft.snapshot."
    private static var suiteName: String?

    static func configure(appGroup: String?) {
        lock.lock()
        defer { lock.unlock() }
        let trimmed = appGroup?.trimmingCharacters(in: .whitespacesAndNewlines)
        suiteName = (trimmed?.isEmpty == false) ? trimmed : nil
    }

    private static func defaults() -> UserDefaults {
        if let suiteName, let suite = UserDefaults(suiteName: suiteName) { return suite }
        return UserDefaults.standard
    }

    static func isValidName(_ name: String) -> Bool {
        !name.isEmpty && name.count <= 128 && !name.hasPrefix(".")
            && name.unicodeScalars.allSatisfy { $0.isASCII && (CharacterSet.alphanumerics.contains($0) || "-_.:".unicodeScalars.contains($0)) }
    }

    static func get(_ name: String) -> String? {
        guard isValidName(name) else { return nil }
        lock.lock()
        defer { lock.unlock() }
        return defaults().string(forKey: prefix + name)
    }

    @discardableResult static func set(_ name: String, json: String) -> Bool {
        guard isValidName(name) else { return false }
        guard (try? JSONSerialization.jsonObject(with: Data(json.utf8), options: [.fragmentsAllowed])) != nil else { return false }
        lock.lock()
        defer { lock.unlock() }
        defaults().set(json, forKey: prefix + name)
        return true
    }

    @discardableResult static func remove(_ name: String) -> Bool {
        guard isValidName(name) else { return false }
        lock.lock()
        defer { lock.unlock() }
        defaults().removeObject(forKey: prefix + name)
        return true
    }

    @discardableResult static func clear(keeping: Set<String> = []) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let store = defaults()
        for key in store.dictionaryRepresentation().keys where key.hasPrefix(prefix) {
            let name = String(key.dropFirst(prefix.count))
            if !keeping.contains(name) { store.removeObject(forKey: key) }
        }
        return true
    }

    static func keys() -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return defaults().dictionaryRepresentation().keys
            .filter { $0.hasPrefix(prefix) }
            .map { String($0.dropFirst(prefix.count)) }
            .sorted()
    }
}

/// The thread a window's JavaScript runs on, with a run loop for its timers and messages. A zig-js
/// context belongs to the thread that made it, so the context is made here and every call into it
/// runs here. AppKit keeps the main thread: a screen evaluates its bundle while the app is still
/// connecting to the window server, and a long render in JavaScript no longer stalls scrolling.
final class CraftMacScriptThread: Thread {
    private var loop: CFRunLoop!
    private let started = DispatchSemaphore(value: 0)
    override init() {
        super.init()
        name = "craft.script"; qualityOfService = .userInteractive
        // The main thread's size: a parser or a deep render recurses as far on this one.
        stackSize = 16 << 20
    }
    override func main() {
        loop = CFRunLoopGetCurrent()
        // A run loop with nothing to wait on returns at once; this source keeps it running until `stop`.
        var context = CFRunLoopSourceContext()
        CFRunLoopAddSource(loop, CFRunLoopSourceCreate(nil, 0, &context), .defaultMode)
        started.signal()
        CFRunLoopRun()
    }
    /// Starts the thread and returns once its run loop can take work.
    func begin() { start(); started.wait() }
    /// Runs `work` on this thread, after the work already asked for.
    func run(_ work: @escaping () -> Void) {
        CFRunLoopPerformBlock(loop, CFRunLoopMode.defaultMode.rawValue) { autoreleasepool(invoking: work) }
        CFRunLoopWakeUp(loop)
    }
    /// Runs `work` on this thread `seconds` from now, unless the returned timer is invalidated first.
    func after(_ seconds: Double, _ work: @escaping () -> Void) -> CFRunLoopTimer {
        let timer = CFRunLoopTimerCreateWithHandler(nil, CFAbsoluteTimeGetCurrent() + seconds, 0, 0, 0) { _ in autoreleasepool(invoking: work) }!
        CFRunLoopAddTimer(loop, timer, .defaultMode)
        return timer
    }
}

/// One zig-js context per STX window, on its own thread. No DOM and no browser view.
final class CraftMacRuntime {
    /// What this host offers a screen. `web` (tabs in a `<WebView>`) only in a build made with `webkit: true`.
    static var capabilities: [String] {
        var list = ["desktop", "toolbar", "popover", "fontPanel", "statusItem", "globalShortcuts", "navigation", "browser", "share", "fetch", "eventStream", "webSocket", "storage", "secureStorage", "secureStorageSetIfAbsent", "snapshots", "crypto", "clipboard", "dialog", "linking", "haptics", "animation", "animationTimeline", "power", "window", "preloadWindow", "renderSurface"]
        #if CRAFT_AUDIO
        list.append("audio")
        #endif
        #if CRAFT_NOTIFICATIONS
        list.append("notifications")
        #endif
        #if CRAFT_WEBKIT
        list.append("web")
        #endif
        #if CRAFT_UPDATER
        list.append("updater")
        #endif
        #if CRAFT_MAPS
        list.append("mapCamera")
        #endif
        return list
    }
    private static let instanceLock = NSLock()
    private static var nextInstanceId = 0
    private static func allocateInstanceId() -> Int {
        instanceLock.lock()
        defer { instanceLock.unlock() }
        nextInstanceId += 1
        return nextInstanceId
    }
    let instanceId: Int = CraftMacRuntime.allocateInstanceId()
    let route: String
    let routeURL: String?
    let network: CraftMacNetwork
    let headless: Bool
    let sessionTokenKey: String
    private let thread = CraftMacScriptThread()
    /// Decodes what the screen posts (`receive`), in the order it was posted, and keeps its network tasks.
    private let decoder = DispatchQueue(label: "craft.script.decode", qos: .userInteractive)
    private var tasks: [String: URLSessionTask] = [:]
    private let cancelLock = NSLock()
    private var pendingMainRequests: Set<String> = []
    private var webSockets: [String: URLSessionWebSocketTask] = [:]
    private lazy var wsSession = URLSession(configuration: .default)

    private func openWebSocket(id: String, urlStr: String) {
        guard let url = URL(string: urlStr) else { return }
        let task = wsSession.webSocketTask(with: url)
        webSockets[id] = task
        task.resume()
        thread.run { [weak self] in
            _ = self?.context?.evaluateScript("var w = __craftMacWS['\(id)']; if (w) { w.readyState = 1; if (w.onopen) w.onopen({}); }")
        }
        receiveWebSocket(id: id, task: task)
    }

    private func receiveWebSocket(id: String, task: URLSessionWebSocketTask) {
        task.receive { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(.string(let text)):
                if let encoded = try? JSONSerialization.data(withJSONObject: [text]),
                   let arr = String(data: encoded, encoding: .utf8) {
                    self.thread.run { [weak self] in
                        _ = self?.context?.evaluateScript("var w = __craftMacWS['\(id)']; if (w && w.onmessage) w.onmessage({ data: (\(arr))[0] });")
                    }
                }
                self.receiveWebSocket(id: id, task: task)
            case .failure:
                self.webSockets.removeValue(forKey: id)
                self.thread.run { [weak self] in
                    _ = self?.context?.evaluateScript("var w = __craftMacWS['\(id)']; if (w) { w.readyState = 3; if (w.onclose) w.onclose({}); }")
                }
            default:
                self.receiveWebSocket(id: id, task: task)
            }
        }
    }

    private func sendWebSocket(id: String, text: String) {
        webSockets[id]?.send(.string(text)) { _ in }
    }

    private func closeWebSocket(id: String) {
        webSockets.removeValue(forKey: id)?.cancel(with: .normalClosure, reason: nil)
    }
    // Script thread only: the context and what the screen asked of it.
    private var context: ZigJSContext?
    private var timers: [Int: CFRunLoopTimer] = [:]
    private var stopped = false
    // Main thread only.
    private(set) weak var scene: CraftMacScene?
    /// Thread-safe bridge to the attached renderer's RenderSurfaces registry (#578).
    private let renderSurfacesLock = NSLock()
    private weak var activeRenderSurfaces: CraftMacRenderSurfaces?
    private func currentRenderSurfaces() -> CraftMacRenderSurfaces? {
        renderSurfacesLock.lock(); defer { renderSurfacesLock.unlock() }
        return activeRenderSurfaces
    }
    /// What the screen drew or asked of AppKit before its window existed, done when it attaches.
    private var held: [() -> Void] = []
    /// The screen's first tree is in its views; `whenDrawn` work waits for it.
    private(set) var hasDrawn = false
    private var drawn: [() -> Void] = []
    private var disposed = false
    private var isDisposed: Bool {
        cancelLock.lock()
        defer { cancelLock.unlock() }
        return disposed
    }
    var errors: [String] = []
    let document = CraftNativeMutationDocument()

    /// Starts the screen's thread and makes its context there. `colorScheme` is the appearance the screen
    /// starts with, read by the caller: AppKit's appearance can only be asked on the main thread.
    init(route: String, params: [String: Any], routeURL: String? = nil, network: CraftMacNetwork, colorScheme: String, headless: Bool = false, sessionTokenKey: String = CraftMacApplication.shared.sessionTokenKey) {
        self.route = route
        self.routeURL = routeURL
        self.network = network
        self.headless = headless
        announcedColorScheme = colorScheme
        self.sessionTokenKey = sessionTokenKey
        thread.begin()
        thread.run { self.setUp(params: params, colorScheme: colorScheme) }
    }

    /// The appearance the screen was last told of. Main thread only.
    private var announcedColorScheme: String
    /// Tells the screen of a new appearance: it restyles its `dark:` classes and tells
    /// `craft.appearance.onChange`. AppKit also reports a change when an app is kept light or dark at
    /// launch, or contrast changes, and a screen redrew all of itself for the appearance it already had.
    func announce(colorScheme: String) {
        guard colorScheme != announcedColorScheme else { return }
        announcedColorScheme = colorScheme
        evaluate("__stxNativeBridge.colorScheme = '\(colorScheme)';")
        send("APPEARANCE", ["colorScheme": colorScheme])
    }

    private func setUp(params: [String: Any], colorScheme: String) {
        // zig-js's precise collector, not the default arena: an arena frees nothing until the
        // context goes, so a window open all day kept every object its screen ever made.
        // Without the JIT: its optimizer turns a screen's object and call code into runtime calls that
        // often exit back to the interpreter, which made the browser's first rows render ~15% slower.
        let created = ZJSGlobalContextCreateGarbageCollected(false)!
        defer { JSGlobalContextRelease(created) }
        let context = ZigJSContext(jsGlobalContextRef: created)!
        self.context = context
        // The bundle's parsed tree is kept between launches, in the app's own caches (entries are trusted,
        // so never a shared folder): a screen's next start skips parsing its bundle.
        if let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first {
            let directory = caches.appendingPathComponent(Bundle.main.bundleIdentifier ?? "dev.craft.native", isDirectory: true).appendingPathComponent("zig-js-scripts", isDirectory: true)
            _ = ZJSContextSetScriptCacheDirectory(created, directory.path)
        }
        context.exceptionHandler = { [weak self] _, value in
            let message = value?.objectForKeyedSubscript("message")?.toString() ?? "Native script failed"
            let stack = value?.objectForKeyedSubscript("stack")?.toString() ?? ""
            self?.report(message)
            fputs("[craft native] \(message)\n\(stack)\n", stderr)
        }
        // An NSString: bridging the text to a Swift String would copy it again on the screen's thread.
        let post: @convention(block) (NSString) -> Void = { [weak self] text in self?.receive(text) }
        // Under CRAFT_TRACE the screen's side of each post is timed too (`post`, below), from JavaScript.
        let tracePost: @convention(block) (Double, Double) -> Void = { bytes, start in
            CraftTrace.mark(String(format: "  post %.0f bytes (%.2f ms on the screen's thread)", bytes, CraftTrace.now() - start))
        }
        let now: @convention(block) () -> Double = { CraftTrace.now() }
        let schedule: @convention(block) (Int, Double) -> Void = { [weak self] id, delay in
            guard let self, !self.stopped else { return }
            self.timers[id] = self.thread.after(max(0, min(delay.isFinite ? delay : 0, 2_147_483_647)) / 1000) { [weak self] in
                guard let self, self.timers.removeValue(forKey: id) != nil, !self.stopped else { return }
                CraftTrace.span("js timer", atLeast: 1) {
                    self.context?.objectForKeyedSubscript("__craftNativeFireTimer")?.call(withArguments: [id])
                    self.context.map { ZJSContextRunMicrotasks($0) }
                }
            }
        }
        let cancel: @convention(block) (Int) -> Void = { [weak self] id in self?.timers.removeValue(forKey: id).map(CFRunLoopTimerInvalidate) }
        let log: @convention(block) (String, String) -> Void = { [weak self] level, text in
            if level == "error" { self?.report(text) }
            fputs("[stx \(level)] \(text)\n", stderr)
        }
        // The synchronous halves of craft.storage and craft.secureStorage
        // (getSync/setSync), which the stx runtime keeps when the host has them.
        // UserDefaults and the Keychain answer on any thread.
        let storageGet: @convention(block) (String) -> String? = { key in
            guard let value = UserDefaults.standard.object(forKey: "craft.native." + key) else { return nil }
            if let text = value as? String { return text }
            return (try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed])).flatMap { String(data: $0, encoding: .utf8) }
        }
        let storageSet: @convention(block) (String, String) -> Void = { key, json in UserDefaults.standard.set(json, forKey: "craft.native." + key) }
        let secureGet: @convention(block) (String) -> String? = { key in CraftMacKeychain.get(key) }
        let snapshotGet: @convention(block) (String) -> String? = { name in CraftMacSnapshots.get(name) }
        let snapshotSet: @convention(block) (String, String) -> Bool = { name, json in CraftMacSnapshots.set(name, json: json) }
        let snapshotRemove: @convention(block) (String) -> Bool = { name in CraftMacSnapshots.remove(name) }
        let snapshotClear: @convention(block) ([String]) -> Bool = { keep in CraftMacSnapshots.clear(keeping: Set(keep)) }
        let snapshotKeys: @convention(block) () -> [String] = { CraftMacSnapshots.keys() }
        // craft.updater: the status is read in place; a check, an install or a relaunch is asked of
        // the main thread and answered through `updaterAnswer`.
        let updaterStatus: @convention(block) () -> String = { Self.json(CraftMacApplication.shared.updaterStatus()) }
        let updaterCall: @convention(block) (String, Int) -> Void = { [weak self] method, call in
            DispatchQueue.main.async {
                CraftMacApplication.shared.updater(method) { status, failure in self?.updaterAnswer(call, status, failure) }
            }
        }
        context.setObject(updaterStatus, forKeyedSubscript: "craftNativeUpdaterStatus" as NSString)
        context.setObject(updaterCall, forKeyedSubscript: "craftNativeUpdater" as NSString)
        let fontPanelCall: @convention(block) (String, String, Int) -> Void = { [weak self] method, optionsJSON, callId in
            guard let self else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.whenAttached { [weak self] in
                    guard let self else { return }
                    let parsed = (try? JSONSerialization.jsonObject(with: Data(optionsJSON.utf8))) as? [String: Any] ?? [:]
                    switch method {
                    case "open":
                        let family = (parsed["family"] as? String) ?? (parsed["fontFamily"] as? String)
                        let size = (parsed["size"] as? NSNumber).map { CGFloat($0.doubleValue) }
                        let weight = parsed["weight"] ?? parsed["fontWeight"]
                        let result = CraftMacFontPanelCoordinator.shared.open(
                            family: family,
                            size: size,
                            weight: weight,
                            token: ObjectIdentifier(self),
                            orderFront: true
                        ) { [weak self] payload in
                            self?.fontPanelChanged(payload)
                        }
                        self.fontPanelAnswer(callId, result, nil)
                    case "close":
                        CraftMacFontPanelCoordinator.shared.close(token: ObjectIdentifier(self))
                        self.fontPanelAnswer(callId, ["closed": true], nil)
                    default:
                        self.fontPanelAnswer(callId, NSNull(), "Unsupported fontPanel method: \(method)")
                    }
                }
            }
        }
        context.setObject(fontPanelCall, forKeyedSubscript: "craftNativeFontPanel" as NSString)
        context.setObject(storageGet, forKeyedSubscript: "craftNativeStorageGet" as NSString)
        context.setObject(storageSet, forKeyedSubscript: "craftNativeStorageSet" as NSString)
        let wsOpen: @convention(block) (String, String) -> Void = { [weak self] id, urlStr in self?.openWebSocket(id: id, urlStr: urlStr) }
        let wsSend: @convention(block) (String, String) -> Void = { [weak self] id, text in self?.sendWebSocket(id: id, text: text) }
        let wsClose: @convention(block) (String) -> Void = { [weak self] id in self?.closeWebSocket(id: id) }
        context.setObject(wsOpen, forKeyedSubscript: "craftMacOpenWS" as NSString)
        context.setObject(wsSend, forKeyedSubscript: "craftMacSendWS" as NSString)
        context.setObject(wsClose, forKeyedSubscript: "craftMacCloseWS" as NSString)
        context.setObject(secureGet, forKeyedSubscript: "craftNativeSecureGet" as NSString)
        context.setObject(snapshotGet, forKeyedSubscript: "craftNativeSnapshotGet" as NSString)
        context.setObject(snapshotSet, forKeyedSubscript: "craftNativeSnapshotSet" as NSString)
        context.setObject(snapshotRemove, forKeyedSubscript: "craftNativeSnapshotRemove" as NSString)
        context.setObject(snapshotClear, forKeyedSubscript: "craftNativeSnapshotClear" as NSString)
        context.setObject(snapshotKeys, forKeyedSubscript: "craftNativeSnapshotKeys" as NSString)
        // `craft.renderSurface.present(surface, pixels, width, height)` & `presentRegion` (#578):
        // copies 0xAARRGGBB Uint32Array words directly out of the ZigJS typed array buffer without JSON serialization.
        let presentSurface: @convention(block) (ZigJSValue, ZigJSValue, ZigJSValue, ZigJSValue) -> Any = { [weak self] name, pixels, width, height in
            guard let context = ZigJSContext.current() else { return false }
            func raise(_ code: String, _ message: String) -> Any {
                let error = ZigJSValue(newErrorFromMessage: "\(code): \(message)", in: context)
                error?.setValue(code, forProperty: "code")
                context.exception = error
                return NSNull()
            }
            func typeError(_ message: String) -> Any {
                context.exception = context.objectForKeyedSubscript("TypeError")?.construct(withArguments: [message])
                return NSNull()
            }
            guard name.isString, let key = name.toString(), !key.isEmpty else { return typeError("renderSurface.present needs a surface name") }
            let side = Double(CraftMacRenderSurfaceView.maximumSide)
            guard width.isNumber, height.isNumber else { return typeError("renderSurface.present needs a width and a height") }
            let w = width.toDouble(), h = height.toDouble()
            guard w.isFinite, h.isFinite, w >= 1, h >= 1, w <= side, h <= side, w.rounded() == w, h.rounded() == h else {
                return typeError("renderSurface.present needs a whole width and height from 1 to 8192")
            }
            let ctx = context.jsGlobalContextRef
            var exception: JSValueRef?
            guard JSValueGetTypedArrayType(ctx, pixels.jsValueRef, &exception) == kJSTypedArrayTypeUint32Array,
                  let array = JSValueToObject(ctx, pixels.jsValueRef, &exception) else {
                return typeError("renderSurface.present needs a Uint32Array of 0xAARRGGBB words")
            }
            let count = JSObjectGetTypedArrayLength(ctx, array, &exception)
            guard count >= Int(w) * Int(h) else {
                return typeError("renderSurface.present was given \(count) words; \(Int(w)) by \(Int(h)) needs \(Int(w) * Int(h))")
            }
            guard let surface = self?.currentRenderSurfaces()?.view(key) else {
                return raise("NOT_FOUND", "No RenderSurface named \(key) on this screen")
            }
            guard let buffer = JSObjectGetTypedArrayBytesPtr(ctx, array, &exception) else {
                return typeError("renderSurface.present could not read its pixels")
            }
            let offset = JSObjectGetTypedArrayByteOffset(ctx, array, &exception)
            return surface.submit(.init(words: Data(bytes: buffer.advanced(by: offset), count: Int(w) * Int(h) * 4), width: Int(w), height: Int(h)))
        }
        let presentSurfaceRegion: @convention(block) (ZigJSValue, ZigJSValue, ZigJSValue, ZigJSValue, ZigJSValue, ZigJSValue) -> Any = { [weak self] name, pixels, xVal, yVal, width, height in
            guard let context = ZigJSContext.current() else { return false }
            func raise(_ code: String, _ message: String) -> Any {
                let error = ZigJSValue(newErrorFromMessage: "\(code): \(message)", in: context)
                error?.setValue(code, forProperty: "code")
                context.exception = error
                return NSNull()
            }
            func typeError(_ message: String) -> Any {
                context.exception = context.objectForKeyedSubscript("TypeError")?.construct(withArguments: [message])
                return NSNull()
            }
            guard name.isString, let key = name.toString(), !key.isEmpty else { return typeError("renderSurface.presentRegion needs a surface name") }
            guard xVal.isNumber, yVal.isNumber, width.isNumber, height.isNumber else { return typeError("renderSurface.presentRegion needs x, y, width, and height") }
            let x = xVal.toDouble(), y = yVal.toDouble(), w = width.toDouble(), h = height.toDouble()
            let side = Double(CraftMacRenderSurfaceView.maximumSide)
            guard x.isFinite, y.isFinite, w.isFinite, h.isFinite, x >= 0, y >= 0, w >= 1, h >= 1, w <= side, h <= side,
                  x.rounded() == x, y.rounded() == y, w.rounded() == w, h.rounded() == h else {
                return typeError("renderSurface.presentRegion bounds must be valid non-negative integers")
            }
            let ctx = context.jsGlobalContextRef
            var exception: JSValueRef?
            guard JSValueGetTypedArrayType(ctx, pixels.jsValueRef, &exception) == kJSTypedArrayTypeUint32Array,
                  let array = JSValueToObject(ctx, pixels.jsValueRef, &exception) else {
                return typeError("renderSurface.presentRegion needs a Uint32Array of 0xAARRGGBB words")
            }
            let count = JSObjectGetTypedArrayLength(ctx, array, &exception)
            guard count >= Int(w) * Int(h) else {
                return typeError("renderSurface.presentRegion was given \(count) words; \(Int(w)) by \(Int(h)) needs \(Int(w) * Int(h))")
            }
            guard let surface = self?.currentRenderSurfaces()?.view(key) else {
                return raise("NOT_FOUND", "No RenderSurface named \(key) on this screen")
            }
            guard let buffer = JSObjectGetTypedArrayBytesPtr(ctx, array, &exception) else {
                return typeError("renderSurface.presentRegion could not read its pixels")
            }
            let offset = JSObjectGetTypedArrayByteOffset(ctx, array, &exception)
            return surface.submitRegion(Data(bytes: buffer.advanced(by: offset), count: Int(w) * Int(h) * 4), x: Int(x), y: Int(y), width: Int(w), height: Int(h))
        }
        context.setObject(presentSurface, forKeyedSubscript: "craftNativeRenderSurfacePresent" as NSString)
        context.setObject(presentSurfaceRegion, forKeyedSubscript: "craftNativeRenderSurfacePresentRegion" as NSString)
        context.setObject(post, forKeyedSubscript: "craftNativePostMessage" as NSString)
        if CraftTrace.enabled {
            context.setObject(tracePost, forKeyedSubscript: "craftNativeTracePost" as NSString)
            context.setObject(now, forKeyedSubscript: "craftNativeNow" as NSString)
        }
        context.setObject(schedule, forKeyedSubscript: "craftNativeScheduleTimer" as NSString)
        context.setObject(cancel, forKeyedSubscript: "craftNativeCancelTimer" as NSString)
        context.setObject(log, forKeyedSubscript: "craftNativeLog" as NSString)
        context.setObject(route, forKeyedSubscript: "__stxNativeRoute" as NSString)
        context.setObject(params, forKeyedSubscript: "__stxNativeParams" as NSString)
        let info = Bundle.main.infoDictionary ?? [:]
        var bridge: [String: Any] = [
            "platform": "macos", "mutationProtocolVersion": 1, "capabilityProtocolVersion": 1,
            "capabilityTimeoutMs": 30_000, "capabilities": Self.capabilities,
            "sessionTokenKey": sessionTokenKey,
            "initialAppState": "active", "colorScheme": colorScheme,
            "appURL": network.base.absoluteString, "appVersion": info["CFBundleShortVersionString"] as? String ?? "", "appBuild": info["CFBundleVersion"] as? String ?? ""
        ]
        if let routeURL, !routeURL.isEmpty { bridge["routeURL"] = routeURL }
        let bridgeJSON = String(data: try! JSONSerialization.data(withJSONObject: bridge), encoding: .utf8)!
        context.evaluateScript("""
        globalThis.__stxNativeCallback = null;
        globalThis.__stxNativeBridge = \(bridgeJSON);
        __stxNativeBridge.postMessage = typeof craftNativeTracePost === 'function'
            ? function(text) { var start = craftNativeNow(); craftNativePostMessage(text); craftNativeTracePost(text.length, start); }
            : function(text) { craftNativePostMessage(text); };
        __stxNativeBridge.onMessage = function(callback) { globalThis.__stxNativeCallback = callback; };
        globalThis.craft = globalThis.craft || {};
        craft.renderSurface = {
            present: function(surface, pixels, width, height) { return craftNativeRenderSurfacePresent(surface, pixels, width, height); },
            presentRegion: function(surface, pixels, x, y, width, height) { return craftNativeRenderSurfacePresentRegion(surface, pixels, x, y, width, height); }
        };
        craft.storage = {
            getSync: function(key) { var raw = craftNativeStorageGet(String(key)); if (raw === null || raw === undefined) return null; try { return JSON.parse(raw); } catch (e) { return raw; } },
            setSync: function(key, value) { craftNativeStorageSet(String(key), JSON.stringify(value === undefined ? null : value)); }
        };
        craft.secureStorage = { getSync: function(key) { var value = craftNativeSecureGet(String(key)); return value === null || value === undefined ? null : value; } };
        globalThis.__craftMacWS = {};
        globalThis.WebSocket = function(url) {
            var id = 'ws-' + Math.random().toString(36).slice(2);
            var self = this;
            this.readyState = 0;
            this.send = function(data) { craftMacSendWS(id, String(data)); };
            this.close = function() { self.readyState = 3; delete __craftMacWS[id]; craftMacCloseWS(id); };
            __craftMacWS[id] = self;
            craftMacOpenWS(id, String(url));
        };
        globalThis.WebSocket.OPEN = 1;
        craft.snapshots = {
            get: function(name) { var raw = craftNativeSnapshotGet(String(name)); if (raw === null || raw === undefined) return null; try { return JSON.parse(raw); } catch (e) { return null; } },
            set: function(name, value) {
                var encoded = JSON.stringify(value === undefined ? null : value);
                if (encoded === undefined) return Promise.reject(new TypeError('craft.snapshots.set value is not JSON'));
                return craftNativeSnapshotSet(String(name), encoded) ? Promise.resolve() : Promise.reject(new Error('craft.snapshots.set could not write ' + name));
            },
            remove: function(name) {
                return craftNativeSnapshotRemove(String(name)) ? Promise.resolve() : Promise.reject(new Error('craft.snapshots.remove could not remove ' + name));
            },
            clear: function(keep) {
                var names = Array.isArray(keep) ? keep.map(String) : [];
                return craftNativeSnapshotClear(names) ? Promise.resolve() : Promise.reject(new Error('craft.snapshots.clear failed'));
            },
            keys: function() { return craftNativeSnapshotKeys(); }
        };
        craft.updater = (function() {
            var listeners = [], calls = {}, sequence = 0;
            function read(text) { try { return JSON.parse(text); } catch (e) { return null; } }
            globalThis.__craftUpdaterChanged = function(text) {
                var status = read(text); if (!status) return;
                listeners.slice().forEach(function(listener) { try { listener(status); } catch (e) { console.error(String(e)); } });
            };
            globalThis.__craftUpdaterAnswer = function(id, text, failure) {
                var call = calls[id]; if (!call) return; delete calls[id];
                if (typeof failure === 'string') call.reject(new Error(failure)); else call.resolve(read(text));
            };
            function ask(method) {
                return new Promise(function(resolve, reject) { var id = ++sequence; calls[id] = { resolve: resolve, reject: reject }; craftNativeUpdater(method, id); });
            }
            return {
                status: function() { return read(craftNativeUpdaterStatus()); },
                check: function() { return ask('check'); },
                install: function() { return ask('install'); },
                relaunch: function() { return ask('relaunch').then(function() {}); },
                onChange: function(callback) {
                    listeners.push(callback);
                    return function() { var index = listeners.indexOf(callback); if (index >= 0) listeners.splice(index, 1); };
                }
            };
        })();
        craft.cardScanner = {
            isSupported: function() {
                return Promise.resolve({ supported: false, fields: [], supportsBackSideCvc: false, reason: 'UNSUPPORTED_PLATFORM' });
            },
            scan: function(options) {
                var opts = options && typeof options === 'object' ? options : {};
                if (opts.captureCvc !== undefined && typeof opts.captureCvc !== 'boolean') {
                    var argErr = new Error('captureCvc must be a boolean'); argErr.code = 'INVALID_ARGUMENT'; return Promise.reject(argErr);
                }
                if (opts.allowManualFallback !== undefined && typeof opts.allowManualFallback !== 'boolean') {
                    var argErr2 = new Error('allowManualFallback must be a boolean'); argErr2.code = 'INVALID_ARGUMENT'; return Promise.reject(argErr2);
                }
                if (opts.signal && opts.signal.aborted) {
                    var cancelErr = new Error('Card scan cancelled'); cancelErr.code = 'CANCELLED'; return Promise.reject(cancelErr);
                }
                var err = new Error('Native camera card scanning is not supported on macOS');
                err.code = 'UNAVAILABLE';
                return Promise.reject(err);
            }
        };
        craft.fontPanel = (function() {
            var listeners = [], calls = {}, sequence = 0;
            function read(text) { try { return JSON.parse(text); } catch (e) { return null; } }
            globalThis.__craftFontPanelChanged = function(text) {
                var font = read(text); if (!font) return;
                listeners.slice().forEach(function(listener) { try { listener(font); } catch (e) { console.error(String(e)); } });
            };
            globalThis.__craftFontPanelAnswer = function(id, text, failure) {
                var call = calls[id]; if (!call) return; delete calls[id];
                if (typeof failure === 'string') call.reject(new Error(failure)); else call.resolve(read(text));
            };
            return {
                open: function(options) {
                    var payload = JSON.stringify(options && typeof options === 'object' ? options : {});
                    return new Promise(function(resolve, reject) { var id = ++sequence; calls[id] = { resolve: resolve, reject: reject }; craftNativeFontPanel('open', payload, id); });
                },
                close: function() {
                    return new Promise(function(resolve, reject) { var id = ++sequence; calls[id] = { resolve: resolve, reject: reject }; craftNativeFontPanel('close', '{}', id); });
                },
                onChange: function(callback) {
                    if (typeof callback !== 'function') return function() {};
                    listeners.push(callback);
                    return function() { var index = listeners.indexOf(callback); if (index >= 0) listeners.splice(index, 1); };
                }
            };
        })();
        globalThis.console = {};
        ['log','info','warn','error','debug'].forEach(function(level) {
            console[level] = function() { craftNativeLog(level, Array.from(arguments).map(String).join(' ')); };
        });
        (function() {
            var timers = new Map(), sequence = 0;
            globalThis.setTimeout = function(callback, delay) {
                var args = Array.prototype.slice.call(arguments, 2), id = ++sequence;
                timers.set(id, function() { if (typeof callback === 'function') callback.apply(undefined, args); });
                craftNativeScheduleTimer(id, Number(delay) || 0); return id;
            };
            globalThis.clearTimeout = function(id) { if (timers.delete(id)) craftNativeCancelTimer(id); };
            globalThis.__craftNativeFireTimer = function(id) {
                var callback = timers.get(id); if (!callback) return; timers.delete(id); callback();
            };
            var intervals = new Map();
            globalThis.setInterval = function(callback, delay) {
                var id = ++sequence, args = Array.prototype.slice.call(arguments, 2);
                function tick() { if (!intervals.has(id)) return; intervals.set(id, setTimeout(tick, Math.max(1, Number(delay) || 0))); callback.apply(undefined,args); }
                intervals.set(id, setTimeout(tick, Math.max(1, Number(delay) || 0))); return id;
            };
            globalThis.clearInterval = function(id) { clearTimeout(intervals.get(id)); intervals.delete(id); };
            if (typeof globalThis.requestAnimationFrame !== 'function') {
                globalThis.requestAnimationFrame = function(callback) {
                    return setTimeout(function() { if (typeof callback === 'function') callback(Date.now()); }, 16);
                };
                globalThis.cancelAnimationFrame = function(id) { clearTimeout(id); };
            }
        })();
        """)
    }

    /// Evaluates the screen's bundle on its thread, knowing the window's content size first: `md:`/`lg:`
    /// classes and `matchMedia` are right on the first frame, before the window exists.
    func load(_ bundle: String, viewport: CGSize) {
        load(scripts: [bundle], viewport: viewport)
    }

    /// Evaluates one or more scripts in order (e.g. a shared runtime prelude followed by a route bundle).
    func load(scripts: [String], viewport: CGSize) {
        thread.run {
            guard let context = self.context else { return }
            context.evaluateScript("__stxNativeBridge.viewportWidth = \(Double(viewport.width)); __stxNativeBridge.viewportHeight = \(Double(viewport.height));")
            self.startProfileIfAsked()
            CraftTrace.span("bundle evaluated") {
                for script in scripts where !script.isEmpty { context.evaluateScript(script) }
                ZJSContextRunMicrotasks(context)
            }
        }
    }

    /// Evaluates `script` in the screen's context, after the messages already sent to it.
    func evaluate(_ script: String) { thread.run { _ = self.context?.evaluateScript(script) } }

    /// A script error, kept for the test driver's snapshot, which reads it on the main thread.
    private func report(_ message: String) { DispatchQueue.main.async { self.errors.append(message) } }

    /// Detaches this runtime from its scene synchronously on the main thread
    /// before another screen takes over, so queued `held` work or late main-queue
    /// deliveries from this screen cannot mutate the replacement renderer (#673).
    func detachScene() {
        self.drawingScene?.renderer.finishActiveAnimation()
        renderSurfacesLock.lock(); activeRenderSurfaces = nil; renderSurfacesLock.unlock()
        self.scene = nil
        self.held.removeAll()
        self.drawn.removeAll()
    }

    /// The screen's window exists: what the screen drew before it is drawn now, into its views.
    func attach(_ scene: CraftMacScene) {
        guard !isDisposed, scene.runtime === self else { held.removeAll(); return }
        self.scene = scene
        renderSurfacesLock.lock(); activeRenderSurfaces = scene.renderer.renderSurfaces; renderSurfacesLock.unlock()
        let waiting = held; held.removeAll()
        for work in waiting {
            guard !isDisposed, self.scene === scene, scene.runtime === self else { break }
            work()
        }
    }
    /// On the main thread: `work` once the screen's first tree is drawn (now, if it is).
    func whenDrawn(_ work: @escaping () -> Void) {
        guard !isDisposed else { return }
        if hasDrawn { work() } else { drawn.append(work) }
    }
    /// On the main thread: `work` now if the window exists (or this runtime is headless), else when it attaches.
    private func whenAttached(_ work: @escaping () -> Void) {
        guard !isDisposed else { return }
        if headless { work(); return }
        if let scene {
            guard scene.runtime === self else { return }
            work()
        } else {
            held.append { [weak self] in
                guard let self, !self.isDisposed, self.drawingScene != nil else { return }
                work()
            }
        }
    }

    /// The scene while this runtime is still the screen it shows. Prevents a replaced
    /// screen from drawing into or driving Map/renderer calls on the next screen (#673).
    private var drawingScene: CraftMacScene? { scene.flatMap { $0.runtime === self ? $0 : nil } }

    /// `CRAFT_JS_PROFILE=<file>`: sample this screen's JavaScript from the moment its bundle loads,
    /// for `CRAFT_JS_PROFILE_MS` milliseconds (5000, every `CRAFT_JS_PROFILE_INTERVAL_US`, 1000),
    /// and write it as Chrome's `.cpuprofile` (DevTools and speedscope open it). A window other
    /// than Main writes beside it, its route in the name.
    private func startProfileIfAsked() {
        #if !(DEBUG || CRAFT_TEST_DRIVER)
        if Bundle.main.url(forResource: "craft-app", withExtension: "json") != nil { return }
        #endif
        let env = ProcessInfo.processInfo.environment
        guard let path = env["CRAFT_JS_PROFILE"], !path.isEmpty, let ref = context?.jsGlobalContextRef else { return }
        guard ZJSContextStartCPUProfile(ref, UInt32(env["CRAFT_JS_PROFILE_INTERVAL_US"] ?? "") ?? 0) else { return }
        let seconds = (Double(env["CRAFT_JS_PROFILE_MS"] ?? "") ?? 5000) / 1000
        _ = thread.after(seconds) { [weak self] in self?.writeProfile(to: path) }
    }

    private func writeProfile(to path: String) {
        guard !stopped, let ref = context?.jsGlobalContextRef, let json = ZJSContextStopCPUProfile(ref) else { return }
        defer { JSStringRelease(json) }
        let size = JSStringGetMaximumUTF8CStringSize(json)
        var bytes = [CChar](repeating: 0, count: size)
        JSStringGetUTF8CString(json, &bytes, size)
        let url = URL(fileURLWithPath: path)
        let target = route == "Main" ? url : url.deletingPathExtension().appendingPathExtension("\(route).cpuprofile")
        do {
            try String(cString: bytes).write(to: target, atomically: true, encoding: .utf8)
            fputs("[craft] JavaScript profile written to \(target.path)\n", stderr)
        }
        catch { fputs("[craft] could not write the JavaScript profile to \(target.path): \(error)\n", stderr) }
    }

    /// Unmounts the screen and stops its thread. Waits (a little) for the unmount, as a quit would.
    func dispose() {
        cancelLock.lock()
        if disposed { cancelLock.unlock(); return }
        disposed = true
        pendingMainRequests.removeAll()
        cancelLock.unlock()
        let tearDownMain = {
            CraftMacFontPanelCoordinator.shared.close(token: ObjectIdentifier(self))
            #if CRAFT_WEBKIT
            CraftMacWebTabs.shared.closeAll(owner: self)
            #endif
            #if CRAFT_AUDIO
            CraftMacAudio.shared.stopAll(owner: self, fadeOut: 0)
            #endif
            self.detachScene()
        }
        if Thread.isMainThread { tearDownMain() } else { DispatchQueue.main.async(execute: tearDownMain) }
        network.cancelStreams(owner: self)
        decoder.async { self.tasks.values.forEach { $0.cancel() }; self.tasks.removeAll() }
        let done = DispatchSemaphore(value: 0)
        thread.run {
            self.context?.objectForKeyedSubscript("__stxNativeUnmount")?.call(withArguments: [])
            self.stopped = true
            self.timers.values.forEach(CFRunLoopTimerInvalidate); self.timers.removeAll()
            // Released on the thread that made it.
            self.context = nil
            done.signal()
            CFRunLoopStop(CFRunLoopGetCurrent())
        }
        _ = done.wait(timeout: .now() + 2)
    }

    /// A message for the screen, from any thread: delivered on its thread, in the order sent.
    func send(_ type: String, _ payload: [String: Any], correlation: String? = nil) {
        var message: [String: Any] = ["id": UUID().uuidString, "type": type, "timestamp": Date().timeIntervalSince1970 * 1000, "source": "native", "payload": payload]
        if let correlation { message["correlationId"] = correlation }
        guard let bytes = try? JSONSerialization.data(withJSONObject: message), let text = String(data: bytes, encoding: .utf8) else { return }
        thread.run { [weak self] in
            guard let self, !self.stopped, let context = self.context else { return }
            CraftTrace.span("js \(type)", atLeast: 1) {
                context.objectForKeyedSubscript("__stxNativeCallback")?.call(withArguments: [text])
                ZJSContextRunMicrotasks(context)
            }
        }
    }

    static func json(_ value: Any) -> String {
        (try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed])).flatMap { String(data: $0, encoding: .utf8) } ?? "null"
    }

    /// The answer to a `craft.updater` call made by this screen: its promise settles on the screen's thread.
    private func updaterAnswer(_ call: Int, _ status: Any, _ failure: String?) {
        let text = Self.json(status)
        thread.run { [weak self] in
            guard let self, !self.stopped, let context = self.context else { return }
            context.objectForKeyedSubscript("__craftUpdaterAnswer")?.call(withArguments: [call, text, failure ?? NSNull()] as [Any])
            ZJSContextRunMicrotasks(context)
        }
    }

    /// The updater's state or progress changed: `craft.updater.onChange` hears it in this screen, and
    /// the screen's own listeners hear `craftUpdaterChange`, as they hear every desktop event.
    func updaterChanged(_ status: [String: Any]) {
        let text = Self.json(status)
        thread.run { [weak self] in
            guard let self, !self.stopped, let context = self.context else { return }
            context.objectForKeyedSubscript("__craftUpdaterChanged")?.call(withArguments: [text])
            ZJSContextRunMicrotasks(context)
        }
        send("CRAFT_EVENT", ["event": "craftUpdaterChange", "detail": status])
    }

    private func fontPanelAnswer(_ call: Int, _ result: Any, _ failure: String?) {
        let text = Self.json(result)
        thread.run { [weak self] in
            guard let self, !self.stopped, let context = self.context else { return }
            context.objectForKeyedSubscript("__craftFontPanelAnswer")?.call(withArguments: [call, text, failure ?? NSNull()] as [Any])
            ZJSContextRunMicrotasks(context)
        }
    }

    func fontPanelChanged(_ payload: [String: Any]) {
        let text = Self.json(payload)
        thread.run { [weak self] in
            guard let self, !self.stopped, let context = self.context else { return }
            context.objectForKeyedSubscript("__craftFontPanelChanged")?.call(withArguments: [text])
            ZJSContextRunMicrotasks(context)
        }
        send("CRAFT_EVENT", ["event": "craft:fontPanel:change", "detail": payload])
    }

    func event(_ id: String?, payload: [String: Any] = [:]) {
        guard let id, !id.isEmpty else { return }
        send("EVENT", ["handlerId": id, "nativeEvent": payload])
    }

    /// A message from the screen, on its thread: handed to a queue of its own to decode, so the screen's
    /// post returns at once. Decoding a batch of a few hundred operations took the screen's thread several
    /// milliseconds per post, inside the screen's render.
    private func receive(_ text: NSString) {
        decoder.async { [weak self] in self?.decode(text) }
    }

    /// Decodes the screen's messages in order. Network requests start and storage answers here; whatever
    /// draws or needs AppKit goes to the main thread.
    private func decode(_ text: NSString) {
        guard !isDisposed else { return }
        guard let message = CraftTrace.span("  decode \(text.length) chars", atLeast: 1, {
            text.data(using: String.Encoding.utf8.rawValue).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        }) else { return }
        let payload = message["payload"] as? [String: Any] ?? [:]
        switch message["type"] as? String {
        case "RENDER", "MUTATE", "ANIMATE_NEXT":
            if !headless { DispatchQueue.main.async { [weak self] in self?.whenAttached { self?.handle(message) } } }
        case "NAVIGATE", "NAVIGATE_REPLACE", "NAVIGATE_OPEN", "NAVIGATE_BACK", "NAVIGATE_POP_TO_ROOT", "NAVIGATION_SET_OPTIONS":
            let messageType = message["type"] as? String ?? ""
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.whenAttached { [weak self] in
                    guard let self, !self.isDisposed, let activeScene = self.scene, activeScene.runtime === self else { return }
                    CraftMacApplication.shared.handleNavigationMessage(messageType, payload: payload, scene: activeScene)
                }
            }
        case "API_REQUEST":
            guard let id = message["id"] as? String else { return }
            guard payload["version"] as? Int == 1 else { fail(id, "UNSUPPORTED_VERSION", "Native capability version must be 1"); return }
            let module = payload["module"] as? String ?? "", method = payload["method"] as? String ?? "", args = payload["args"] as? [Any] ?? []
            switch module {
            case "Network": fetch(id, method, args)
            case "Storage", "SecureStorage", "Snapshots": store(id, module, method, args)
            case "Crypto":
                if method == "randomUUID" { answer(id, UUID().uuidString.lowercased()) }
                else { fail(id, "UNSUPPORTED_METHOD", method) }
            default:
                cancelLock.lock()
                guard !disposed else { cancelLock.unlock(); return }
                pendingMainRequests.insert(id)
                cancelLock.unlock()
                DispatchQueue.main.async { [weak self] in self?.whenAttached { self?.perform(id, module, method, args) } }
            }
        case "API_CANCEL":
            if let id = payload["requestId"] as? String {
                cancelLock.lock()
                pendingMainRequests.remove(id)
                cancelLock.unlock()
                tasks.removeValue(forKey: id)?.cancel()
                network.cancelRequest(id, owner: self)
            }
        default: break
        }
    }

    /// A tree or a batch, on the main thread.
    private func handle(_ message: [String: Any]) {
        guard !isDisposed, scene?.runtime === self else { return }
        let payload = message["payload"] as? [String: Any] ?? [:]
        switch message["type"] as? String {
        case "ANIMATE_NEXT":
            drawingScene?.renderer.beginAnimatedChange(payload)
        case "RENDER":
            guard let tree = payload["document"] as? [String: Any] else { return }
            CraftTrace.span("  native RENDER") {
                document.replace(with: tree)
                drawingScene?.renderer.render(tree, versionOf: document.nodeVersion)
            }
            if !hasDrawn { hasDrawn = true; let waiting = drawn; drawn.removeAll(); waiting.forEach { $0() } }
        case "MUTATE":
            do { try CraftTrace.span("  native MUTATE \((payload["operations"] as? [Any])?.count ?? 0)", atLeast: 1) {
                let result = try document.apply(payload)
                // Drawn where it changed; the whole tree only when the batch reshaped it.
                if result.requiresFullRender || drawingScene?.renderer.update(
                    result.affectedNodeIds,
                    parentOf: document.parentId(of:),
                    node: document.node,
                    versionOf: document.nodeVersion,
                    childIdsOf: document.childIds(of:),
                    shallowNode: document.shallowNode
                ) != true,
                   let tree = result.document { drawingScene?.renderer.render(tree, versionOf: document.nodeVersion) }
                send("MUTATION_ACK", ["version": 1, "batchId": result.batchId, "revision": result.revision])
            } } catch let error as CraftNativeMutationFailure {
                send("MUTATION_ERROR", ["version": 1, "batchId": payload["batchId"] ?? "", "code": error.code, "message": error.message])
            } catch { errors.append(error.localizedDescription) }
        default: break
        }
    }

    /// `craft.session.onChange`: the sign-in token moved, in any window.
    private func sessionChanged(_ key: String, token: String?, previous: String?) {
        guard key == sessionTokenKey, token != previous else { return }
        DispatchQueue.main.async {
            for runtime in CraftMacApplication.shared.allRuntimes {
                runtime.send("SESSION_CHANGED", ["key": key, "token": token ?? NSNull(), "previous": previous ?? NSNull()])
            }
        }
    }

    /// An answer to the screen's request `id`, from any thread.
    func answer(_ id: String, _ value: Any = NSNull()) {
        decoder.async { self.tasks.removeValue(forKey: id) }
        send("API_RESPONSE", ["version": 1, "requestId": id, "data": value], correlation: id)
    }
    func fail(_ id: String, _ code: String, _ message: String) {
        decoder.async { self.tasks.removeValue(forKey: id) }
        send("API_ERROR", ["version": 1, "requestId": id, "code": code, "message": message], correlation: id)
    }

    /// `Network` requests, on the decoding queue, which keeps their tasks: a request leaves as soon as it is
    /// posted, even while the screen goes on rendering. Their answers come back on the network's own queue.
    private func fetch(_ id: String, _ method: String, _ args: [Any]) {
        let options = args.first as? [String: Any] ?? [:]
        if method == "cancelStream" { network.cancelStream(args.first as? String ?? "", owner: self); answer(id); return }
        guard let request = network.request(options) else { fail(id, "INVALID_ARGUMENT", "Network.fetch requires an HTTP URL"); return }
        if method == "stream" {
            tasks[id] = network.stream(request, id: options["id"] as? String ?? id, owner: self, requestId: id)
            return
        }
        guard method == "fetch" else { fail(id, "UNSUPPORTED_METHOD", method); return }
        tasks[id] = network.fetch(request, owner: self, requestId: id)
    }

    /// `Storage`, `SecureStorage`, and `Snapshots`, on the decoding queue: UserDefaults and the Keychain answer on any thread.
    private func store(_ id: String, _ module: String, _ method: String, _ args: [Any]) {
        switch module {
        case "SecureStorage":
            if method == "clear" {
                let previous = CraftMacKeychain.get(sessionTokenKey)
                guard CraftMacKeychain.remove(nil) else { fail(id, "SECURE_STORAGE_ERROR", "Secure storage could not be cleared"); return }
                sessionChanged(sessionTokenKey, token: nil, previous: previous)
                answer(id, true)
                return
            }
            guard let key = args.first as? String, !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                fail(id, "INVALID_ARGUMENT", "Secure storage needs a non-empty key")
                return
            }
            switch method {
            case "get": answer(id, CraftMacKeychain.get(key) ?? NSNull())
            case "set":
                guard args.count == 2, let value = args[1] as? String else { fail(id, "INVALID_ARGUMENT", "SecureStorage.set needs a key and string value"); return }
                let previous = key == sessionTokenKey ? CraftMacKeychain.get(key) : nil
                guard CraftMacKeychain.set(key, value) else { fail(id, "SECURE_STORAGE_ERROR", "Secure storage could not be written"); return }
                if key == sessionTokenKey { sessionChanged(key, token: value, previous: previous) }
                answer(id, true)
            case "setIfAbsent":
                guard args.count == 2, let value = args[1] as? String else { fail(id, "INVALID_ARGUMENT", "SecureStorage.setIfAbsent needs a key and string value"); return }
                guard let inserted = CraftMacKeychain.setIfAbsent(key, value) else { fail(id, "SECURE_STORAGE_ERROR", "Secure storage could not be written"); return }
                if inserted && key == sessionTokenKey { sessionChanged(key, token: value, previous: nil) }
                answer(id, inserted)
            case "remove":
                let previous = key == sessionTokenKey ? CraftMacKeychain.get(key) : nil
                guard CraftMacKeychain.remove(key) else { fail(id, "SECURE_STORAGE_ERROR", "Secure storage could not be removed"); return }
                if key == sessionTokenKey { sessionChanged(key, token: nil, previous: previous) }
                answer(id, true)
            default: fail(id, "UNKNOWN_ACTION", "Unsupported SecureStorage method")
            }
        case "Snapshots":
            switch method {
            case "get":
                guard let name = args.first as? String, CraftMacSnapshots.isValidName(name) else {
                    fail(id, "INVALID_ARGUMENT", "Snapshots.get needs a valid snapshot name")
                    return
                }
                guard let raw = CraftMacSnapshots.get(name),
                      let parsed = try? JSONSerialization.jsonObject(with: Data(raw.utf8), options: [.fragmentsAllowed]) else {
                    answer(id, NSNull())
                    return
                }
                answer(id, parsed)
            case "set":
                guard args.count == 2, let name = args.first as? String, CraftMacSnapshots.isValidName(name) else {
                    fail(id, "INVALID_ARGUMENT", "Snapshots.set needs a valid snapshot name and value")
                    return
                }
                guard Self.isValidJSONValue(args[1]),
                      let bytes = try? JSONSerialization.data(withJSONObject: args[1], options: [.fragmentsAllowed]),
                      let encoded = String(data: bytes, encoding: .utf8) else {
                    fail(id, "INVALID_ARGUMENT", "Snapshots.set value must be JSON-serializable")
                    return
                }
                guard CraftMacSnapshots.set(name, json: encoded) else {
                    fail(id, "SNAPSHOT_ERROR", "Unable to store snapshot")
                    return
                }
                answer(id, true)
            case "remove":
                guard let name = args.first as? String, CraftMacSnapshots.isValidName(name) else {
                    fail(id, "INVALID_ARGUMENT", "Snapshots.remove needs a valid snapshot name")
                    return
                }
                answer(id, CraftMacSnapshots.remove(name))
            case "clear":
                let keep = Set(args.first as? [String] ?? [])
                answer(id, CraftMacSnapshots.clear(keeping: keep))
            case "keys":
                answer(id, CraftMacSnapshots.keys())
            default: fail(id, "UNSUPPORTED_METHOD", method)
            }
        case "Storage":
            let prefix = "craft.native."
            if method == "clear" {
                for existing in UserDefaults.standard.dictionaryRepresentation().keys where existing.hasPrefix(prefix) {
                    UserDefaults.standard.removeObject(forKey: existing)
                }
                answer(id, true)
                return
            }
            if method == "keys" {
                let names = UserDefaults.standard.dictionaryRepresentation().keys
                    .filter { $0.hasPrefix(prefix) }
                    .map { String($0.dropFirst(prefix.count)) }
                    .sorted()
                answer(id, names)
                return
            }
            guard let rawKey = args.first as? String, !rawKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                fail(id, "INVALID_ARGUMENT", "Storage needs a non-empty key")
                return
            }
            let key = prefix + rawKey
            switch method {
            case "get":
                if let data = UserDefaults.standard.data(forKey: key) {
                    do {
                        answer(id, try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]))
                    } catch {
                        fail(id, "STORAGE_CORRUPT", "Stored value is not valid JSON")
                    }
                } else {
                    answer(id, UserDefaults.standard.object(forKey: key) ?? NSNull())
                }
            case "set":
                guard args.count == 2 else { fail(id, "INVALID_ARGUMENT", "Storage.set needs a key and value"); return }
                // Persist JSON bytes rather than raw plist objects: UserDefaults
                // aborts the process with NSInvalidArgumentException on NSNull
                // or objects containing null fields.
                guard Self.isValidJSONValue(args[1]),
                      let data = try? JSONSerialization.data(withJSONObject: args[1], options: [.fragmentsAllowed]) else {
                    fail(id, "INVALID_ARGUMENT", "Storage values must be JSON serializable")
                    return
                }
                UserDefaults.standard.set(data, forKey: key)
                answer(id, true)
            case "remove":
                UserDefaults.standard.removeObject(forKey: key)
                answer(id, true)
            default: fail(id, "UNSUPPORTED_METHOD", method)
            }
        default: break
        }
    }

    private static func isValidJSONValue(_ value: Any) -> Bool {
        if value is NSNull || value is String || value is Bool { return true }
        if let number = value as? NSNumber { return number.doubleValue.isFinite }
        if let array = value as? [Any] { return array.allSatisfy(isValidJSONValue) }
        if let dict = value as? [String: Any] { return dict.values.allSatisfy(isValidJSONValue) }
        return false
    }

    /// Every other capability, on the main thread.
    private func perform(_ id: String, _ module: String, _ method: String, _ args: [Any]) {
        cancelLock.lock()
        let stillPending = !disposed && pendingMainRequests.remove(id) != nil
        cancelLock.unlock()
        guard stillPending else { return }
        let options = args.first as? [String: Any] ?? [:]
        switch module {
        case "Clipboard":
            switch method {
            case "read": answer(id, NSPasteboard.general.string(forType: .string) ?? "")
            case "write":
                guard args.count == 1, let text = args[0] as? String else {
                    fail(id, "INVALID_ARGUMENT", "Clipboard.write needs text")
                    return
                }
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
                answer(id, true)
            default: fail(id, "UNKNOWN_ACTION", "Unsupported Clipboard method")
            }
        case "Haptics": NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default); answer(id)
        case "Animation":
            guard method == "play" else { fail(id, "UNKNOWN_ACTION", "Unsupported Animation method"); return }
            guard let renderer = drawingScene?.renderer else { answer(id, false); return }
            renderer.play(CraftMacTimeline(options)) { [weak self] ended in self?.answer(id, ended) }
        case "Dialog":
            guard method == "alert" || method == "confirm" else {
                fail(id, "UNKNOWN_ACTION", "Unsupported Dialog method")
                return
            }
            let alert = NSAlert(); alert.messageText = options["title"] as? String ?? ""; alert.informativeText = options["message"] as? String ?? options["body"] as? String ?? ""
            let primary = method == "alert"
                ? (options["okLabel"] as? String ?? options["confirmLabel"] as? String ?? options["confirmText"] as? String ?? "OK")
                : (options["confirmLabel"] as? String ?? options["confirmText"] as? String ?? "OK")
            alert.addButton(withTitle: primary)
            if method == "confirm" {
                alert.addButton(withTitle: options["cancelLabel"] as? String ?? options["cancelText"] as? String ?? "Cancel")
            }
            let accepted = alert.runModal() == .alertFirstButtonReturn
            answer(id, method == "confirm" ? accepted : NSNull())
        case "Linking":
            guard method == "canOpenURL" || method == "openURL" else { fail(id, "UNKNOWN_ACTION", "Unsupported Linking method"); return }
            guard let text = args.first as? String, let url = URL(string: text), let scheme = url.scheme?.lowercased(), ["https", "http", "imessage", "sms", "mailto", "x-apple.systempreferences"].contains(scheme) else { fail(id, "INVALID_ARGUMENT", "Unsupported URL scheme"); return }
            answer(id, method == "canOpenURL" ? NSWorkspace.shared.urlForApplication(toOpen: url) != nil : NSWorkspace.shared.open(url))
        case "Browser":
            guard method == "open" else { fail(id, "UNKNOWN_ACTION", "Unsupported Browser method"); return }
            let text = args.first as? String ?? options["url"] as? String ?? ""
            guard let url = URL(string: text), let scheme = url.scheme?.lowercased(), ["https", "http"].contains(scheme) else { fail(id, "INVALID_ARGUMENT", "Browser.open requires an http(s) URL"); return }
            let opened = NSWorkspace.shared.open(url)
            answer(id, ["ok": opened, "url": text])
        case "Share":
            let shareText = options["url"] as? String ?? options["text"] as? String ?? options["title"] as? String ?? (args.first as? String ?? "")
            guard !shareText.isEmpty else { answer(id, false); return }
            var items: [Any] = []
            if let title = options["title"] as? String, !title.isEmpty { items.append(title) }
            if let text = options["text"] as? String, !text.isEmpty { items.append(text) }
            if let rawUrl = options["url"] as? String, let url = URL(string: rawUrl) { items.append(url) }
            if items.isEmpty { items.append(shareText) }
            if let view = scene?.window.contentView, scene?.window.isVisible == true {
                let picker = NSSharingServicePicker(items: items)
                let rect = NSRect(x: view.bounds.midX - 1, y: view.bounds.midY - 1, width: 2, height: 2)
                picker.show(relativeTo: rect, of: view, preferredEdge: .minY)
            } else {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(shareText, forType: .string)
            }
            answer(id, true)
        case "Navigation":
            CraftMacApplication.shared.navigate(method, args: args, scene: scene, answer: { [weak self] value in self?.answer(id, value) }, fail: { [weak self] code, message in self?.fail(id, code, message) })
        #if CRAFT_WEBKIT
        case "Web": CraftMacWebTabs.shared.perform(method, args, owner: self, answer: { [weak self] value in self?.answer(id, value) }, fail: { [weak self] code, message in self?.fail(id, code, message) })
        #endif
        case "Desktop", "Window", "Power", "Tray": CraftMacApplication.shared.perform(method, args: args, scene: scene, sender: self, reply: { [weak self] value in self?.answer(id, value) })
        case "StatusItem": CraftMacApplication.shared.statusItem(method, args: args, answer: { [weak self] value in self?.answer(id, value) }, fail: { [weak self] code, message in self?.fail(id, code, message) })
        case "Shortcuts": CraftMacApplication.shared.shortcuts(method, args: args, answer: { [weak self] value in self?.answer(id, value) }, fail: { [weak self] code, message in self?.fail(id, code, message) })
        #if CRAFT_AUDIO
        case "Audio": CraftMacAudio.shared.perform(method, args: args, owner: self, answer: { [weak self] value in self?.answer(id, value) }, fail: { [weak self] code, message in self?.fail(id, code, message) })
        #endif
        #if CRAFT_MAPS
        case "Map": CraftMacMapView.perform(method, options: options, renderer: drawingScene?.renderer, answer: { [weak self] value in self?.answer(id, value) }, fail: { [weak self] code, message in self?.fail(id, code, message) })
        #endif
        case "Updater":
            CraftMacApplication.shared.updater(method) { [weak self] status, failure in
                if let failure { self?.fail(id, "UPDATER_ERROR", failure) } else { self?.answer(id, status) }
            }
        case "Notifications": CraftMacApplication.shared.notification(method, options: options, reply: { [weak self] value in self?.answer(id, value) })
        case "CardScanner":
            switch method {
            case "isSupported":
                answer(id, [
                    "supported": false,
                    "fields": [String](),
                    "supportsBackSideCvc": false,
                    "reason": "UNSUPPORTED_PLATFORM",
                ])
            case "scan":
                fail(id, "UNAVAILABLE", "Native camera card scanning is not supported on macOS")
            default:
                fail(id, "UNKNOWN_ACTION", "Unsupported CardScanner method")
            }
        case "FontPanel":
            switch method {
            case "open":
                let family = (options["family"] as? String) ?? (options["fontFamily"] as? String)
                let size = (options["size"] as? NSNumber).map { CGFloat($0.doubleValue) }
                let weight = options["weight"] ?? options["fontWeight"]
                let result = CraftMacFontPanelCoordinator.shared.open(
                    family: family,
                    size: size,
                    weight: weight,
                    token: ObjectIdentifier(self),
                    orderFront: true
                ) { [weak self] payload in
                    self?.fontPanelChanged(payload)
                }
                answer(id, result)
            case "close":
                CraftMacFontPanelCoordinator.shared.close(token: ObjectIdentifier(self))
                answer(id, ["closed": true])
            default:
                fail(id, "UNKNOWN_ACTION", "Unsupported FontPanel method")
            }
        default: fail(id, "CAPABILITY_DISABLED", "Unsupported native capability \(module).\(method)")
        }
    }
}

/// A session shared by native windows, with an isolated, HttpOnly cookie store.
final class CraftMacNetwork: NSObject, URLSessionDataDelegate {
    let base: URL
    /// Where the session answers: a queue of its own rather than the main one, so a screen hears a
    /// response while AppKit is busy (or still launching). Stream bookkeeping happens on it too.
    private let queue: OperationQueue = {
        let queue = OperationQueue(); queue.name = "craft.network"; queue.maxConcurrentOperationCount = 1; queue.qualityOfService = .userInitiated
        return queue
    }()
    static let maxFetchBytes = 32 * 1024 * 1024
    static let maxRedirects = 10
    private(set) var session: URLSession!
    private struct Stream { let id: String; weak var owner: CraftMacRuntime?; let requestId: String; let task: URLSessionDataTask; var opened: Bool = false; var carry = Data() }
    private struct Fetch { weak var owner: CraftMacRuntime?; let requestId: String; let originalURL: URL?; let task: URLSessionDataTask; var response: HTTPURLResponse?; var data = Data(); var exceeded = false }
    private var streams: [Int: Stream] = [:]
    private var fetches: [Int: Fetch] = [:]
    private var redirectCounts: [Int: Int] = [:]
    private var redirectErrors: [Int: String] = [:]
    /// Requests made before the agent issued the session cookie, sent once it has (`authorize`).
    private let gate = NSLock()
    private var authorized = true
    private var held: [URLSessionTask] = []
    init(base: URL) {
        self.base = base
        super.init()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 300
        configuration.timeoutIntervalForResource = 7 * 24 * 60 * 60
        session = URLSession(configuration: configuration, delegate: self, delegateQueue: queue)
    }
    static func effectivePort(for url: URL) -> Int? {
        if let port = url.port { return port }
        switch url.scheme?.lowercased() {
        case "http": return 80
        case "https": return 443
        default: return nil
        }
    }
    static func isSameOrigin(_ a: URL, _ b: URL) -> Bool {
        guard let aScheme = a.scheme?.lowercased(), let bScheme = b.scheme?.lowercased(), aScheme == bScheme,
              let aHost = a.host?.lowercased(), let bHost = b.host?.lowercased(), aHost == bHost else { return false }
        return effectivePort(for: a) == effectivePort(for: b)
    }
    func isSameOrigin(_ url: URL) -> Bool { Self.isSameOrigin(url, base) }
    var isAuthorized: Bool {
        gate.lock()
        defer { gate.unlock() }
        return authorized
    }
    /// Apps that ship their own agent hand out a session cookie at `/native/session`. It is asked
    /// for at once, while the window opens and the screen starts, and every request waits for it: the
    /// agent answers nothing else without it. The cookie is HttpOnly and stays in this session, shared
    /// by native windows; it never reaches JavaScript. `answered` gets nil, or why there is no session.
    final class TaskId: @unchecked Sendable { var value = 0 }

    func authorize(_ answered: @escaping (String?) -> Void) {
        gate.lock(); authorized = false; gate.unlock()
        var request = URLRequest(url: base.appendingPathComponent("native/session"))
        if let token = ProcessInfo.processInfo.environment["STACKS_DESKTOP_LAUNCH_TOKEN"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !token.isEmpty {
            request.setValue(token, forHTTPHeaderField: "x-stacks-launch-token")
        }
        func attempt(_ remaining: Int) {
            let taskId = TaskId()
            let task = session.dataTask(with: request) { [self] _, response, error in
                cleanupRedirectState(for: taskId.value)
                let status = (response as? HTTPURLResponse)?.statusCode
                if error == nil, status == 200 {
                    gate.lock(); authorized = true; let waiting = held; held.removeAll(); gate.unlock()
                    waiting.forEach { if $0.state == .suspended { $0.resume() } }
                    answered(nil)
                    return
                }
                // Retry briefly on loopback connection race or transient empty response while the local agent binds its socket.
                if (error != nil || status == nil), remaining > 0 {
                    DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.15) {
                        attempt(remaining - 1)
                    }
                    return
                }
                // What waits stays unsent: the app shows why and quits.
                gate.lock(); let waiting = held; held.removeAll(); gate.unlock()
                waiting.forEach { $0.cancel() }
                let detail = error?.localizedDescription
                    ?? (status != nil ? "The local agent rejected the native session (HTTP \(status!))." : "The local agent did not issue a native session.")
                answered(detail)
            }
            taskId.value = task.taskIdentifier
            task.resume()
        }
        attempt(8)
    }
    /// Removes redirect tracking for completion-handler URLSession tasks, which trigger
    /// `willPerformHTTPRedirection` on the delegate without calling `didCompleteWithError`.
    func cleanupRedirectState(for taskIdentifier: Int) {
        queue.addOperation {
            self.redirectCounts.removeValue(forKey: taskIdentifier)
            self.redirectErrors.removeValue(forKey: taskIdentifier)
        }
    }
    /// Sends `task` now, or once the session is issued. Every request to the agent goes through here.
    func resume(_ task: URLSessionTask) {
        gate.lock()
        if task.state == .canceling || task.state == .completed { gate.unlock(); return }
        if authorized { gate.unlock(); task.resume(); return }
        held.append(task); gate.unlock()
    }
    private func cancelTask(_ task: URLSessionTask) {
        gate.lock()
        held.removeAll { $0 === task }
        gate.unlock()
        task.cancel()
    }
    static func isValidHTTPHeader(name: String, value: String) -> Bool {
        guard !name.isEmpty else { return false }
        let validName = name.unicodeScalars.allSatisfy { scalar in
            let v = scalar.value
            return v > 0x20 && v < 0x7F && !"()<>@,;:\\\"/[]?={}".unicodeScalars.contains(scalar)
        }
        guard validName else { return false }
        return !value.unicodeScalars.contains { $0.value == 0 || $0.value == 0x0A || $0.value == 0x0D }
    }
    func request(_ options: [String: Any]) -> URLRequest? {
        guard let address = options["url"] as? String,
              let url = URL(string: address.trimmingCharacters(in: .whitespacesAndNewlines), relativeTo: base)?.absoluteURL,
              let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme), url.host?.isEmpty == false else { return nil }
        let method: String
        if let rawMethod = options["method"], !(rawMethod is NSNull) {
            guard let text = rawMethod as? String else { return nil }
            method = text.uppercased()
        } else {
            method = "GET"
        }
        guard !method.isEmpty, method.allSatisfy({ $0.isLetter && $0.isASCII }) else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = method
        if let rawHeaders = options["headers"] as? [String: Any] {
            for (key, rawValue) in rawHeaders {
                guard let value = rawValue as? String, Self.isValidHTTPHeader(name: key, value: value) else { return nil }
                request.setValue(value, forHTTPHeaderField: key)
            }
        }
        // fetch's `credentials: 'omit'`, and cross-origin requests by default, do not attach or store
        // session cookies from the shared native cookie store.
        let credentials = options["credentials"] as? String
        if credentials == "omit" || (!isSameOrigin(url) && credentials != "include") {
            request.httpShouldHandleCookies = false
        }
        if let body = options["body"] as? String {
            guard method != "GET", method != "HEAD" else { return nil }
            request.httpBody = Data(body.utf8)
        } else if let body = options["body"], !(body is NSNull) {
            return nil
        }
        return request
    }
    static func response(_ response: HTTPURLResponse, original: URL?, body: String = "") -> [String: Any] {
        ["url": response.url?.absoluteString ?? "", "status": response.statusCode,
         "statusText": HTTPURLResponse.localizedString(forStatusCode: response.statusCode), "body": body,
         "redirected": response.url != original,
         "headers": Dictionary(response.allHeaderFields.map { (String(describing: $0.key).lowercased(), String(describing: $0.value)) }, uniquingKeysWith: { _, value in value })]
    }
    @discardableResult
    func fetch(_ request: URLRequest, owner: CraftMacRuntime, requestId: String) -> URLSessionDataTask {
        let task = session.dataTask(with: request)
        queue.addOperation {
            guard task.state != .canceling && task.state != .completed else { return }
            self.fetches[task.taskIdentifier] = Fetch(owner: owner, requestId: requestId, originalURL: request.url, task: task)
            self.resume(task)
        }
        return task
    }
    @discardableResult
    func stream(_ request: URLRequest, id: String, owner: CraftMacRuntime, requestId: String) -> URLSessionDataTask {
        let task = session.dataTask(with: request)
        queue.addOperation {
            guard task.state != .canceling && task.state != .completed else { return }
            self.streams[task.taskIdentifier] = Stream(id: id, owner: owner, requestId: requestId, task: task)
            self.resume(task)
        }
        return task
    }
    func cancelStream(_ id: String, owner: CraftMacRuntime) {
        queue.addOperation {
            let identifiers = self.streams.filter { $0.value.id == id && $0.value.owner === owner }.map(\.key)
            for identifier in identifiers {
                guard let stream = self.streams.removeValue(forKey: identifier) else { continue }
                self.redirectCounts.removeValue(forKey: identifier)
                self.redirectErrors.removeValue(forKey: identifier)
                self.cancelTask(stream.task)
            }
        }
    }
    func cancelRequest(_ requestId: String, owner: CraftMacRuntime) {
        queue.addOperation {
            let fetchIds = self.fetches.filter { $0.value.requestId == requestId && $0.value.owner === owner }.map(\.key)
            for identifier in fetchIds {
                guard let fetch = self.fetches.removeValue(forKey: identifier) else { continue }
                self.redirectCounts.removeValue(forKey: identifier)
                self.redirectErrors.removeValue(forKey: identifier)
                self.cancelTask(fetch.task)
            }
            let streamIds = self.streams.filter { $0.value.requestId == requestId && $0.value.owner === owner }.map(\.key)
            for identifier in streamIds {
                guard let stream = self.streams.removeValue(forKey: identifier) else { continue }
                self.redirectCounts.removeValue(forKey: identifier)
                self.redirectErrors.removeValue(forKey: identifier)
                self.cancelTask(stream.task)
            }
        }
    }
    func cancelStreams(owner: CraftMacRuntime) {
        queue.addOperation {
            let streamIds = self.streams.filter { $0.value.owner === owner }.map(\.key)
            for identifier in streamIds {
                guard let stream = self.streams.removeValue(forKey: identifier) else { continue }
                self.redirectCounts.removeValue(forKey: identifier)
                self.redirectErrors.removeValue(forKey: identifier)
                self.cancelTask(stream.task)
            }
            let fetchIds = self.fetches.filter { $0.value.owner === owner }.map(\.key)
            for identifier in fetchIds {
                guard let fetch = self.fetches.removeValue(forKey: identifier) else { continue }
                self.redirectCounts.removeValue(forKey: identifier)
                self.redirectErrors.removeValue(forKey: identifier)
                self.cancelTask(fetch.task)
            }
        }
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        let count = (redirectCounts[task.taskIdentifier] ?? 0) + 1
        redirectCounts[task.taskIdentifier] = count
        if count > Self.maxRedirects {
            redirectErrors[task.taskIdentifier] = "Too many redirects"
            task.cancel()
            completionHandler(nil)
            return
        }
        guard let newURL = request.url, let scheme = newURL.scheme?.lowercased(), ["http", "https"].contains(scheme), newURL.host?.isEmpty == false else {
            redirectErrors[task.taskIdentifier] = "Blocked or invalid redirect target"
            task.cancel()
            completionHandler(nil)
            return
        }
        var redirected = request
        let previousURL = response.url ?? task.currentRequest?.url ?? task.originalRequest?.url
        // Block HTTPS -> HTTP redirect downgrades, matching Android and iOS.
        if previousURL?.scheme?.lowercased() == "https", scheme == "http" {
            redirectErrors[task.taskIdentifier] = "Blocked or invalid redirect target"
            task.cancel()
            completionHandler(nil)
            return
        }
        if let previousURL, !Self.isSameOrigin(previousURL, newURL) {
            redirected.setValue(nil, forHTTPHeaderField: "Authorization")
            redirected.setValue(nil, forHTTPHeaderField: "Proxy-Authorization")
            redirected.setValue(nil, forHTTPHeaderField: "Cookie")
            if !isSameOrigin(newURL) {
                redirected.httpShouldHandleCookies = false
            }
        }
        completionHandler(redirected)
    }
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse, completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        if var fetch = fetches[dataTask.taskIdentifier] {
            guard let http = response as? HTTPURLResponse else {
                fetches.removeValue(forKey: dataTask.taskIdentifier)
                completionHandler(.cancel)
                fetch.owner?.fail(fetch.requestId, "NETWORK_ERROR", "Invalid HTTP response")
                return
            }
            if response.expectedContentLength > Int64(Self.maxFetchBytes) {
                fetch.exceeded = true
                fetches.removeValue(forKey: dataTask.taskIdentifier)
                completionHandler(.cancel)
                fetch.owner?.fail(fetch.requestId, "RESPONSE_TOO_LARGE", "Response exceeds 32 MB")
                return
            }
            fetch.response = http
            fetches[dataTask.taskIdentifier] = fetch
            completionHandler(.allow)
            return
        }
        guard var stream = streams[dataTask.taskIdentifier] else { completionHandler(.allow); return }
        guard let http = response as? HTTPURLResponse else {
            streams.removeValue(forKey: dataTask.taskIdentifier)
            redirectCounts.removeValue(forKey: dataTask.taskIdentifier)
            redirectErrors.removeValue(forKey: dataTask.taskIdentifier)
            completionHandler(.cancel)
            stream.owner?.fail(stream.requestId, "NETWORK_ERROR", "Invalid stream response")
            return
        }
        stream.opened = true; streams[dataTask.taskIdentifier] = stream
        stream.owner?.answer(stream.requestId, Self.response(http, original: dataTask.originalRequest?.url))
        completionHandler(.allow)
    }
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        if var fetch = fetches[dataTask.taskIdentifier] {
            if fetch.data.count + data.count > Self.maxFetchBytes {
                fetch.exceeded = true
                fetches.removeValue(forKey: dataTask.taskIdentifier)
                dataTask.cancel()
                fetch.owner?.fail(fetch.requestId, "RESPONSE_TOO_LARGE", "Response exceeds 32 MB")
                return
            }
            fetch.data.append(data)
            fetches[dataTask.taskIdentifier] = fetch
            return
        }
        guard var stream = streams[dataTask.taskIdentifier] else { return }
        let bytes = [UInt8](stream.carry + data)
        var cut = bytes.count, back = 1
        while back <= min(3, bytes.count) {
            let byte = bytes[bytes.count - back]
            if byte & 0xC0 == 0x80 { back += 1; continue }
            let length = byte >= 0xF0 ? 4 : byte >= 0xE0 ? 3 : byte >= 0xC0 ? 2 : 1
            if length > back { cut -= back }
            break
        }
        stream.carry = Data(bytes[cut...]); streams[dataTask.taskIdentifier] = stream
        let text = String(decoding: bytes[..<cut], as: UTF8.self)
        if !text.isEmpty { stream.owner?.send("NETWORK_STREAM", ["id": stream.id, "chunk": text]) }
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let redirectError = redirectErrors.removeValue(forKey: task.taskIdentifier)
        redirectCounts.removeValue(forKey: task.taskIdentifier)
        if let fetch = fetches.removeValue(forKey: task.taskIdentifier) {
            if fetch.exceeded { return }
            if let redirectError { fetch.owner?.fail(fetch.requestId, "NETWORK_ERROR", redirectError) }
            else if let error { fetch.owner?.fail(fetch.requestId, "NETWORK_ERROR", error.localizedDescription) }
            else if let http = fetch.response { fetch.owner?.answer(fetch.requestId, Self.response(http, original: fetch.originalURL, body: String(decoding: fetch.data, as: UTF8.self))) }
            else { fetch.owner?.fail(fetch.requestId, "NETWORK_ERROR", "Invalid HTTP response") }
            return
        }
        guard let stream = streams.removeValue(forKey: task.taskIdentifier) else { return }
        if !stream.opened { stream.owner?.fail(stream.requestId, "NETWORK_ERROR", redirectError ?? error?.localizedDescription ?? "Stream failed") }
        else if let error { stream.owner?.send("NETWORK_STREAM", ["id": stream.id, "error": redirectError ?? error.localizedDescription]) }
        else {
            if !stream.carry.isEmpty { stream.owner?.send("NETWORK_STREAM", ["id": stream.id, "chunk": String(decoding: stream.carry, as: UTF8.self)]) }
            stream.owner?.send("NETWORK_STREAM", ["id": stream.id, "done": true])
        }
    }
}

extension CraftMacNetwork: CraftMacImageTransport {}
